import SwiftUI
import QuickLook
import UniformTypeIdentifiers
import AVFoundation

struct FolderViewerFile: Identifiable {
    let id: String
    let name: String
    let canPrefetch: Bool
    let isAudio: Bool
    let castSource: CastSource?
    let load: () async throws -> FolderViewerContent

    init(id: String, name: String, media: Bool = false, audio: Bool? = nil, castSource: CastSource? = nil, load: @escaping () async throws -> FolderViewerContent) {
        self.id = id; self.name = name; self.load = load; self.castSource = castSource
        isAudio = audio ?? BrowserMedia.isAudio(name: name)
        let type = UTType(filenameExtension: (name as NSString).pathExtension)
        canPrefetch = media || type?.conforms(to: .image) == true || type?.conforms(to: .audiovisualContent) == true
    }
}

enum FolderViewerContent {
    case document(URL)
    case image(URL, UIImage)
    case movie(Movie)

    @MainActor func release() {
        switch self {
        case .document(let url), .image(let url, _):
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
        case .movie(let movie): movie.stop(); movie.stream.clearCache()
        }
    }

    static func preview(_ url: URL) -> Self {
        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true,
           let image = UIImage(contentsOfFile: url.path) {
            return .image(url, image)
        }
        return .document(url)
    }
}

/// Own downloads independently of SwiftUI's offscreen page lifetime.
@MainActor
final class FolderViewerCache: ObservableObject {
    @Published private(set) var contents: [String: FolderViewerContent] = [:]
    @Published private(set) var errors: [String: String] = [:]
    private let files: [FolderViewerFile]
    private var tasks: [String: Task<Void, Never>] = [:]
    private var wanted = Set<String>()
    @Published private(set) var selectedID: String?
    private var playbackTask: Task<Void, Never>?
    private var playbackID = UUID()
    private var nextAudioTask: Task<Void, Never>?
    private var nextAudioTaskID = UUID()
    private var transitionSession: AudioPlaybackSession?
    private var observers: [NSObjectProtocol] = []

    init(files: [FolderViewerFile]) {
        self.files = files
        for name in [Notification.Name.AVPlayerItemDidPlayToEndTime, .fileBeansProtectionChanged] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                MainActor.assumeIsolated {
                    if name == .fileBeansProtectionChanged { self?.clear() }
                    else if let item = note.object as? AVPlayerItem { self?.completed(item) }
                }
            })
        }
    }

    deinit { for observer in observers { NotificationCenter.default.removeObserver(observer) } }

    func select(_ id: String, preservingAudio: Bool = false) {
        guard let index = files.firstIndex(where: { $0.id == id }) else { clear(); return }
        if !preservingAudio, selectedID != id, let selectedID, let content = contents[selectedID], case .movie(let movie) = content {
            movie.stop()
        }
        playbackTask?.cancel(); playbackTask = nil; playbackID = UUID()
        nextAudioTask?.cancel(); nextAudioTask = nil; nextAudioTaskID = UUID()
        if !files[index].isAudio { transitionSession?.finishTransition(); transitionSession = nil }
        selectedID = id
        wanted = [id]
        for neighbor in [index - 1, index + 1] where files.indices.contains(neighbor) && files[neighbor].canPrefetch {
            wanted.insert(files[neighbor].id)
        }
        if let next = nextAudioID() { wanted.insert(next) }
        evict()
        // Speculative failures do not prevent a fresh foreground attempt.
        errors.removeValue(forKey: id)
        start(files[index])
        if contents[id] != nil { playSelectedAudio(); warmNeighbors() }
    }

    func retry(_ file: FolderViewerFile) { errors.removeValue(forKey: file.id); start(file) }

    func trimToSelected() {
        wanted = Set(selectedID.map { [$0] } ?? [])
        if let next = nextAudioID() { wanted.insert(next) }
        evict()
    }

    func clear() {
        playbackTask?.cancel(); playbackTask = nil; playbackID = UUID()
        nextAudioTask?.cancel(); nextAudioTask = nil; nextAudioTaskID = UUID()
        selectedID = nil; wanted = []; evict()
        transitionSession?.finishTransition(); transitionSession = nil
    }

    private func nextAudioID() -> String? {
        guard let id = selectedID else { return nil }
        return FolderViewerSession(files: files, selected: id).nextMusicFile(after: id)
    }

    private func completed(_ item: AVPlayerItem) {
        guard let id = selectedID, let content = contents[id], case .movie(let movie) = content,
              FolderViewerSession(files: files, selected: id).nextMusicFile(after: id, completed: item, movie: movie) != nil else { return }
        if movie.audioSession.hasPreparedSuccessor(after: item) { return }
        advanceAudio()
    }

    private func advanceAudio() {
        guard let next = nextAudioID(), let id = selectedID, let content = contents[id], case .movie(let movie) = content else { return }
        if movie.audioSession.advancePrepared() { return }
        transitionSession = movie.audioSession
        movie.audioSession.beginTransition { [weak self] in
            guard let self, let selectedID = self.selectedID else { return }
            self.playbackTask?.cancel(); self.playbackTask = nil; self.playbackID = UUID()
            self.tasks.removeValue(forKey: selectedID)?.cancel()
            self.contents.removeValue(forKey: selectedID)?.release()
            self.errors[selectedID] = "Playback timed out."
        }
        select(next)
    }

    private func playSelectedAudio() {
        guard playbackTask == nil, let id = selectedID,
              files.first(where: { $0.id == id })?.isAudio == true,
              let content = contents[id], case .movie(let movie) = content, movie.isAudio else { return }
        movie.audioQueue = self
        if nextAudioID() != nil { movie.nextAudio = { [weak self] in self?.advanceAudio() } }
        else { movie.nextAudio = nil }
        let run = UUID(); playbackID = run
        playbackTask = Task { @MainActor [weak self] in
            do {
                try await movie.playIfNeeded()
                if let self, !Task.isCancelled, self.selectedID == id { self.prepareNextAudio() }
            }
            catch {
                if !Task.isCancelled, let self, self.selectedID == id { self.errors[id] = error.localizedDescription }
            }
            guard let self, self.playbackID == run else { return }
            self.playbackTask = nil
        }
    }

    /// Called by the native queue, including while SwiftUI is inactive.
    func audioDidAdvance(to movie: Movie) {
        guard let entry = contents.first(where: { _, content in
            if case .movie(let candidate) = content { return candidate === movie }
            return false
        }) else { return }
        select(entry.key, preservingAudio: true)
    }

    private func prepareNextAudio() {
        guard nextAudioTask == nil, let id = selectedID, let next = nextAudioID(),
              let currentContent = contents[id], case .movie(let current) = currentContent,
              current.audioSession.movie === current,
              let nextContent = contents[next], case .movie(let following) = nextContent else { return }
        following.audioQueue = self
        let run = UUID(); nextAudioTaskID = run
        nextAudioTask = Task { @MainActor [weak self] in
            do { try await current.audioSession.prepareNext(following, after: current) }
            catch { /* Foreground selection can retry an unavailable neighbor. */ }
            guard let self, self.nextAudioTaskID == run else { return }
            self.nextAudioTask = nil
        }
    }

    private func evict() {
        for id in Array(tasks.keys) where !wanted.contains(id) { tasks.removeValue(forKey: id)?.cancel() }
        for id in Array(contents.keys) where !wanted.contains(id) { contents.removeValue(forKey: id)?.release() }
        errors = errors.filter { wanted.contains($0.key) }
    }

    private func warmNeighbors() {
        for file in files where wanted.contains(file.id) && file.id != selectedID { start(file) }
    }

    private func start(_ file: FolderViewerFile) {
        guard wanted.contains(file.id), tasks[file.id] == nil else { return }
        if let content = contents[file.id] {
            // A movie opened first has no speculative head yet. Warm it when
            // it becomes a neighbor too, so swiping backward benefits equally.
            if file.id != selectedID, case .movie(let movie) = content {
                tasks[file.id] = Task(priority: .utility) { @MainActor [weak self] in
                    try? await movie.stream.prefetch()
                    guard !Task.isCancelled else { return }
                    self?.tasks.removeValue(forKey: file.id)
                }
            }
            return
        }
        let speculative = file.id != selectedID
        tasks[file.id] = Task(priority: speculative ? .utility : .userInitiated) { @MainActor [weak self] in
            do {
                let loaded = try await file.load()
                if speculative, case .movie(let movie) = loaded { try? await movie.stream.prefetch() }
                guard let self, !Task.isCancelled, self.wanted.contains(file.id) else { loaded.release(); return }
                self.tasks.removeValue(forKey: file.id)
                self.contents[file.id] = loaded
                if self.selectedID == file.id { self.playSelectedAudio(); self.warmNeighbors() }
                else { self.prepareNextAudio() }
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.tasks.removeValue(forKey: file.id)
                // A failed neighbor is retried when selectedID, without an offscreen alert.
                if self.selectedID == file.id { self.errors[file.id] = error.localizedDescription }
            }
        }
    }
}

struct FolderViewerSession: Identifiable {
    let id = UUID()
    let files: [FolderViewerFile]
    let selected: String

    func nextMusicFile(after id: String) -> String? {
        guard let index = files.firstIndex(where: { $0.id == id }), files[index].isAudio else { return nil }
        return files.dropFirst(index + 1).first(where: \.isAudio)?.id
    }

    @MainActor func nextMusicFile(after id: String, completed item: AVPlayerItem, movie: Movie) -> String? {
        guard movie.isAudio, movie.player.currentItem === item, item.status == .readyToPlay, movie.playbackError == nil else { return nil }
        return nextMusicFile(after: id)
    }

    static func canView(name: String, media: Bool) -> Bool {
        // Folder entries are remote: Quick Look cannot inspect them before download.
        if media { return true }
        guard let type = UTType(filenameExtension: (name as NSString).pathExtension) else { return false }
        return [UTType.image, .pdf, .text, .rtf, .spreadsheet, .presentation,
                .compositeContent, .threeDContent].contains { type.conforms(to: $0) }
    }

    static func prepare(name: String, download: () async throws -> URL) async throws -> URL {
        _ = try FilePath.child(name, in: "/")
        let file = try await download()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do {
            try Task.checkCancellation()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let target = directory.appendingPathComponent(name)
            try FileManager.default.moveItem(at: file, to: target)
            return target
        } catch {
            try? FileManager.default.removeItem(at: file)
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }
}

/// Multiple windows may independently keep media visible.
@MainActor
private enum MediaScreenAwake {
    static var viewers = Set<UUID>()

    static func update(_ viewer: UUID, enabled: Bool) {
        if enabled { viewers.insert(viewer) } else { viewers.remove(viewer) }
        UIApplication.shared.isIdleTimerDisabled = !viewers.isEmpty
    }
}

/// One presentation and player survive full-screen changes and folder paging.
struct FolderViewer: View {
    let session: FolderViewerSession
    @State private var selected: String
    @StateObject private var cache: FolderViewerCache
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = false
    @State private var wakeID = UUID()
    @State private var fullScreen = false
    @State private var showingCast = false

    private var selectedVideo: Bool {
        if let content = cache.contents[selected], case .movie(let movie) = content { return !movie.isAudio }
        guard let file = session.files.first(where: { $0.id == selected }) else { return false }
        return !file.isAudio && UTType(filenameExtension: (file.name as NSString).pathExtension)?.conforms(to: .movie) == true
    }

    private func updateScreenAwake() {
        let media = session.files.first(where: { $0.id == selected })?.canPrefetch == true
        MediaScreenAwake.update(wakeID, enabled: visible && scenePhase == .active && media)
    }

    init(session: FolderViewerSession) {
        self.session = session
        _selected = State(initialValue: session.selected)
        _cache = StateObject(wrappedValue: FolderViewerCache(files: session.files))
    }

    var body: some View {
        ZStack {
            TabView(selection: $selected) {
                ForEach(session.files) { file in
                    FolderViewerPage(file: file, active: selected == file.id, cache: cache, fullScreen: fullScreen, exitFullScreen: { fullScreen = false })
                        .ignoresSafeArea(.container, edges: fullScreen ? .all : [])
                        .tag(file.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
        .ignoresSafeArea(.container, edges: fullScreen ? .all : [])
        .background {
            if fullScreen { Color.black.ignoresSafeArea() }
            else { Color(uiColor: .systemBackground) }
        }
        .statusBarHidden(fullScreen)
        .persistentSystemOverlays(fullScreen ? .hidden : .automatic)
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded {
            fullScreen = false
        }, including: fullScreen && !selectedVideo ? .all : .subviews)
        .onAppear { visible = true; if cache.selectedID == nil { cache.select(selected) }; updateScreenAwake() }
        .onChange(of: selected) { _, id in if cache.selectedID != id { cache.select(id) }; updateScreenAwake() }
        .onReceive(cache.$selectedID.compactMap { $0 }) { id in if selected != id { selected = id } }
        .onChange(of: scenePhase) { _, _ in updateScreenAwake() }
        .onDisappear { visible = false; updateScreenAwake(); if scenePhase == .active { cache.clear() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in cache.trimToSelected() }
        .onReceive(NotificationCenter.default.publisher(for: .fileBeansProtectionChanged)) { _ in close() }
        .overlay(alignment: .topLeading) {
            if !fullScreen, session.files.first(where: { $0.id == selected })?.canPrefetch == true {
                Button {
                    fullScreen = true
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Full Screen")
                .background(.regularMaterial, in: Capsule()).padding()
            }
        }
        .sheet(isPresented: $showingCast) { CastPanel() }
        .overlay(alignment: .bottomTrailing) {
            if !fullScreen, let file = session.files.first(where: { $0.id == selected }), file.castSource != nil {
                Button("Cast", systemImage: "tv") {
                    CastCoordinator.shared.pauseLocalPlayback(content: cache.contents[file.id])
                    CastCoordinator.shared.select(file, in: session.files, content: cache.contents[file.id], viewerID: session.id)
                    showingCast = true
                }
                .labelStyle(.iconOnly).font(.title2).padding()
                .background(.regularMaterial, in: Capsule()).padding()
            }
        }
        .overlay(alignment: .topTrailing) {
            if !fullScreen {
                Button("Done") { close() }
                    .padding().background(.regularMaterial, in: Capsule()).padding()
            }
        }
    }
    private func close() {
        CastCoordinator.shared.viewerDidClose(session.id)
        cache.clear()
        dismiss()
    }
}

/// The presentation owns closure; backgrounding and opening a sheet do not.
private struct FolderViewerPresentation: ViewModifier {
    @Binding var session: FolderViewerSession?
    @State private var presentedID: UUID?

    func body(content: Content) -> some View {
        content.fullScreenCover(item: $session, onDismiss: {
            if let presentedID { CastCoordinator.shared.viewerDidClose(presentedID) }
            presentedID = nil
        }) { session in
            FolderViewer(session: session).onAppear { presentedID = session.id }
        }
    }
}

extension View {
    func folderViewer(session: Binding<FolderViewerSession?>) -> some View {
        modifier(FolderViewerPresentation(session: session))
    }
}

struct FolderViewerPage: View {
    let file: FolderViewerFile
    let active: Bool
    @ObservedObject var cache: FolderViewerCache
    var fullScreen = false
    var exitFullScreen: () -> Void = {}

    var body: some View {
        ZStack {
            if let content = cache.contents[file.id] {
                switch content {
                case .document(let url):
                    if active { FolderDocumentPreview(url: url) } else { ProgressView() }
                case .image(_, let image): FolderImagePreview(image: image, name: file.name)
                case .movie(let movie):
                    if active { MovieView(movie: movie, fullScreen: fullScreen, exitFullScreen: exitFullScreen).id(movie.id) } else { ProgressView() }
                }
            } else if let error = cache.errors[file.id] {
                ContentUnavailableView {
                    Label(file.name, systemImage: "doc")
                } description: { Text(error) } actions: {
                    Button("Retry") { cache.retry(file) }
                }
            } else { ProgressView() }
        }
    }
}

private struct FolderDocumentPreview: UIViewControllerRepresentable {
    let url: URL
    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { url as NSURL }
    }
    func makeCoordinator() -> Coordinator { Coordinator(url: url) }
    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: QLPreviewController, context: Context) {}
}

/// A fitted photo leaves horizontal drags to the folder pager. Only zoomed photos pan.
struct FolderImagePreview: UIViewRepresentable {
    let image: UIImage
    let name: String

    func makeUIView(context: Context) -> FolderImageScrollView {
        let view = FolderImageScrollView()
        view.imageView.image = image
        view.imageView.isAccessibilityElement = true
        view.imageView.accessibilityLabel = name
        view.imageView.accessibilityTraits = .image
        return view
    }
    func updateUIView(_ view: FolderImageScrollView, context: Context) {}
}

final class FolderImageScrollView: UIScrollView, UIScrollViewDelegate {
    let imageView = UIImageView()
    private var layoutSize = CGSize.zero

    init() {
        super.init(frame: .zero)
        delegate = self
        // SwiftUI owns the pager safe area; do not inset its image a second time.
        contentInsetAdjustmentBehavior = .never
        minimumZoomScale = 1
        maximumZoomScale = 5
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        imageView.contentMode = .scaleAspectFit
        addSubview(imageView)
        let tap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom(_:)))
        tap.numberOfTapsRequired = 2
        addGestureRecognizer(tap)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard layoutSize != bounds.size else { return }
        layoutSize = bounds.size
        setZoomScale(minimumZoomScale, animated: false)
        imageView.frame = CGRect(origin: .zero, size: bounds.size)
        contentSize = bounds.size
    }
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === panGestureRecognizer, zoomScale <= minimumZoomScale + 0.01 { return false }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }
    @objc private func toggleZoom(_ gesture: UITapGestureRecognizer) {
        if zoomScale > minimumZoomScale + 0.01 {
            setZoomScale(minimumZoomScale, animated: true)
        } else {
            let point = gesture.location(in: imageView)
            let size = CGSize(width: bounds.width / 2, height: bounds.height / 2)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                            width: size.width, height: size.height), animated: true)
        }
    }
}
