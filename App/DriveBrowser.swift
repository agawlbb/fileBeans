import SwiftUI
import QuickLook
import PhotosUI

@MainActor
final class DriveBrowserModel: ObservableObject {
    @Published var files: [DriveFile] = []
    @Published var current: DriveFile?
    @Published var connected = false
    @Published var capabilitiesLoaded = false
    @Published var writable = false
    @Published var modern = false
    @Published var hostingEnabled = false
    @Published var normalizationEnabled = false
    @Published var busy = false
    @Published var error: String?
    @Published var next = ""
    private(set) var client: DriveClient?
    private var pages = 1
    func load(connection: Connection, folder: String, page: String = "", refreshLoaded: Bool = false) async {
        guard !busy, connection.isGoogleDrive || connection.companionURL != nil else { return }
        busy = true; defer { busy = false }
        do {
            if client?.transport.connection != connection {
                client?.close()
                let updated = DriveClient(connection: connection)
                updated.transport.prepareForJobRetry = { try await ServerRequestRecovery.waitUntilActive() }
                client = updated
            }
            guard let client else { return }
            let capabilities = try await client.transport.capabilities()
            capabilitiesLoaded = true
            connected = capabilities.driveConnected
            writable = capabilities.driveWriteAccess == true
            normalizationEnabled = capabilities.normalizationEnabled == true
            hostingEnabled = capabilities.features?.contains("publicHostingV1") == true
            modern = capabilities.features?.contains("driveWrite") == true
            guard connected else { files = []; next = ""; current = nil; return }
            let transferJobs = try? await client.transport.jobs()
            var loaded: [DriveFile] = []
            if folder == "__drives" {
                let result = try await client.drives(page: page)
                loaded = result.drives.map { DriveFile(id: $0.id, name: $0.name, mimeType: "application/vnd.google-apps.folder", sourceRoot: true) }
                next = result.nextPageToken ?? ""
                current = nil
            } else {
                if modern && folder != "shared" { current = try await client.file(folder) } else { current = nil }
                var cursor = page
                let count = refreshLoaded ? pages : 1
                for _ in 0..<count {
                    let result = try await client.list(folder: folder, page: cursor)
                    loaded += result.files
                    cursor = result.nextPageToken ?? ""
                    if cursor.isEmpty { break }
                }
                next = cursor
            }
            if page.isEmpty { files = loaded; if !refreshLoaded { pages = 1 } }
            else { let known = Set(files.map(\.id)); files += loaded.filter { !known.contains($0.id) }; pages += 1 }
            if let jobs = transferJobs { FileActivity.shared.synchronize(jobs, connection: connection.id) }
            error = nil
        } catch {
            guard !Task.isCancelled, !(error is CancellationError),
                  (error as? URLError)?.code != .cancelled else { return }
            self.error = error.localizedDescription
        }
    }
    func perform(_ work: () async throws -> Void) async -> Bool {
        guard !busy else { return false }; busy = true; defer { busy = false }
        do { try await work(); error = nil; return true } catch { self.error = error.localizedDescription; return false }
    }
    deinit { client?.close() }
}
struct DriveBrowser: View {
    let connection: Connection
    var folder = "root"
    var title = "Google Drive"
    @StateObject private var model = DriveBrowserModel()
    @ObservedObject private var activity = FileActivity.shared
    @AppStorage("gridView") private var grid = false
    @AppStorage("sortOrder") private var sortOrder = "name"
    @State private var search = ""
    @StateObject private var downloads = BrowserDownloads()
    @State private var hosting: DriveFile?
    @State private var selecting = false
    @State private var selected = Set<String>()
    @State private var renaming: DriveFile?
    @State private var proposedName = ""
    @State private var renameSelection: TextSelection?
    @State private var newFolder = false
    @State private var deleting = false
    @State private var choosingDestination = false
    @State private var copying = true
    @State private var importing = false
    @State private var pickingPhotos = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var viewer: FolderViewerSession?
    @State private var normalizing: DriveFile?
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    private var queue: DriveUploadQueue { DriveUploadQueue.shared(connection: connection) }
    private var chosen: [DriveFile] { model.files.filter { selected.contains($0.id) } }
    @State private var visible: [DriveFile] = []
    @State private var listingTask: Task<Void, Never>?
    @State private var musicMetadata: [ThumbnailKey: MusicSortMetadata] = [:]
    private func sortValue(_ item: DriveFile) -> BrowserSortValue {
        var value = BrowserSortValue(id: item.id, name: item.name, folder: item.folder, size: item.size.flatMap(Int64.init) ?? 0,
            modified: BrowserOrdering.isModified(sortOrder) ? item.modifiedTime.flatMap(FileDates.parse) ?? .distantPast : .distantPast)
        value.music = BrowserMedia.isAudio(name: item.name, type: item.mimeType)
        if value.music {
            let key = MediaMetadataSource.drive(item, connection: connection).key
            value.musicMetadata = musicMetadata[key] ?? MediaMetadataCache.shared.sortMetadata(key)
        }
        return value
    }
    private var musicSources: [MediaMetadataSource] {
        guard sortOrder == "name", let client = model.client else { return [] }
        let files = displayedFiles.filter { !pending($0) }
        guard BrowserOrdering.isMusicFolder(files.map(sortValue)) else { return [] }
        return files.filter { canDownload($0) && BrowserMedia.isAudio(name: $0.name, type: $0.mimeType) }
            .map { .drive($0, client: client.transport) }
    }
    private func loadMusicMetadata() async {
        let sources = musicSources
        let keys = Set(sources.map(\.key))
        musicMetadata = musicMetadata.filter { keys.contains($0.key) }
        for source in sources {
            do {
                let result = try await MediaMetadataCache.shared.metadata(for: source)
                try Task.checkCancellation()
                musicMetadata[source.key] = result.sortValue
            }
            catch { if Task.isCancelled || error is CancellationError { return } }
            guard !Task.isCancelled else { return }
            updateListing()
        }
    }
    private func updateListing() {
        listingTask?.cancel()
        listingTask = Task { @MainActor in
            do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
            let values = displayedFiles, query = search, order = sortOrder
            let sortable = values.map { ($0, sortValue($0)) }
            let music = BrowserOrdering.isMusicFolder(sortable.filter { !pending($0.0) }.map { $0.1 })
            let effectiveOrder = order == "name" && music ? "music" : order
            let result = await Task.detached(priority: .userInitiated) {
                sortable.filter { query.isEmpty || $0.0.name.localizedStandardContains(query) }
                    .sorted { BrowserOrdering.precedes($0.1, $1.1, order: effectiveOrder) }.map { $0.0 }
            }.value
            guard !Task.isCancelled else { return }
            visible = result
        }
    }

    private var incoming: [ActivityFile] {
        activity.pending(connection: connection.id, source: "drive", parent: folder, canonicalParent: folder)
    }
    private var displayedFiles: [DriveFile] {
        model.files + incoming.filter { incoming in !model.files.contains { $0.name == incoming.name } }.map {
            DriveFile(id: $0.path, name: $0.name, mimeType: $0.folder ? "application/vnd.google-apps.folder" : "application/octet-stream")
        }
    }
    private func pending(_ item: DriveFile) -> Bool {
        incoming.contains { $0.name == item.name } || activity.busySource(connection: connection.id, source: "drive", path: item.id, canonicalPath: item.id)
    }
    var body: some View {
        browserWithActions
            .browserDownloads(downloads)
            .sheet(item: $hosting) { item in
                HostingEditor(connection: connection, item: CopyLocation(source: "drive", path: item.id, name: item.name), existing: nil)
            }
            .onReceive(model.$files) { _ in updateListing() }
        .onReceive(activity.$entries) { _ in updateListing() }
        .onReceive(activity.$jobs) { _ in updateListing() }
        .onChange(of: search) { _, _ in updateListing() }
        .onChange(of: sortOrder) { _, _ in updateListing() }
        .task(id: musicSources.map(\.key)) { await loadMusicMetadata() }
        .onDisappear { listingTask?.cancel() }
        .photosPicker(isPresented: $pickingPhotos, selection: $photos, matching: .any(of: [.images, .videos]))
            .fileImporter(isPresented: $importing, allowedContentTypes: [.data], allowsMultipleSelection: true) { result in
                Task {
                    do { if let parent = model.current { await queue.enqueue(try result.get(), parent: parent.id) } }
                    catch { model.error = error.localizedDescription }
                }
            }
            .onChange(of: photos) { _, picks in
                Task {
                    for pick in picks {
                        do {
                            guard let file = try await pick.loadTransferable(type: ImportedMedia.self) else { throw CocoaError(.fileReadUnknown) }
                            if let parent = model.current {
                                await queue.enqueue([file.url], parent: parent.id, scoped: false)
                                try? FileManager.default.removeItem(at: file.url.deletingLastPathComponent())
                            }
                        } catch { model.error = error.localizedDescription }
                    }
                    photos = []
                }
            }
            .fullScreenCover(item: $viewer) { FolderViewer(session: $0) }
    }
    private var browser: some View {
        BrowserFileCollection(items: visible, grid: grid, header: header, row: { item, large in entry(item, large: large) },
                              loadMore: model.next.isEmpty ? nil : { Task { await reload(page: model.next) } })
            // The hierarchy replaces the large folder heading below the controls.
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top, spacing: 0) {
                FolderBreadcrumbHeading(fallbackTitle: title)
            }
            .searchable(text: $search, prompt: "Search this folder")
            .toolbar { toolbar }
            .overlay { if model.busy && model.files.isEmpty { ProgressView() } }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 0) {
                    DriveUploadStatus(queue: queue)
                    if folder == "root", model.connected, model.modern {
                        SourceTrashBar(destination: SourceDestination(connection: connection, kind: .driveTrash))
                    }
                }
            }
            .refreshable { await reload(refreshLoaded: true) }
            .task(id: phase) {
                guard phase == .active else { return }
                queue.recover()
                await reload(refreshLoaded: true)
                guard let client = model.client else { return }
                var finished = Set((try? await client.transport.jobs())?.filter { $0.state == "completed" }.map(\.id) ?? [])
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(5)) } catch { return }
                    guard let jobs = try? await client.transport.jobs() else { continue }
                    let current = Set(jobs.filter { $0.state == "completed" }.map(\.id))
                    if current != finished { finished = current; await reload(refreshLoaded: true) }
                    activity.synchronize(jobs, connection: connection.id)
                }
            }
    }
    @ViewBuilder private var header: some View {
        if connection.companionURL == nil {
            ContentUnavailableView("Google Drive", systemImage: "externaldrive")
        } else if !model.capabilitiesLoaded {
            if let error = model.error {
                VStack(alignment: .leading, spacing: 8) {
                    Text(error).font(.callout)
                    Button("Retry") { Task { await reload() } }
                }
            } else {
                ProgressView("Checking Google Drive…")
            }
        } else if !model.connected {
            ContentUnavailableView {
                Label("Connect Google Drive", systemImage: "externaldrive")
            } description: { Text("Connect Google Drive in Settings.") }
        } else {
            if !model.writable {
                Text(model.modern ? "Drive is connected with read-only access." : "Update the companion service to enable Drive file management.")
                    .font(.callout)
            }
            if folder == "root" {
                NavigationLink("Shared with me", value: SourceDestination(connection: connection, kind: .driveFolder("shared", "Shared with me")))
                NavigationLink("Shared drives", value: SourceDestination(connection: connection, kind: .driveFolder("__drives", "Shared drives")))
            }
            if model.files.isEmpty && !model.busy { Text("No files").foregroundStyle(.secondary) }
        }
    }
    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .bottomBar) {
            if selecting {
                BrowserSelectionControls(host: chosen.count == 1 && chosen.allSatisfy(canHost) ? { hosting = chosen.first } : nil,
                        canDownload: !downloads.busy && !chosen.isEmpty && chosen.allSatisfy(canDownload),
                        download: { download(chosen) }, canCopy: !chosen.isEmpty && !chosen.contains(where: pending) && chosen.allSatisfy(\.canCopy),
                                         canMove: model.writable && !chosen.isEmpty && !chosen.contains(where: pending) && chosen.allSatisfy(\.canMove),
                                         canDelete: model.writable && !chosen.isEmpty && !chosen.contains(where: pending) && chosen.allSatisfy(\.canTrash),
                                         copy: { copying = true; choosingDestination = true },
                                         move: { copying = false; choosingDestination = true },
                                         delete: { deleting = true }, done: { selecting = false; selected.removeAll() },
                                         selectAll: { selected = Set(visible.filter { !pending($0) && $0.sourceRoot != true }.map(\.id)) })
                    .disabled(model.busy)
            }
        }

        ToolbarItemGroup(placement: .topBarTrailing) {
            if selecting {
                Button("Select All") { selected = Set(visible.filter { !pending($0) }.map(\.id)) }
                Button("Done") { selecting = false; selected.removeAll() }
            } else {
                BrowserViewOptions(grid: $grid, sortOrder: $sortOrder, select: { selecting = true }, refresh: { Task { await reload(refreshLoaded: true) } })
                if model.writable && model.current?.capabilities?.canAddChildren == true {
                    Menu {
                        Button("New Folder", systemImage: "folder.badge.plus") { proposedName = ""; newFolder = true }
                        Button("Upload Files", systemImage: "arrow.up.doc") { importing = true }
                        Button("Upload Photos or Videos", systemImage: "photo") { pickingPhotos = true }
                    } label: { Label("Add", systemImage: "plus") }
                }
            }
        }
    }
    private var browserWithAlerts: some View {
        browser
            .alert("Google Drive", isPresented: Binding(get: { model.error != nil || activity.errors[connection.id] != nil }, set: { if !$0 { model.error = nil; activity.errors[connection.id] = nil } })) {
                Button("OK") { model.error = nil; activity.errors[connection.id] = nil }
            } message: { Text(model.error ?? activity.errors[connection.id] ?? "") }
            .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil; renameSelection = nil } })) {
                TextField("Name", text: $proposedName, selection: $renameSelection)
                Button("Cancel", role: .cancel) { renaming = nil; renameSelection = nil }
                Button("Save") {
                    guard let item = renaming else { return }; renaming = nil; renameSelection = nil
                    mutate(DriveMutationRequest(action: "rename", fileId: item.id, name: proposedName, version: item.version))
                }
            }
            .alert("New Folder", isPresented: $newFolder) {
                TextField("Name", text: $proposedName)
                Button("Cancel", role: .cancel) {}
                Button("Create") { if let current = model.current { mutate(DriveMutationRequest(action: "folder", parent: current.id, name: proposedName)) } }
            }
    }
    private var browserWithConfirmations: some View {
        browserWithAlerts
            .confirmationDialog("Delete \(chosen.count) items?", isPresented: $deleting, titleVisibility: .visible) {
                Button("Move to Trash", role: .destructive) {
                    let items = chosen
                    Task {
                        guard let client = model.client else { return }
                        let ids = activity.begin(items.map { ActivityFile(source: "drive", path: $0.id, name: $0.name, folder: $0.folder) },
                                                 connection: connection.id, operation: "delete")
                        var failures: [String] = []
                        for (i,item) in items.enumerated() {
                            do { try await client.mutate(DriveMutationRequest(action: "trash", fileId: item.id, version: item.version)); model.files.removeAll { $0.id == item.id } }
                            catch { failures.append(item.name + ": " + error.localizedDescription) }
                            activity.finish([ids[i]])
                        }
                        selected.removeAll(); selecting = false; await reload(refreshLoaded: true)
                        if !failures.isEmpty { model.error = failures.joined(separator: "\n") }
                    }
                }
            }
            .confirmationDialog("Import and normalize this item into VPS pics? Drive files remain unchanged.", isPresented: Binding(get: { normalizing != nil }, set: { if !$0 { normalizing = nil } }), titleVisibility: .visible) {
                if let item = normalizing { Button("Import to VPS pics") {
                    normalizing = nil
                    Task {
                        let client = NormalizationClient(connection: connection); defer { client.close() }
                        _ = await model.perform { try await client.submit(.init(source: "drive", path: item.id)) }
                    }
                } }
            }
    }
    private var browserWithActions: some View {
        browserWithConfirmations
            .sheet(isPresented: $choosingDestination) {
                NavigationStack {
                    SourceDestinationPicker(connection: connection, mode: copying ? .copy : .driveMove,
                                            excludedLocal: [], excludedDrive: Set(chosen.filter(\.folder).map(\.id))) { destination in
                        let items = chosen; let isCopy = copying; choosingDestination = false
                        Task {
                            let target: CopyLocation
                            switch destination.destination {
                            case .local(let item): target = CopyLocation(source: item.source, path: item.file.path, name: item.file.name)
                            case .drive(let item): target = CopyLocation(source: "drive", path: item.id, name: item.name)
                            }
                            let ids = activity.begin(items.map { ActivityFile(source: "drive", path: $0.id, name: $0.name, folder: $0.folder) },
                                connection: connection.id, operation: isCopy ? "copy" : "move", destination: target)
                            var failures: [String] = []
                            do {
                                guard target.source == "drive" || !items.contains(where: \.nativeDocument) else { throw APIError.forbidden }
                                let job = try await SourceTransfers.submit(origin: connection, destination: destination.connection,
                                    copy: BackgroundCopy(items: items.map { CopyLocation(source: "drive", path: $0.id, name: $0.name) },
                                        destination: target, operation: isCopy ? "copy" : "move"))
                                activity.attach(job, ids: ids, connection: connection.id)
                            } catch { activity.finish(ids); failures.append(error.localizedDescription) }
                            selected.removeAll(); selecting = false; await reload(refreshLoaded: true)
                            if !failures.isEmpty { model.error = failures.joined(separator: "\n") }
                        }
                    }.toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { choosingDestination = false } } }
                }
            }
    }
    @ViewBuilder private func entry(_ item: DriveFile, large: Bool) -> some View {
        Group {
            if item.folder && !selecting {
                NavigationLink(value: SourceDestination(connection: connection, kind: .driveFolder(item.id, item.name))) { cell(item, large: large) }
            } else {
                Button {
                    if selecting { if selected.contains(item.id) { selected.remove(item.id) } else { selected.insert(item.id) } }
                    else { open(item) }
                } label: { cell(item, large: large) }.buttonStyle(.plain)
            }
        }
        .contextMenu {
            if canHost(item) { Button("Host File", systemImage: "link") { hosting = item } }
            if canDownload(item) {
                Button("Download", systemImage: "arrow.down.doc") { download([item]) }.disabled(downloads.busy)
            }
            if model.normalizationEnabled && (item.folder || item.downloadable) {
                Button("Normalize to VPS pics", systemImage: "film.stack") { normalizing = item }
            }
            if item.canCopy { Button("Copy", systemImage: "doc.on.doc") { selected = [item.id]; copying = true; choosingDestination = true } }
            if model.writable && item.canRename {
                Button("Rename", systemImage: "pencil") {
                    proposedName = item.name
                    renameSelection = RenameText.selection(for: proposedName, isDirectory: item.folder || item.nativeDocument)
                    renaming = item
                }
            }
            if model.writable && item.canMove { Button("Move", systemImage: "folder") { selected = [item.id]; copying = false; choosingDestination = true } }
            if !item.folder { Button("Open", systemImage: "arrow.up.right.square") { open(item) } }
            if model.writable && item.canTrash { Button("Delete", systemImage: "trash", role: .destructive) { selected = [item.id]; deleting = true } }
        }.disabled(model.busy || pending(item))
    }
    private func cell(_ item: DriveFile, large: Bool) -> some View {
        BrowserItemCell(name: item.name, size: item.size.flatMap(Int64.init), folder: item.folder, large: large,
                        selecting: selecting, selected: selected.contains(item.id),
                        thumbnail: DriveThumbnailView(connection: connection, item: item, enabled: model.modern && !item.id.hasPrefix("pending:")), pending: pending(item),
                        musicSource: canDownload(item) && BrowserMedia.isAudio(name: item.name, type: item.mimeType) ? .drive(item, connection: connection) : nil)
    }
    private func reload(page: String = "", refreshLoaded: Bool = false) async { await model.load(connection: connection, folder: folder, page: page, refreshLoaded: refreshLoaded) }
    private func mutate(_ request: DriveMutationRequest) {
        Task {
            guard let client = model.client else { return }
            if await model.perform({ try await client.mutate(request) }) { await reload(refreshLoaded: true) }
        }
    }
    private func canHost(_ item: DriveFile) -> Bool { model.hostingEnabled && item.downloadable && !pending(item) }
    private func canDownload(_ item: DriveFile) -> Bool { item.downloadable && !pending(item) }
    private func download(_ items: [DriveFile]) {
        guard let client = model.client, items.allSatisfy(canDownload) else { return }
        Task {
            do {
                try await downloads.prepare(items.map { item in
                    DownloadFile(name: item.name) { try await client.transport.download("drive/files/" + item.id + "/content") }
                })
            } catch { model.error = error.localizedDescription }
        }
    }
    private func open(_ item: DriveFile) {
        guard let client = model.client else { return }
        if item.nativeDocument {
            guard let address = item.webViewLink.flatMap(URL.init(string:)),
                  address.scheme == "https", let host = address.host,
                  host == "google.com" || host.hasSuffix(".google.com") else { return }
            openURL(address)
            return
        }
        let files = visible.filter {
            $0.downloadable && !pending($0) && FolderViewerSession.canView(name: $0.name, media: BrowserMedia.isMedia(name: $0.name, type: $0.mimeType))
        }
        viewer = FolderViewerSession(files: files.map { file in
            let audio = BrowserMedia.isAudio(name: file.name, type: file.mimeType)
            let media = BrowserMedia.isMedia(name: file.name, type: file.mimeType)
            return FolderViewerFile(id: file.id, name: file.name, media: media, audio: audio) {
                let path = "drive/files/" + file.id + "/content"
                if media {
                    let request = try client.transport.authorizedRequest(path)
                    return .movie(Movie(name: file.name,
                        stream: MediaStream(client: client.transport, request: request, name: file.name), isAudio: audio,
                        metadataSource: .drive(file, client: client.transport)))
                }
                return .preview(try await FolderViewerSession.prepare(name: file.name) {
                    try await client.transport.download(path)
                })
            }
        }, selected: item.id)

    }
}
struct DriveThumbnailView: View {
    let connection: Connection
    let item: DriveFile
    let enabled: Bool
    @State private var image: UIImage?
    @State private var imageKey: ThumbnailKey?
    private var canPreview: Bool { enabled && !item.folder && item.hasThumbnail == true }
    private var displayedImage: UIImage? {
        guard canPreview else { return nil }
        return (imageKey == key ? image : nil) ?? ThumbnailCache.shared.cachedImage(for: key)
    }
    private var key: ThumbnailKey {
        ThumbnailKey(connection: connection.id, provider: "drive", source: item.driveId ?? "",
                     file: item.id, revision: item.version ?? item.modifiedTime ?? "")
    }
    private var metadataSource: MediaMetadataSource? {
        guard enabled, item.downloadable, BrowserMedia.isMedia(name: item.name, type: item.mimeType) else { return nil }
        return .drive(item, connection: connection)
    }
    var body: some View {
        EmbeddedArtworkThumbnail(source: metadataSource) {
            if let image = displayedImage { Image(uiImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 6)) }
            else { Image(systemName: item.folder ? "folder.fill" : item.media ? "play.rectangle" : "doc").resizable().scaledToFit().padding(8).foregroundStyle(item.folder ? Color.accentColor : .secondary) }
        }
        .accessibilityHidden(true)
        .task(id: ThumbnailLoadID(key: key, enabled: canPreview)) {
            guard canPreview else { image = nil; imageKey = nil; return }
            do {
                let thumbnail = try await ThumbnailCache.shared.image(for: key) {
                    let client = CompanionClient(connection: connection); defer { client.close() }
                    return try await client.request("drive/files/" + item.id + "/thumbnail")
                }
                try Task.checkCancellation()
                image = thumbnail
                imageKey = key
            } catch { /* Keep the file-type icon. */ }
        }
    }
}
struct DriveUploadStatus: View {
    @ObservedObject var queue: DriveUploadQueue
    var body: some View {
        if queue.busy {
            HStack {
                VStack(alignment: .leading) { Text(queue.name).lineLimit(1); Text(queue.phase).font(.caption); ProgressView(value: queue.progress) }
                Button("Cancel", systemImage: "xmark") { queue.cancel() }.labelStyle(.iconOnly)
            }.padding().background(.regularMaterial)
        } else if queue.canRetry {
            VStack { if let error = queue.error { Text(error).font(.caption).foregroundStyle(.red) }; Button("Retry Upload") { queue.retry() } }.padding().background(.regularMaterial)
        } else if let error = queue.error { Text(error).font(.caption).foregroundStyle(.red).padding() }
    }
}
