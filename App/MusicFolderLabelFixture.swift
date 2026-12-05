#if DEBUG
import SwiftUI

/// Exercises the real folder collection and asynchronous labels without an account.
struct MusicFolderLabelFixture: View {
    private struct File: Identifiable { let id: String }
    private let files = [File(id: "tagged.mp3"), File(id: "untitled.mp3"), File(id: "notes.txt")]
    private let cache = MediaMetadataCache { source in
        try await Task.sleep(for: .milliseconds(100))
        return MediaMetadata(title: source.name == "tagged.mp3" ? "Fixture Song" : nil, artist: "Fixture Artist")
    }
    @State private var grid = false

    private func source(_ name: String) -> MediaMetadataSource? {
        guard BrowserMedia.isAudio(name: name) else { return nil }
        return MediaMetadataSource(key: ThumbnailKey(connection: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
            provider: "music-label-fixture", source: "disk", file: name, revision: "1"), name: name) {
                throw URLError(.unsupportedURL)
            }
    }

    var body: some View {
        VStack {
            Button(grid ? "List" : "Grid") { grid.toggle() }
            BrowserFileCollection(items: files, grid: grid, header: EmptyView()) { file, large in
                BrowserItemCell(name: file.id, size: nil, folder: false, large: large,
                    selecting: false, selected: false, thumbnail: Image(systemName: "music.note"),
                    musicSource: source(file.id), metadataCache: cache)
                    .accessibilityIdentifier(file.id)
            }
        }
    }
}
#endif
