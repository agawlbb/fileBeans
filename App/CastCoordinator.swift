import SwiftUI
import AVFoundation
import UniformTypeIdentifiers
import GoogleCast

private struct CastGrant: Decodable {
    let id: String
    let mediaPath: String
    let revokePath: String
    let activityPath: String?
    let contentType: String
    let expires: Int64
}

/// Constructing the model does not initialize the SDK, scan, or contact a server.
@MainActor
final class CastCoordinator: NSObject, ObservableObject, @preconcurrency GCKSessionManagerListener, @preconcurrency GCKDiscoveryManagerListener, @preconcurrency GCKGenericChannelDelegate {
    static let shared = CastCoordinator()
    static let namespace = "urn:x-cast:com.filebeans.media"
    @Published var devices: [GCKDevice] = []
    @Published private var sdkConnected = false
    var connected: Bool { transport?.isConnected() ?? sdkConnected }
    @Published private(set) var busy = false
    @Published private(set) var status = ""
    @Published var error: String?
    @Published private(set) var playing = false
    @Published private(set) var position = 0.0
    @Published private(set) var duration = 0.0
    @Published private(set) var volume = 1.0
    @Published private(set) var photo: UIImage?
    @Published private(set) var preview: UIImage?
    @Published private(set) var currentID: String?
    @Published private(set) var currentName = ""
    @Published private(set) var slideshow = false
    @Published var aspect = CastAspect.fit
    @Published var framing = CastFraming()
    private var frames: [String: CastFraming] = [:]
    private var context: GCKCastContext?
    private var channel: GCKGenericChannel?
    private var lastDevice: GCKDevice?
    private var clearingAfterConnect = false
    private var observers: [NSObjectProtocol] = []
    private var files: [FolderViewerFile] = []
    private var activeSource: CastSource?
    private var selectedMovie: Movie?
    private var selectionOwner: UUID?
    private var selectionClearsOnClose = false
    private var idleSession = false
    private var pendingKeepSession = false
    private let transport: CastTransport?
    private var loadTask: Task<Void, Never>?
    @Published private var remoteMayHaveMedia = false
    @Published private var clearUnconfirmed = false
    @Published private var revocationFailed = false
    private var revocationsInFlight = 0
    private var grants: [(Connection, String)] = []
    private var epoch = UUID()
    private var pendingLoad: String?
    private var pendingStop: String?
    private var deadline: Task<Void, Never>?
    private var slideTask: Task<Void, Never>?
    #if DEBUG
    @Published private(set) var discoveryProbe = ""
    #endif
    private var pickerOpen = false
    private var connectionAttempt = CastConnectionAttempt()
    private var loadedForEpoch = false
    var needsClearRetry: Bool { clearUnconfirmed || revocationFailed }
    var hasOpenSelection: Bool { selectionOwner != nil && currentID != nil }
    var visible: Bool {
        busy || remoteMayHaveMedia || pendingStop != nil || needsClearRetry ||
            (connected && hasOpenSelection)
    }
    var canCastCurrent: Bool {
        connected && !busy && !needsClearRetry && pendingStop == nil &&
            hasOpenSelection
    }
    init(transport: CastTransport? = nil) {
        self.transport = transport
        super.init()
    }
    var configured: Bool { Self.receiverID != nil }
    private static var receiverID: String? {
        guard let id = Bundle.main.object(forInfoDictionaryKey: "CastReceiverAppID") as? String,
              id.count == 8, id.allSatisfy({ $0.isHexDigit }) else { return nil }
        return id
    }

    func select(_ file: FolderViewerFile, in files: [FolderViewerFile], content: FolderViewerContent?, viewerID: UUID) {
        guard !busy, !needsClearRetry, let source = file.castSource else { return }
        selectionOwner = viewerID
        selectionClearsOnClose = !file.isAudio &&
            (UTType(filenameExtension: (file.name as NSString).pathExtension)?.conforms(to: .image) == true ||
             BrowserMedia.isMedia(name: file.name, type: ""))
        error = nil
        if !remoteMayHaveMedia { status = connected ? "Connected" : "" }
        stopSlideshow(); frames[currentID ?? ""] = framing
        self.files = files; activeSource = source; currentID = file.id; currentName = file.name
        framing = frames[file.id] ?? CastFraming(); selectedMovie = nil; photo = nil; preview = nil
        if case .image(_, let image) = content { selectionClearsOnClose = true; photo = image; updatePreview() }
        if case .movie(let movie) = content { selectionClearsOnClose = !movie.isAudio; selectedMovie = movie }
    }
    func viewerDidClose(_ viewerID: UUID) {
        guard selectionOwner == viewerID else { return }
        if selectionClearsOnClose {
            clear(keepSession: true)
        } else {
            selectionOwner = nil
            if !remoteMayHaveMedia && loadTask == nil {
                forgetMedia()
                connectionAttempt.finish()
                busy = false; status = ""
                endSession()
            }
        }
    }
    private func forgetMedia() {
        stopSlideshow()
        epoch = UUID(); loadTask?.cancel(); loadTask = nil; pendingLoad = nil
        currentID = nil; currentName = ""; activeSource = nil; files = []
        selectedMovie = nil; photo = nil; preview = nil
        selectionOwner = nil; selectionClearsOnClose = false
        frames = [:]; framing = CastFraming(); aspect = .fit
        playing = false; position = 0; duration = 0; loadedForEpoch = false
        error = nil
    }
    private func endSession() {
        idleSession = false
        if let transport { transport.endSession() }
        else { _ = context?.sessionManager.endSessionAndStopCasting(true) }
        sdkConnected = false
    }
    func pauseLocalPlayback(content: FolderViewerContent? = nil) {
        let movie: Movie?
        if case .movie(let current) = content { movie = current }
        else { movie = selectedMovie }
        movie?.player.pause()
        if let movie, movie.isAudio { movie.audioSession.pause() }
        AudioPlaybackSession.shared.pause()
    }
    func openPicker() {
        guard configured else { error = "Casting is not configured."; return }
        if transport != nil { pickerOpen = true; return }
        if context == nil {
            let options = GCKCastOptions(discoveryCriteria: GCKDiscoveryCriteria(applicationID: Self.receiverID!))
            options.disableDiscoveryAutostart = true
            options.disableAnalyticsLogging = true
            options.suspendSessionsWhenBackgrounded = true
            options.stopReceiverApplicationWhenEndingSession = true
            let launch = GCKLaunchOptions(); launch.relaunchIfRunning = true
            options.launchOptions = launch
            GCKCastContext.setSharedInstanceWith(options)
            context = GCKCastContext.sharedInstance()
            context?.sessionManager.add(self)
            context?.discoveryManager.add(self)
            observers.append(NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    // Keep the visible picker's intent so foregrounding can resume.
                    self.stopDiscovery()
                    self.stopSlideshow()
                }
            })
            observers.append(NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if self.pickerOpen && !self.connected && !self.busy {
                        self.resumePickerDiscovery()
                    } else { self.stopDiscovery() }
                }
            })
        }
        pickerOpen = true
        if !connected && !busy { resumePickerDiscovery() }
        else { stopDiscovery() }
    }
    func closePicker() {
        pickerOpen = false; stopDiscovery()
        if !visible { status = ""; error = nil }
    }
    private func stopDiscovery() {
        context?.discoveryManager.passiveScan = true
        context?.discoveryManager.stopDiscovery()
    }
    private func resumePickerDiscovery() {
        guard pickerOpen, !connected, !busy, UIApplication.shared.applicationState == .active else { return }
        context?.discoveryManager.passiveScan = false
        context?.discoveryManager.startDiscovery()
        refreshDevices()
    }
    func refreshDevices() {
        guard let discovery = context?.discoveryManager else { return }
        devices = (0..<discovery.deviceCount).map { discovery.device(at: $0) }
        #if DEBUG
        discoveryProbe = "active=\(discovery.discoveryActive) passive=\(discovery.passiveScan)"
        #endif
    }
    func didUpdateDeviceList() { refreshDevices() }
    func didHaveDiscoveredDeviceWhenStartingDiscovery() { refreshDevices() }
    func didStartDiscovery(forDeviceCategory category: String) {
        refreshDevices()
    }
    func didInsert(_ device: GCKDevice, at index: UInt) { refreshDevices() }
    func didRemove(_ device: GCKDevice, at index: UInt) { refreshDevices() }
    func didUpdate(_ device: GCKDevice, at index: UInt) { refreshDevices() }
    func connect(_ device: GCKDevice) {
        guard !busy else { return }
        if needsClearRetry && !clearingAfterConnect { return }
        lastDevice = device; busy = true; status = "Connecting…"; error = nil
        let attempt = connectionAttempt.begin()
        let accepted = context?.sessionManager.startSession(with: device) == true
        // Preserve a synchronous SDK result, including a specific failure,
        // before interpreting the request's Boolean return value.
        guard connectionAttempt.isCurrent(attempt) else { return }
        guard accepted else {
            connectionFailed(NSError(domain: "fileBeans.Cast", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "The SDK rejected the connection request."]))
            return
        }
        // Let the SDK accept the discovered device before stopping its scan.
        stopDiscovery()
        connectionAttempt.deadline = Task { @MainActor in
            try? await Task.sleep(for:.seconds(20))
            guard !Task.isCancelled, self.connectionAttempt.isCurrent(attempt), !self.connected else { return }
            self.connectionFailed(NSError(domain: "fileBeans.Cast", code: 2,
                userInfo: [NSLocalizedDescriptionKey: "The connection attempt timed out."]))
            self.endSession()
        }
    }
    private func connectionFailed(_ cause: Error) {
        connectionAttempt.finish()
        busy = false; status = ""; error = "Unable to connect (\((cause as NSError).code))."
        resumePickerDiscovery()
    }
    func sessionManager(_ sessionManager: GCKSessionManager, didStart session: GCKSession) {
        guard selectionOwner != nil || remoteMayHaveMedia || pendingStop != nil || clearingAfterConnect || idleSession else {
            connectionAttempt.finish(); endSession(); return
        }
        connectionAttempt.finish()
        guard attach(session) else {
            connectionFailed(NSError(domain: "fileBeans.Cast", code: 3,
                userInfo: [NSLocalizedDescriptionKey: "The SDK started a non-Cast session."]))
            return
        }
        busy = false; status = "Connected"; stopDiscovery()
        if clearingAfterConnect { clearingAfterConnect = false; clear(keepSession: pendingKeepSession) }
        // Connecting is explicit, but starting content remains a separate action.
    }
    func sessionManager(_ sessionManager: GCKSessionManager, didResumeSession session: GCKSession) {
        // Reattach controls without sending LOAD or restoring old media.
        // A pending clear/load still owns its separate media deadline and busy state.
        let wasConnecting = connectionAttempt.id != nil
        guard selectionOwner != nil || remoteMayHaveMedia || pendingStop != nil || clearingAfterConnect || idleSession else {
            connectionAttempt.finish(); endSession(); return
        }
        connectionAttempt.finish()
        guard attach(session) else {
            connectionFailed(NSError(domain: "fileBeans.Cast", code: 3,
                userInfo: [NSLocalizedDescriptionKey: "The SDK resumed a non-Cast session."]))
            return
        }
        if wasConnecting { busy = false }
        stopDiscovery()
        if clearingAfterConnect { clearingAfterConnect = false; clear(keepSession: pendingKeepSession) }
    }
    @discardableResult private func attach(_ session: GCKSession) -> Bool {
        guard let cast = session as? GCKCastSession else { return false }
        if let channel { cast.remove(channel) }
        let channel = GCKGenericChannel(namespace: Self.namespace)
        channel.delegate = self; cast.add(channel); self.channel = channel; sdkConnected = true
        return true
    }
    func sessionManager(_ sessionManager: GCKSessionManager, didFailToStart session: GCKSession, withError error: Error) {
        connectionFailed(error)
    }
    func sessionManager(_ sessionManager: GCKSessionManager, didEnd session: GCKSession, withError error: Error?) {
        let connecting = connectionAttempt.id != nil ||
            (connected && !loadedForEpoch && pendingStop == nil && status == "Connected")
        if connecting, self.error == nil, let error {
            self.error = "Unable to connect (\((error as NSError).code))."
        }
        connectionAttempt.finish()
        if status == "Connected" || status == "Connecting…" { status = "" }
        disconnected(); resumePickerDiscovery()
    }
    func castChannelDidDisconnect(_ channel: GCKGenericChannel) {
        guard self.channel === channel else { return }
        // Suspension while locked is not a confirmed stop or clear.
        if pendingStop != nil { clearUnconfirmed = true; status = "TV clearing unconfirmed" }
    }
    private func disconnected() {
        let uncertain = remoteMayHaveMedia || pendingStop != nil
        sdkConnected = false; idleSession = false; busy = false; channel = nil
        deadline?.cancel(); deadline = nil
        forgetMedia()
        if uncertain { clearUnconfirmed = true; status = "TV clearing unconfirmed" }
        else { status = "" }
        revokeGrants()
    }
    @discardableResult private func send(_ message: [String: Any]) -> Bool {
        if let transport { return transport.isConnected() && transport.send(message) }
        guard let channel, channel.isConnected,
              let data = try? JSONSerialization.data(withJSONObject: message),
              let text = String(data: data, encoding: .utf8) else { return false }
        var failure: GCKError?
        return channel.sendTextMessage(text, error: &failure)
    }
    func command(_ type: String, value: Double? = nil) {
        if type == "volume", let value {
            _ = context?.sessionManager.currentCastSession?.setDeviceVolume(Float(min(1,max(0,value))))
            volume = value; _ = send(["type":"manual"]); return
        }
        var payload: [String: Any] = ["type": type]
        if let value { payload[type == "volume" ? "volume" : "position"] = value }
        if !send(payload) { error = "Receiver unavailable." }
    }
    func updatePreview() {
        guard let photo else { return }
        preview = CastImage.render(photo, aspect: aspect, framing: framing)
    }
    func changeAspect() { framing = CastFraming(); updatePreview(); applyCrop() }
    func applyCrop() { stopSlideshow(); updatePreview(); if loadedForEpoch { castCurrent(manual: true) } }
    func castCurrent(manual: Bool = true) {
        guard canCastCurrent, let source = activeSource, let currentID else { return }
        error = nil; busy = true; loadedForEpoch = false; epoch = UUID(); let run = epoch
        let savedAspect = aspect, savedFraming = framing
        let seconds = selectedMovie?.player.currentTime().seconds ?? 0
        loadTask = Task { @MainActor in
            defer { if self.epoch == run { self.loadTask = nil } }
            do {
                let client = CompanionClient(connection: source.connection); defer { client.close() }
                let caps = try await client.capabilities()
                try Task.checkCancellation()
                guard caps.features?.contains("castingV1") == true else { throw CastFailure("Casting unavailable on this server.") }
                let location = try client.sourceLocation(CopyLocation(source: source.source, path: source.path))
                let filesystem = FilesystemClient(connection: source.connection); defer { filesystem.close() }
                let info = try await filesystem.resource(source: source.source, path: source.path)
                try Task.checkCancellation()
                guard let revision = info.revision, source.revision == nil || source.revision == revision else { throw APIError.conflict }
                var image = self.photo
                var file = self.files.first { $0.id == currentID }
                let isAudio = file?.isAudio == true
                if image == nil, let file, !BrowserMedia.isMedia(name: file.name, type: "") {
                    let content = try await file.load(); defer { content.release() }
                    try Task.checkCancellation()
                    if case .image(_, let decoded) = content { image = decoded }
                }
                var query: [String: String] = [:]; let body: Data
                if let image {
                    let rendered = CastImage.render(image, aspect: savedAspect, framing: savedFraming)
                    guard let jpeg = rendered.jpegData(compressionQuality: 0.9), jpeg.count <= 2 * 1024 * 1024 else { throw CastFailure("Image too large.") }
                    body = jpeg
                    query = ["image":"true", "source":location.source, "path":location.path, "revision":revision]
                    if self.epoch == run { self.photo = image; self.preview = rendered }
                } else {
                    body = try JSONSerialization.data(withJSONObject: ["source":location.source,"path":location.path,"revision":revision])
                }
                let kind = image != nil ? "image" : (isAudio ? "audio" : "video")
                image = nil; file = nil
                try Task.checkCancellation()
                // Let an issued grant request finish so Stop can revoke its result.
                // Cancelling the outer preparation must not lose a newly issued ID.
                let creation = Task { @MainActor in
                    try await client.request("cast/sessions", method:"POST", body:body, query:query,
                        headers:["Content-Type": kind == "image" ? "image/jpeg" : "application/json"])
                }
                let data = try await creation.value
                let grant = try JSONDecoder().decode(CastGrant.self, from:data)
                guard !Task.isCancelled, self.epoch == run, self.connected else {
                    self.queueRevocation(source.connection, id: grant.id); return
                }
                self.grants.append((source.connection,grant.id))
                guard let base = source.connection.unified.companionURL else { throw APIError.invalidURL }
                // URLs resolve through the configured external base, not the phone-only LAN route.
                let url = base.appendingPathComponent(String(grant.mediaPath.dropFirst()))
                let revokeURL = base.appendingPathComponent(String(grant.revokePath.dropFirst()))
                let requestID = UUID().uuidString
                var payload: [String: Any] = ["type":"load","url":url.absoluteString,"revokeUrl":revokeURL.absoluteString,
                    "contentType":grant.contentType,"kind":kind,
                    "position":seconds.isFinite ? seconds : 0,"requestId":requestID,"manual":manual]
                if let path = grant.activityPath {
                    payload["activityUrl"] = base.appendingPathComponent(String(path.dropFirst())).absoluteString
                }
                try self.sendLoad(payload, requestID: requestID)
            } catch {
                guard self.epoch == run, !Task.isCancelled else { return }
                if self.remoteMayHaveMedia { self.stop() }
                else { self.busy = false; self.revokeGrants() }
                self.error = "Unable to start casting."
            }
        }
    }
    // Shared by the grant preparation path and deterministic transport tests.
    func sendLoad(_ payload: [String: Any], requestID: String) throws {
        guard connected, currentID != nil, !needsClearRetry, pendingStop == nil else { throw CancellationError() }
        idleSession = false
        pendingLoad = requestID; remoteMayHaveMedia = true; busy = true
        guard send(payload) else { throw CastFailure("Receiver unavailable.") }
        guard pendingLoad == requestID else { return }
        deadline?.cancel()
        deadline = Task { @MainActor in
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled, self.pendingLoad == requestID else { return }
            self.stop(); self.error = "Playback not confirmed."
        }
    }
    func cast(_ channel: GCKGenericChannel, didReceiveTextMessage message: String, withNamespace protocolNamespace: String) {
        guard self.channel === channel, protocolNamespace == Self.namespace,
              let data = message.data(using: .utf8),
              let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        receive(payload)
    }
    func receive(_ payload: [String: Any]) {
        guard let type = payload["type"] as? String else { return }
        if type == "loaded" {
            guard let requestID = payload["requestId"] as? String, requestID == pendingLoad,
                  remoteMayHaveMedia, pendingStop == nil, !clearUnconfirmed else { return }
            deadline?.cancel(); deadline = nil; pendingLoad = nil
            busy = false; loadedForEpoch = true; status = "Casting"
            pauseLocalPlayback()
            if grants.count > 1 {
                let old = Array(grants.dropLast()); grants = Array(grants.suffix(1))
                for (connection, id) in old { queueRevocation(connection, id: id) }
            }
            if slideshow { scheduleSlide() }
        } else if type == "status" {
            guard remoteMayHaveMedia, loadedForEpoch, pendingStop == nil, !clearUnconfirmed else { return }
            playing = payload["playing"] as? Bool ?? false
            position = max(0, payload["position"] as? Double ?? 0)
            duration = max(0, payload["duration"] as? Double ?? 0)
            volume = payload["volume"] as? Double ?? volume
        } else if type == "cleared" {
            let acknowledged = payload["requestId"] as? String
            if let pendingStop { guard acknowledged == pendingStop else { return } }
            else { guard remoteMayHaveMedia, acknowledged == nil else { return } }
            let receiverKeptSession = payload["sessionKept"] as? Bool == true
            let keepSession = receiverKeptSession && (pendingStop == nil || pendingKeepSession)
            deadline?.cancel(); deadline = nil; pendingStop = nil
            pendingKeepSession = false; idleSession = keepSession
            remoteMayHaveMedia = false; clearUnconfirmed = false
            busy = false; clearingAfterConnect = false
            forgetMedia(); status = "TV cleared"
            revokeGrants()
            // An idle connection retains controls, never the cleared selection.
            if !keepSession {
                if let channel { context?.sessionManager.currentCastSession?.remove(channel) }
                channel = nil; sdkConnected = false
                if receiverKeptSession { endSession() }
            }
        } else if type == "error" {
            guard remoteMayHaveMedia, pendingStop == nil, !clearUnconfirmed else { return }
            stop(); error = "Unable to play this file."
        }
    }
    func retryClear() {
        guard needsClearRetry else { return }
        if !remoteMayHaveMedia && pendingStop == nil {
            revokeGrants(); return
        }
        if !connected, let lastDevice { clearingAfterConnect = true; connect(lastDevice) }
        else { clear(keepSession: pendingKeepSession) }
    }
    func stop() {
        clear(keepSession: false)
    }
    private func clear(keepSession: Bool) {
        if pendingStop != nil && busy {
            if !keepSession { pendingKeepSession = false }
            return
        }
        let shouldClear = connected || remoteMayHaveMedia || pendingStop != nil || clearUnconfirmed
        deadline?.cancel(); deadline = nil; connectionAttempt.finish()
        forgetMedia()
        revokeGrants()
        guard shouldClear else {
            busy = false; status = ""; endSession(); return
        }
        busy = true; clearUnconfirmed = false
        pendingKeepSession = keepSession
        let requestID = UUID().uuidString; pendingStop = requestID
        status = "Clearing TV…"
        let sent = send(["type": "clear", "requestId": requestID, "keepSession": keepSession])
        guard pendingStop == requestID else { return }
        deadline = Task { @MainActor in
            if sent { try? await Task.sleep(for: .seconds(8)) }
            guard !Task.isCancelled, self.pendingStop == requestID else { return }
            self.busy = false; self.clearUnconfirmed = true; self.status = "TV clearing unconfirmed"
            self.endSession()
        }
    }
    private func queueRevocation(_ connection: Connection, id: String) {
        revocationsInFlight += 1
        Task { await self.revoke(connection, id: id) }
    }
    private func revoke(_ connection: Connection, id: String) async {
        defer {
            revocationsInFlight -= 1
            if revocationsInFlight == 0 && grants.isEmpty { revocationFailed = false }
        }
        let client = CompanionClient(connection: connection); defer { client.close() }
        do { _ = try await client.request("cast/sessions/" + id, method: "DELETE") }
        catch {
            revocationFailed = true
            self.error = "Playback access revocation unconfirmed."
            if !grants.contains(where: { $0.0.id == connection.id && $0.1 == id }) { grants.append((connection, id)) }
        }
    }
    private func revokeGrants() {
        let previous = grants; grants = []
        for (connection, id) in previous { queueRevocation(connection, id: id) }
    }
    func nextPhoto(_ direction: Int, manual: Bool = true) {
        guard !busy, let owner = selectionOwner, let currentID, let index = files.firstIndex(where:{$0.id == currentID}) else { return }
        let candidates = direction > 0 ? Array(files.dropFirst(index+1)) : Array(files.prefix(index).reversed())
        guard let next = candidates.first(where:{$0.castSource != nil && UTType(filenameExtension:($0.name as NSString).pathExtension)?.conforms(to:.image) == true}) else { stopSlideshow(); return }
        let wasSlideshow = slideshow
        select(next,in:files,content:nil,viewerID:owner)
        slideshow = wasSlideshow; castCurrent(manual:manual)
    }
    func toggleSlideshow() {
        if slideshow { stopSlideshow() }
        else { slideshow = true; command("manual"); scheduleSlide() }
    }
    private func scheduleSlide() {
        slideTask?.cancel()
        slideTask = Task { @MainActor in
            try? await Task.sleep(for:.seconds(5))
            guard !Task.isCancelled, self.slideshow else { return }
            self.nextPhoto(1,manual:false)
        }
    }
    func stopSlideshow() { slideshow = false; slideTask?.cancel(); slideTask = nil }
}

private struct CastFailure: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
