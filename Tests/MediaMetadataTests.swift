import AVFoundation
import UIKit
import XCTest
@testable import myFiles

private final class MetadataRangeProtocol: URLProtocol {
    static var content = Data()
    static var mimeType = "audio/mpeg"
    static var requests: [URLRequest] = []
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.requests.append(request)
        guard let range = request.value(forHTTPHeaderField: "Range"), range.hasPrefix("bytes=") else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse)); return
        }
        let numbers = range.dropFirst(6).split(separator: "-").compactMap { Int($0) }
        guard numbers.count == 2, numbers[0] < Self.content.count else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse)); return
        }
        let start = numbers[0], end = min(numbers[1], Self.content.count - 1)
        let response = HTTPURLResponse(url: request.url!, statusCode: 206, httpVersion: "HTTP/1.1", headerFields: [
            "Content-Type": Self.mimeType, "Content-Range": "bytes \(start)-\(end)/\(Self.content.count)"
        ])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.content.subdata(in: start..<(end + 1)))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@MainActor
final class MediaMetadataTests: XCTestCase {
    private func source(_ revision: String = "1", file: String = "song") -> MediaMetadataSource {
        MediaMetadataSource(key: ThumbnailKey(connection: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            provider: "fixture", source: "disk", file: file, revision: revision), name: "song.mp3") {
                throw URLError(.unsupportedURL)
            }
    }

    func testID3TextAndITunesBinaryTrackAndDiscNumbers() {
        XCTAssertEqual(MediaMetadataLoader.number(text: " 3 / 12 "), 3)
        XCTAssertEqual(MediaMetadataLoader.number(text: nil, number: 10), 10)
        XCTAssertEqual(MediaMetadataLoader.number(text: nil, data: Data([0, 0, 1, 2, 1, 44, 0, 0])), 258)
        XCTAssertEqual(MediaMetadataLoader.number(text: nil, data: Data([0, 0, 0, 2, 0, 3])), 2)
        XCTAssertNil(MediaMetadataLoader.number(text: "0/12"))
        XCTAssertNil(MediaMetadataLoader.number(text: "invalid", data: Data([0])))
        XCTAssertNil(MediaMetadataLoader.number(text: "-2"))
        XCTAssertNil(MediaMetadataLoader.text(" \n "))
    }

    func testAudioAndVideoReadTagsAndArtworkThroughAuthenticatedRanges() async throws {
        for ext in ["mp3", "m4a", "mp4"] {
            let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "music-metadata", withExtension: ext))
            MetadataRangeProtocol.content = try Data(contentsOf: url)
            MetadataRangeProtocol.mimeType = ext == "mp3" ? "audio/mpeg" : ext == "m4a" ? "audio/mp4" : "video/mp4"
            MetadataRangeProtocol.requests = []
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [MetadataRangeProtocol.self]
            let client = FilesystemClient(connection: Connection(name: "Fixture", url: URL(string: "https://files.example")!),
                                          token: "fixture-token", configuration: configuration)
            let request = try client.request("content", query: ["source": "disk", "path": "/song." + ext])
            let stream = MediaStream(client: client, request: request, name: "song." + ext,
                                     cacheLimit: 2 * 1024 * 1024, readBudget: 16 * 1024 * 1024)
            defer { stream.clearCache(); client.close() }
            let result = try await MediaMetadataLoader.load(stream: stream)
            XCTAssertEqual(result.title, "Fixture Song", ext)
            XCTAssertEqual(result.artist, "Fixture Artist", ext)
            XCTAssertEqual(result.album, "Fixture Album", ext)
            XCTAssertEqual(result.track, 2, ext)
            XCTAssertEqual(result.disc, 1, ext)
            XCTAssertNotNil(result.artwork, ext)
            XCTAssertNotNil(result.thumbnail, ext)
            XCTAssertFalse(MetadataRangeProtocol.requests.isEmpty)
            XCTAssertTrue(MetadataRangeProtocol.requests.allSatisfy {
                $0.value(forHTTPHeaderField: "Range") != nil && $0.value(forHTTPHeaderField: "Authorization") == "Bearer fixture-token"
            })
        }
    }

    func testMalformedArtworkAndImageDownsampling() async throws {
        let invalid = MediaMetadataLoader.decodeArtwork(Data("not an image".utf8))
        XCTAssertNil(invalid.0); XCTAssertNil(invalid.1)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let png = UIGraphicsImageRenderer(size: CGSize(width: 2400, height: 1200), format: format).pngData { context in
            UIColor.blue.setFill(); context.fill(CGRect(x: 0, y: 0, width: 2400, height: 1200))
        }
        let images = MediaMetadataLoader.decodeArtwork(png)
        let artwork = try XCTUnwrap(images.0?.cgImage), thumbnail = try XCTUnwrap(images.1?.cgImage)
        XCTAssertEqual(artwork.width, 2048); XCTAssertEqual(thumbnail.width, 360)
        XCTAssertEqual(artwork.width, artwork.height * 2)
    }

    func testCacheSharesLoadsAndSeparatesRevisions() async throws {
        var loads = 0
        let cache = MediaMetadataCache { _ in
            loads += 1
            try await Task.sleep(for: .milliseconds(20))
            return MediaMetadata(title: "Song", album: "Album", track: 2)
        }
        let source = source()
        async let first = cache.metadata(for: source)
        async let second = cache.metadata(for: source)
        let (a, b) = try await (first, second)
        XCTAssertEqual(a.title, b.title); XCTAssertEqual(loads, 1)
        _ = try await cache.metadata(for: source)
        XCTAssertEqual(loads, 1)
        _ = try await cache.metadata(for: self.source("2"))
        XCTAssertEqual(loads, 2)
        XCTAssertEqual(cache.sortMetadata(source.key)?.track, 2)
        cache.clear()
        XCTAssertNil(cache.cached(source.key)); XCTAssertNil(cache.sortMetadata(source.key))
    }

    func testTwoProbeLimitAndTransientFailureRetry() async throws {
        var active = 0, peak = 0
        let cache = MediaMetadataCache { _ in
            active += 1; peak = max(peak, active)
            defer { active -= 1 }
            try await Task.sleep(for: .milliseconds(20))
            return MediaMetadata()
        }
        let tasks = (0..<6).map { index in
            Task { try await cache.metadata(for: source(file: String(index))) }
        }
        for task in tasks { _ = try await task.value }
        XCTAssertEqual(peak, 2)
        var attempts = 0
        let retry = MediaMetadataCache { _ in
            attempts += 1
            if attempts == 1 { throw URLError(.notConnectedToInternet) }
            return MediaMetadata(title: "Recovered")
        }
        do { _ = try await retry.metadata(for: source()); XCTFail("Expected offline failure") } catch {}
        let recovered = try await retry.metadata(for: source())
        XCTAssertEqual(recovered.title, "Recovered"); XCTAssertEqual(attempts, 2)
    }

    func testCancellingOneConsumerPreservesTheOtherAndLockClearsTags() async throws {
        var loads = 0
        let cache = MediaMetadataCache { _ in
            loads += 1
            try await Task.sleep(for: .milliseconds(80))
            return MediaMetadata(title: "Protected song", album: "Protected album")
        }
        let source = source()
        let first = Task { try await cache.metadata(for: source) }
        let second = Task { try await cache.metadata(for: source) }
        try await Task.sleep(for: .milliseconds(20))
        first.cancel()
        let result = try await second.value
        do { _ = try await first.value; XCTFail("Cancelled consumer must not receive metadata") } catch {}
        XCTAssertEqual(loads, 1); XCTAssertEqual(result.title, "Protected song")
        NotificationCenter.default.post(name: .fileBeansProtectionChanged, object: nil)
        XCTAssertNil(cache.cached(source.key)); XCTAssertNil(cache.sortMetadata(source.key))
    }

    func testLockDiscardsLateMetadataFromACancelledProbe() async throws {
        var continuation: CheckedContinuation<MediaMetadata, Never>?
        let cache = MediaMetadataCache { _ in await withCheckedContinuation { continuation = $0 } }
        let source = source()
        let task = Task { try await cache.metadata(for: source) }
        for _ in 0..<100 where continuation == nil { try await Task.sleep(for: .milliseconds(10)) }
        let ready = try XCTUnwrap(continuation)
        cache.clear()
        ready.resume(returning: MediaMetadata(title: "Secret"))
        do { _ = try await task.value; XCTFail("Cleared probe must be cancelled") } catch {}
        XCTAssertNil(cache.cached(source.key)); XCTAssertNil(cache.sortMetadata(source.key))
    }

    func testMemoryWarningPreservesSortingTagsWhileReleasingArtworkCache() async throws {
        let cache = MediaMetadataCache { _ in MediaMetadata(title: "Song", artist: "Artist", album: "Album", track: 2) }
        let source = source()
        _ = try await cache.metadata(for: source)
        NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        XCTAssertNil(cache.cached(source.key))
        XCTAssertEqual(cache.sortMetadata(source.key)?.album, "Album")
        XCTAssertEqual(cache.sortMetadata(source.key)?.track, 2)
        XCTAssertEqual(cache.cachedTags(source.key)?.title, "Song")
        XCTAssertEqual(cache.cachedTags(source.key)?.artist, "Artist")
    }
}
