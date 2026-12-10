import AVFoundation
import MediaPlayer
import XCTest
@testable import myFiles

private final class BackgroundAudioProtocol: URLProtocol {
    static var content = Data()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let header = request.value(forHTTPHeaderField: "Range") else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse)); return
        }
        let bounds = header.dropFirst(6).split(separator: "-").compactMap { Int($0) }
        guard bounds.count == 2, bounds[0] < Self.content.count else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse)); return
        }
        let start = bounds[0], end = min(bounds[1], Self.content.count - 1)
        let response = HTTPURLResponse(url: request.url!, statusCode: 206, httpVersion: "HTTP/1.1", headerFields: [
            "Content-Type": "audio/mp4", "Content-Range": "bytes \(start)-\(end)/\(Self.content.count)"
        ])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.content.subdata(in: start..<(end + 1)))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@MainActor
final class BackgroundAudioTests: XCTestCase {
    private func client() throws -> FilesystemClient {
        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "music-metadata", withExtension: "m4a"))
        BackgroundAudioProtocol.content = try Data(contentsOf: fixture)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [BackgroundAudioProtocol.self]
        return FilesystemClient(connection: Connection(name: "Audio Fixture", url: URL(string: "https://files.example")!),
                                token: "synthetic-token", configuration: configuration)
    }

    private func movie(_ name: String, client: FilesystemClient, session: AudioPlaybackSession) throws -> Movie {
        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "playback-probe", withExtension: "mp4"))
        let stream = MediaStream(client: client, request: try client.request("content"), name: name)
        return Movie(name: name, stream: stream, player: AVPlayer(playerItem: AVPlayerItem(url: fixture)),
                     isAudio: true, audioSession: session)
    }

    private func waitUntil(file: StaticString = #filePath, line: UInt = #line, _ condition: () -> Bool) async throws {
        for _ in 0..<1000 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Audio state did not settle", file: file, line: line)
        throw URLError(.timedOut)
    }

    func testBackgroundCapabilityMetadataAndRemoteControlActions() async throws {
        XCTAssertTrue((Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String])?.contains("audio") == true)
        let client = try client(); defer { client.close() }
        let session = AudioPlaybackSession(usesSystemAudio: false)
        let movie = try movie("song.m4a", client: client, session: session)
        defer { movie.stop() }
        try await movie.playIfNeeded()
        XCTAssertEqual(movie.player.audiovisualBackgroundPlaybackPolicy, .continuesIfPossible)
        try await waitUntil { movie.player.currentItem?.status == .readyToPlay && session.nowPlaying[MPMediaItemPropertyTitle] as? String == "Fixture Song" }
        XCTAssertEqual(session.nowPlaying[MPMediaItemPropertyArtist] as? String, "Fixture Artist")
        XCTAssertEqual(session.nowPlaying[MPMediaItemPropertyAlbumTitle] as? String, "Fixture Album")
        XCTAssertNotNil(session.nowPlaying[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork)
        session.play()
        XCTAssertGreaterThan(movie.player.rate, 0)
        session.pause()
        XCTAssertEqual(movie.player.rate, 0)
        XCTAssertEqual(session.nowPlaying[MPNowPlayingInfoPropertyPlaybackRate] as? Float, 0)
        session.seek(to: 2)
        try await waitUntil { abs(movie.player.currentTime().seconds - 2) < 0.2 }
        XCTAssertFalse(session.next())
        movie.stop()
        XCTAssertNil(session.movie)
        XCTAssertTrue(session.nowPlaying.isEmpty)
    }

    func testCancelledPreparationDoesNotActivateAudioOrStartMetadataReads() async throws {
        let client = try client(); defer { client.close() }
        let session = AudioPlaybackSession(usesSystemAudio: false)
        let movie = try movie("song.m4a", client: client, session: session)
        defer { movie.stop() }
        let task = Task { @MainActor in try await movie.playIfNeeded() }
        task.cancel()
        do { try await task.value; XCTFail("Cancelled playback must not prepare an item") } catch {}
        XCTAssertNil(session.movie)
        XCTAssertTrue(session.nowPlaying.isEmpty)
        XCTAssertEqual(movie.stream.loadingRequestCount, 0)
    }

    func testInterruptionAndHeadphoneRemovalHonorManualPause() async throws {
        let client = try client(); defer { client.close() }
        let session = AudioPlaybackSession(usesSystemAudio: false)
        let movie = try movie("song.m4a", client: client, session: session)
        defer { movie.stop() }
        try session.begin(movie)
        try await waitUntil { movie.player.currentItem?.status == .readyToPlay }
        session.play()
        func interruption(_ type: AVAudioSession.InterruptionType) {
            NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: [
                AVAudioSessionInterruptionTypeKey: NSNumber(value: type.rawValue),
                AVAudioSessionInterruptionOptionKey: NSNumber(value: AVAudioSession.InterruptionOptions.shouldResume.rawValue)
            ])
        }
        interruption(.began)
        XCTAssertEqual(movie.player.rate, 0)
        interruption(.ended)
        XCTAssertGreaterThan(movie.player.rate, 0)
        interruption(.began)
        session.pause()
        interruption(.ended)
        XCTAssertEqual(movie.player.rate, 0, "A manual pause must suppress interruption auto-resume")
        session.play()
        NotificationCenter.default.post(name: AVAudioSession.routeChangeNotification, object: nil, userInfo: [
            AVAudioSessionRouteChangeReasonKey: NSNumber(value: AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue)
        ])
        XCTAssertEqual(movie.player.rate, 0, "Disconnecting headphones must pause instead of switching to the speaker")
    }

    func testOpeningCastingPausesAudioAndPreventsInterruptionResume() async throws {
        let client = try client(); defer { client.close() }
        let session = AudioPlaybackSession(usesSystemAudio: false)
        let movie = try movie("song.m4a", client: client, session: session)
        defer { movie.stop() }
        try session.begin(movie)
        try await waitUntil { movie.player.currentItem?.status == .readyToPlay }
        session.play()
        XCTAssertGreaterThan(movie.player.rate, 0)
        let item = movie.player.currentItem
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: [
            AVAudioSessionInterruptionTypeKey: NSNumber(value: AVAudioSession.InterruptionType.began.rawValue)
        ])
        CastCoordinator().pauseLocalPlayback(content: .movie(movie))
        NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: nil, userInfo: [
            AVAudioSessionInterruptionTypeKey: NSNumber(value: AVAudioSession.InterruptionType.ended.rawValue),
            AVAudioSessionInterruptionOptionKey: NSNumber(value: AVAudioSession.InterruptionOptions.shouldResume.rawValue)
        ])
        XCTAssertEqual(movie.player.rate, 0)
        XCTAssertEqual(session.nowPlaying[MPNowPlayingInfoPropertyPlaybackRate] as? Float, 0)
        XCTAssertTrue(movie.player.currentItem === item)
    }

    func testNativeQueueRetainsLookaheadAndRejectsDuplicateCompletions() async throws {
        let client = try client(); defer { client.close() }
        let session = AudioPlaybackSession(usesSystemAudio: false)
        let first = try movie("first.m4a", client: client, session: session)
        let second = try movie("second.m4a", client: client, session: session)
        let last = try movie("last.m4a", client: client, session: session)
        let files = [FolderViewerFile(id: "first", name: first.name) { .movie(first) },
                     FolderViewerFile(id: "notes", name: "notes.txt") { throw URLError(.fileDoesNotExist) },
                     FolderViewerFile(id: "second", name: second.name) { .movie(second) },
                     FolderViewerFile(id: "last", name: last.name) { .movie(last) }]
        let cache = FolderViewerCache(files: files)
        defer { cache.clear() }
        cache.select("first")
        try await waitUntil { session.movie === first && first.player.currentItem?.status == .readyToPlay && session.player.items().count == 2 }
        cache.trimToSelected()
        XCTAssertEqual(session.player.items().count, 2, "A memory trim must preserve the queued resource-loader owner")
        let item = try XCTUnwrap(first.player.currentItem)
        session.player.advanceToNextItem()
        try await waitUntil { cache.selectedID == "second" && session.movie === second && second.player.currentItem?.status == .readyToPlay }
        XCTAssertNil(first.player.currentItem)
        NotificationCenter.default.post(name: .AVPlayerItemDidPlayToEndTime, object: item)
        XCTAssertEqual(cache.selectedID, "second")
        try await waitUntil { session.player.items().count == 2 }
        XCTAssertTrue(session.next(), "The remote Next command must use the same music queue")
        try await waitUntil { cache.selectedID == "last" && session.movie === last && last.player.currentItem?.status == .readyToPlay }
        NotificationCenter.default.post(name: .AVPlayerItemDidPlayToEndTime, object: try XCTUnwrap(last.player.currentItem))
        XCTAssertEqual(cache.selectedID, "last")
        XCTAssertFalse(session.next(), "The final song must stop without wrapping")
    }

    func testNaturalCompletionKeepsTheSameNativePlayerAcrossSongs() async throws {
        let client = try client(); defer { client.close() }
        let session = AudioPlaybackSession(usesSystemAudio: false)
        let first = try movie("first.m4a", client: client, session: session)
        let second = try movie("second.m4a", client: client, session: session)
        let cache = FolderViewerCache(files: [FolderViewerFile(id: "first", name: first.name) { .movie(first) },
                                             FolderViewerFile(id: "second", name: second.name) { .movie(second) }])
        defer { cache.clear() }
        cache.select("first")
        try await waitUntil { session.movie === first && session.player.items().count == 2 && first.player.currentItem?.status == .readyToPlay }
        let nativePlayer = first.player
        session.pause()
        let duration = try XCTUnwrap(first.player.currentItem).duration.seconds
        let sought = await session.player.seek(to: CMTime(seconds: duration - 0.4, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        XCTAssertTrue(sought)
        try await waitUntil { abs(session.player.currentTime().seconds - (duration - 0.4)) < 0.2 }
        session.play()
        // The media engine must reach the end naturally; no synthetic end notification.
        try await waitUntil { cache.selectedID == "second" && session.movie === second && session.player.currentTime().seconds > 0.1 }
        XCTAssertTrue(second.player === nativePlayer)
        XCTAssertEqual(session.nativeAdvanceCount, 1, "Natural completion must use the native queue handoff")
        XCTAssertGreaterThan(session.player.rate, 0)
        XCTAssertEqual(session.player.items().count, 1)
        session.pause()
        let lastDuration = try XCTUnwrap(second.player.currentItem).duration.seconds
        let lastSought = await session.player.seek(to: CMTime(seconds: lastDuration - 0.4, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        XCTAssertTrue(lastSought)
        try await waitUntil { abs(session.player.currentTime().seconds - (lastDuration - 0.4)) < 0.2 }
        session.play()
        try await waitUntil { session.player.rate == 0 && session.player.currentTime().seconds >= lastDuration - 0.1 }
        XCTAssertEqual(cache.selectedID, "second")
        XCTAssertTrue(session.player.currentItem === second.preparedAudioItem, "The final item remains available for replay")
    }

    func testProtectionChangeStopsAudioAndClearsNowPlayingWithoutAView() async throws {
        let client = try client(); defer { client.close() }
        let session = AudioPlaybackSession(usesSystemAudio: false)
        let movie = try movie("song.m4a", client: client, session: session)
        let cache = FolderViewerCache(files: [FolderViewerFile(id: "song", name: movie.name) { .movie(movie) }])
        defer { cache.clear() }
        cache.select("song")
        try await waitUntil { session.movie === movie }
        NotificationCenter.default.post(name: .fileBeansProtectionChanged, object: nil)
        XCTAssertNil(cache.selectedID)
        XCTAssertTrue(cache.contents.isEmpty)
        XCTAssertNil(movie.player.currentItem)
        XCTAssertNil(session.movie)
        XCTAssertTrue(session.nowPlaying.isEmpty)
    }
}
