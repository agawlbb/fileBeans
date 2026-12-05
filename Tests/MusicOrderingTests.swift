import XCTest
@testable import myFiles

final class MusicOrderingTests: XCTestCase {
    private func file(_ name: String, album: String? = nil, disc: Int? = nil, track: Int? = nil,
                      music: Bool = true, folder: Bool = false) -> BrowserSortValue {
        BrowserSortValue(id: name, name: name, folder: folder, size: 10, modified: .distantPast,
                         music: music, musicMetadata: MusicSortMetadata(album: album, disc: disc, track: track))
    }

    func testMajorityExcludesDirectoriesAndRequiresMoreThanHalf() {
        XCTAssertFalse(BrowserOrdering.isMusicFolder([]))
        XCTAssertFalse(BrowserOrdering.isMusicFolder([file("A"), file("notes", music: false)]))
        XCTAssertTrue(BrowserOrdering.isMusicFolder([file("A"), file("B"), file("notes", music: false)]))
        XCTAssertTrue(BrowserOrdering.isMusicFolder([file("A"), file("folder", music: false, folder: true)]))
    }

    func testAlbumDiscAndNumericTrackOrderingWithMissingTags() {
        let values = [file("track10", album: "Alpha", track: 10), file("track2", album: "Alpha", track: 2),
                      file("disc2", album: "Alpha", disc: 2, track: 1), file("missing-track", album: "Alpha"),
                      file("other-album", album: "Beta", track: 1), file("missing-album", track: 1),
                      file("notes", music: false), file("folder", music: false, folder: true)]
        let sorted = values.sorted { BrowserOrdering.precedes($0, $1, order: "music") }
        XCTAssertEqual(sorted.map(\.id), ["folder", "track2", "track10", "missing-track", "disc2", "other-album", "missing-album", "notes"])
    }

    func testOrdinarySortsIgnoreMusicMetadataAndTiesRemainStable() {
        var a = file("a", album: "Z", track: 9)
        var b = file("b", album: "A", track: 1)
        XCTAssertTrue(BrowserOrdering.precedes(a, b, order: "name"))
        a.musicMetadata = b.musicMetadata
        XCTAssertTrue(BrowserOrdering.precedes(a, b, order: "music"))
        b.music = false
        XCTAssertTrue(BrowserOrdering.precedes(a, b, order: "music"))
        let large = BrowserSortValue(id: "large", name: "z", folder: false, size: 20, modified: Date(), music: true)
        XCTAssertTrue(BrowserOrdering.precedes(large, a, order: "size"))
        XCTAssertTrue(BrowserOrdering.precedes(large, a, order: "modified"))
        XCTAssertFalse(BrowserOrdering.precedes(a, large, order: "modifiedAscending"), "Unknown timestamps stay last")
    }

    func testSearchDoesNotChangeAnAlreadyChosenMusicOrder() {
        let values = [file("keep10", album: "A", track: 10), file("keep2", album: "A", track: 2), file("notes", music: false)]
        let order = BrowserOrdering.isMusicFolder(values) ? "music" : "name"
        let result = values.filter { $0.name.contains("keep") }.sorted { BrowserOrdering.precedes($0, $1, order: order) }
        XCTAssertEqual(result.map(\.id), ["keep2", "keep10"])
    }

    func testClassificationUsesMimeTypeAndAudioExtensions() {
        for name in ["song.MP3", "song.aac", "song.m4a", "song.flac", "song.wav", "song.aiff"] {
            XCTAssertTrue(BrowserMedia.isAudio(name: name), name)
        }
        XCTAssertTrue(BrowserMedia.isAudio(name: "no-extension", type: "audio/mp4"))
        XCTAssertTrue(BrowserMedia.isMedia(name: "clip.mp4", type: "application/octet-stream"))
        XCTAssertFalse(BrowserMedia.isAudio(name: "clip.mp4", type: "video/mp4"))
        XCTAssertFalse(BrowserMedia.isMedia(name: "cover.jpg", type: "image/jpeg"))
    }
}
