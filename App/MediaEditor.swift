import SwiftUI
import AVKit
import CryptoKit

struct MediaEditContext: Identifiable {
    let id = UUID()
    let connection: Connection
    let source: String
    let path: String
    var saved: () -> Void = {}
}

struct MediaEditInfo: Decodable {
    let editable: Bool
    let original: ArchiveEndpoint?
    let revision: String?
    let image: Bool
    let width: Int
    let height: Int
    let duration: Double
}
struct MediaEditCrop: Codable, Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    static let full = Self(x: 0, y: 0, width: 1, height: 1)
}
struct MediaEditRequest: Codable {
    let source: String
    let path: String
    let revision: String
    let turns: Int
    let crop: MediaEditCrop?
    let start: Double
    let end: Double
}
struct MediaEditJob: Decodable {
    let id: String
    let state: String
    let error: String?
}

enum MediaEditGeometry {
    static func moved(_ crop: MediaEditCrop, dx: Double, dy: Double) -> MediaEditCrop {
        var result = crop
        result.x = min(max(0, crop.x + dx), 1 - crop.width)
        result.y = min(max(0, crop.y + dy), 1 - crop.height)
        return result
    }
    static func resized(_ crop: MediaEditCrop, corner: Int, dx: Double, dy: Double) -> MediaEditCrop {
        let left = corner == 0 || corner == 2
        let top = corner < 2
        let x1 = left ? min(max(0, crop.x + dx), crop.x + crop.width - 0.05) : crop.x
        let y1 = top ? min(max(0, crop.y + dy), crop.y + crop.height - 0.05) : crop.y
        let x2 = left ? crop.x + crop.width : max(min(1, crop.x + crop.width + dx), crop.x + 0.05)
        let y2 = top ? crop.y + crop.height : max(min(1, crop.y + crop.height + dy), crop.y + 0.05)
        return .init(x: x1, y: y1, width: x2 - x1, height: y2 - y1)
    }
}

struct MediaEditor: View {
    let context: MediaEditContext
    @Environment(\.dismiss) private var dismiss
    @State private var active: MediaEditContext?
    @State private var info: MediaEditInfo?
    @State private var photo: UIImage?
    @State private var movie: Movie?
    @State private var temporary: URL?
    @State private var client: CompanionClient?
    @State private var filesystem: FilesystemClient?
    @State private var turns = 0
    @State private var crop = MediaEditCrop.full
    @State private var start = 0.0
    @State private var end = 0.0
    @State private var busy = false
    @State private var submitted = false
    @State private var error: String?
    @State private var discarding = false
    @State private var pollTask: Task<Void, Never>?
    @State private var playbackObserver: Any?
    @State private var jobID: String?

    private var changed: Bool {
        guard let info else { return false }
        return info.image ? turns != 0 || crop != .full : start > 0 || end < info.duration
    }
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let info, !info.editable, let original = info.original {
                    ContentUnavailableView {
                        Label("Edit the Original", systemImage: "photo.on.rectangle")
                    } description: {
                        Text(original.path)
                    } actions: {
                        Button("Open Original") { Task { await openOriginal(original) } }.disabled(busy)
                    }
                } else if let info, info.editable {
                    if info.image, let photo {
                        PhotoEditCanvas(image: photo, crop: $crop)
                            .disabled(busy || submitted)
                        HStack(spacing: 36) {
                            Button("Rotate Left", systemImage: "rotate.left") { rotate(-1) }
                            Button("Rotate Right", systemImage: "rotate.right") { rotate(1) }
                            Button("Reset Crop", systemImage: "crop.rotate") { crop = .full }
                        }.labelStyle(.iconOnly).font(.title2).padding().disabled(busy || submitted)
                    } else if let movie {
                        VideoPlayer(player: movie.player)
                            .disabled(busy || submitted)
                        VStack {
                            HStack { Text("Start"); Spacer(); Text(start, format: .number.precision(.fractionLength(2))).monospacedDigit() }
                            Slider(value: $start, in: 0...max(0.001, end - 0.1)) { editing in
                                if !editing { seekToStart() }
                            }.accessibilityLabel("Trim Start")
                            HStack { Text("End"); Spacer(); Text(end, format: .number.precision(.fractionLength(2))).monospacedDigit() }
                            Slider(value: $end, in: min(info.duration, start + 0.1)...max(info.duration, start + 0.1)) { editing in
                                if !editing { seekToStart() }
                            }.accessibilityLabel("Trim End")
                            Button("Play Selection", systemImage: "play.fill") { seekToStart(); movie.player.play() }
                        }.padding().disabled(busy || submitted)
                    }
                } else if !busy, error == nil {
                    ProgressView()
                }
                if let error {
                    Text(error).foregroundStyle(.red).padding(.horizontal)
                    if submitted { Button("Check Status") { poll() }.disabled(busy) }
                    else if info == nil { Button("Retry") { Task { await load(active ?? context) } }.disabled(busy) }
                }
                if busy { ProgressView(submitted ? "Saving…" : "Loading…") }
            }
            .navigationTitle("Edit")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(submitted ? "Done" : "Cancel") {
                        if changed && !submitted { discarding = true } else { dismiss() }
                    }.disabled(busy && !submitted)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(!changed || busy || submitted || photo == nil && movie == nil)
                }
            }
            .disabled(busy && !submitted)
            .confirmationDialog("Discard Changes?", isPresented: $discarding, titleVisibility: .visible) {
                Button("Discard Changes", role: .destructive) { dismiss() }
            }
        }
        .interactiveDismissDisabled(changed && !submitted || busy && !submitted)
        .task(id: active?.id ?? context.id) { await load(active ?? context) }
        .onDisappear { cleanup() }
        .onReceive(NotificationCenter.default.publisher(for: .fileBeansProtectionChanged)) { _ in cleanup(); dismiss() }
    }

    @MainActor private func load(_ target: MediaEditContext) async {
        cleanup(); active = target; busy = true; error = nil; info = nil
        defer { busy = false }
        let companion = CompanionClient(connection: target.connection)
        let files = FilesystemClient(connection: target.connection)
        client = companion; filesystem = files
        do {
            let caps = try await companion.capabilities()
            guard caps.features?.contains("mediaEditsV1") == true else {
                throw NSError(domain: "fileBeans.MediaEdit", code: 1, userInfo: [NSLocalizedDescriptionKey: "Editing unavailable on this server."])
            }
            let location = try companion.sourceLocation(CopyLocation(source: target.source, path: target.path))
            let details = try JSONDecoder().decode(MediaEditInfo.self, from: await companion.request("media-edits/info", query: ["source": location.source, "path": location.path]))
            try Task.checkCancellation()
            info = details; start = 0; end = details.duration; turns = 0; crop = .full
            guard details.editable else { return }
            // Pin the editor to the revision probed by the server.
            let resource = try await files.resource(source: target.source, path: target.path)
            guard resource.revision == details.revision else { throw APIError.conflict }
            if details.image {
                let file = try await files.download(source: target.source, path: target.path)
                temporary = file
                try Task.checkCancellation()
                let latest = try await files.resource(source: target.source, path: target.path)
                guard latest.revision == details.revision else { throw APIError.conflict }
                guard let image = UIImage(contentsOfFile: file.path) else { throw APIError.incompatible }
                photo = preview(image, turns: 0)
            } else {
                let request = try await files.streamRequest(source: target.source, path: target.path)
                let name = (target.path as NSString).lastPathComponent
                let item = Movie(name: name, stream: MediaStream(client: files, request: request, name: name))
                movie = item
                try await item.playIfNeeded(); item.player.pause()
                playbackObserver = item.player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.05, preferredTimescale: 600), queue: .main) { time in
                    Task { @MainActor in
                        if time.seconds >= end { item.player.pause() }
                    }
                }
            }
        } catch {
            cleanup(); info = nil
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
    @MainActor private func openOriginal(_ original: ArchiveEndpoint) async {
        do {
            let current = active ?? context
            let owner: Connection
            if let server = original.server, server != current.connection.serverID {
                guard let connection = try SharedStore().connections().first(where: { $0.serverID == server }) else { throw APIError.missing }
                owner = connection
            } else { owner = current.connection }
            let scope = try SharedStore().sourceScope(owner.id, source: original.source)
            guard FilePath.contains(original.path, in: scope) else { throw APIError.forbidden }
            let path = scope == "/" ? original.path : FilePath.normalized(String(original.path.dropFirst(FilePath.normalized(scope).count)))
            active = MediaEditContext(connection: owner, source: original.source, path: path, saved: context.saved)
        } catch { self.error = error.localizedDescription }
    }
    @MainActor private func rotate(_ delta: Int) {
        turns = (turns + delta + 4) % 4; crop = .full
        if let temporary, let image = UIImage(contentsOfFile: temporary.path) { photo = preview(image, turns: turns) }
    }
    @MainActor private func preview(_ image: UIImage, turns: Int) -> UIImage {
        let factor = min(1, 1600 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * factor, height: image.size.height * factor)
        let rotated = turns % 2 == 0 ? size : CGSize(width: size.height, height: size.width)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        return UIGraphicsImageRenderer(size: rotated, format: format).image { renderer in
            let cg = renderer.cgContext
            cg.translateBy(x: rotated.width / 2, y: rotated.height / 2)
            cg.rotate(by: CGFloat(turns) * .pi / 2)
            image.draw(in: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
        }
    }
    @MainActor private func seekToStart() {
        movie?.player.pause()
        movie?.player.seek(to: CMTime(seconds: start, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }
    @MainActor private func save() async {
        guard let target = active, let client, let info, let revision = info.revision else { return }
        busy = true; error = nil; movie?.player.pause()
        do {
            let location = try client.sourceLocation(CopyLocation(source: target.source, path: target.path))
            let request = MediaEditRequest(source: location.source, path: location.path, revision: revision, turns: turns,
                                          crop: info.image && crop != .full ? crop : nil, start: info.image ? 0 : start, end: info.image ? 0 : end)
            let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
            let data = try encoder.encode(request)
            // Same file revision and edit retain the same key across retries/restarts.
            let identity = Data(target.connection.id.uuidString.utf8) + data
            let key = SHA256.hash(data: identity).map { String(format: "%02x", $0) }.joined()
            let job = try JSONDecoder().decode(MediaEditJob.self, from: await client.request("media-edits/jobs", method: "POST", body: data, key: key))
            jobID = job.id; submitted = true; busy = false; poll()
        } catch { self.error = error.localizedDescription; busy = false }
    }
    @MainActor private func poll() {
        pollTask?.cancel()
        pollTask = Task { @MainActor in
            guard let client, let jobID else { return }
            busy = true; error = nil
            defer { busy = false }
            do {
                while !Task.isCancelled {
                    let job = try JSONDecoder().decode(MediaEditJob.self, from: await client.request("media-edits/jobs/" + jobID))
                    if job.state == "completed" {
                        await ThumbnailCache.shared.clear(connection: context.connection.id)
                        context.saved(); dismiss(); return
                    }
                    if job.state == "failed" {
                        throw NSError(domain: "fileBeans.MediaEdit", code: 2, userInfo: [NSLocalizedDescriptionKey: job.error ?? "Edit failed."])
                    }
                    error = job.error
                    try await Task.sleep(for: .seconds(2))
                }
            } catch is CancellationError {} catch { self.error = error.localizedDescription }
        }
    }
    @MainActor private func cleanup() {
        pollTask?.cancel(); pollTask = nil
        if let playbackObserver { movie?.player.removeTimeObserver(playbackObserver) }
        playbackObserver = nil; movie?.stop(); movie = nil
        if let temporary { try? FileManager.default.removeItem(at: temporary) }
        temporary = nil; photo = nil
        filesystem?.close(); filesystem = nil; client?.close(); client = nil
    }
}

private struct PhotoEditCanvas: View {
    let image: UIImage
    @Binding var crop: MediaEditCrop
    @State private var dragOrigin: MediaEditCrop?
    var body: some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / image.size.width, geometry.size.height / image.size.height)
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            ZStack(alignment: .topLeading) {
                Image(uiImage: image).resizable().frame(width: size.width, height: size.height)
                Rectangle().fill(.black.opacity(0.35))
                    .mask {
                        Path { path in
                            path.addRect(CGRect(origin: .zero, size: size))
                            path.addRect(CGRect(x: crop.x * size.width, y: crop.y * size.height, width: crop.width * size.width, height: crop.height * size.height))
                        }.fill(style: FillStyle(eoFill: true))
                    }.allowsHitTesting(false)
                Rectangle().stroke(.white, lineWidth: 2)
                    .background(.clear).contentShape(Rectangle())
                    .frame(width: crop.width * size.width, height: crop.height * size.height)
                    .offset(x: crop.x * size.width, y: crop.y * size.height)
                    .gesture(DragGesture().onChanged { value in
                        if dragOrigin == nil { dragOrigin = crop }
                        crop = MediaEditGeometry.moved(dragOrigin ?? crop, dx: value.translation.width / size.width, dy: value.translation.height / size.height)
                    }.onEnded { _ in dragOrigin = nil })
                    .accessibilityLabel("Crop Area")
                ForEach(0..<4) { corner in
                    let x = crop.x + (corner % 2 == 0 ? 0 : crop.width)
                    let y = crop.y + (corner < 2 ? 0 : crop.height)
                    Circle().fill(.white).frame(width: 24, height: 24)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                        .position(x: x * size.width, y: y * size.height)
                        .gesture(DragGesture().onChanged { value in
                            if dragOrigin == nil { dragOrigin = crop }
                            crop = MediaEditGeometry.resized(dragOrigin ?? crop, corner: corner, dx: value.translation.width / size.width, dy: value.translation.height / size.height)
                        }.onEnded { _ in dragOrigin = nil })
                        .accessibilityLabel("Crop Corner \(corner + 1)")
                }
            }
            .frame(width: size.width, height: size.height)
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }.padding(24)
    }
}
