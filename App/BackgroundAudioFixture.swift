#if DEBUG
import SwiftUI
import AVFoundation
import Combine

struct BackgroundAudioFixture: View {
    @State private var viewer: FolderViewerSession?
    var body: some View {
        Button("Open Viewer") {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [BackgroundFixtureProtocol.self]
            let client = FilesystemClient(connection: Connection(name: "Fixture", url: URL(string: "https://audio-fixture.invalid")!),
                                          token: "synthetic-token", configuration: configuration)
            let files = ["first.m4a", "second.m4a", "third.m4a", "fourth.m4a"].map { name in
                FolderViewerFile(id: name, name: name, media: true, audio: true) {
                    let request = try await client.streamRequest(source: "disk", path: "/" + name)
                    return .movie(Movie(name: name, stream: MediaStream(client: client, request: request, name: name), isAudio: true))
                }
            }
            viewer = FolderViewerSession(files: files, selected: files[0].id)
        }
        .fullScreenCover(item: $viewer) { FolderViewer(session: $0) }
    }
}

private final class BackgroundFixtureProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "audio-fixture.invalid" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do {
            guard let url = Bundle.main.url(forResource: "background-audio", withExtension: "m4a"),
                  let header = request.value(forHTTPHeaderField: "Range") else { throw URLError(.badURL) }
            let data = try Data(contentsOf: url)
            let bounds = header.dropFirst(6).split(separator: "-").compactMap { Int($0) }
            guard bounds.count == 2, bounds[0] >= 0, bounds[0] < data.count else { throw URLError(.badServerResponse) }
            let start = bounds[0], end = min(bounds[1], data.count - 1)
            let response = HTTPURLResponse(url: request.url!, statusCode: 206, httpVersion: "HTTP/1.1", headerFields: [
                "Content-Type": "audio/mp4", "Content-Range": "bytes \(start)-\(end)/\(data.count)"
            ])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data.subdata(in: start..<(end + 1)))
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
}

struct BackgroundAudioProbe: View {
    @State private var status = "loading"
    private let clock = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()
    var body: some View {
        Text(status).font(.caption2).accessibilityIdentifier("Background Audio Probe")
            .allowsHitTesting(false)
            .onReceive(clock) { _ in
                let session = AudioPlaybackSession.shared
                status = "name=\(session.movie?.name ?? "none");rate=\(session.player.rate);time=\(session.player.currentTime().seconds);queued=\(session.player.items().count);advances=\(session.nativeAdvanceCount);entered=\(session.backgroundEnteredUptime ?? 0);backgroundAdvances=\(session.backgroundAdvanceCount);secondBackground=\(session.secondBackgroundAdvanceUptime ?? 0)"
            }
    }
}
#endif
