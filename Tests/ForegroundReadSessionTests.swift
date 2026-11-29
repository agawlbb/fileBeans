import XCTest
@testable import myFiles

private actor FakeReadTransport: ReadSessionTransport {
    var requests: [[String: Any]] = []
    private var queued: [URLSessionWebSocketTask.Message] = []
    private var receiver: CheckedContinuation<URLSessionWebSocketTask.Message, Error>?
    var sent: XCTestExpectation
    private var disconnected = false
    init(sent: XCTestExpectation) { self.sent = sent }
    nonisolated func resume() {}
    nonisolated func cancel(with closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        Task { await disconnect() }
    }
    func send(_ message: URLSessionWebSocketTask.Message) async throws {
        let data: Data
        switch message {
        case .data(let value): data = value
        case .string(let value): data = Data(value.utf8)
        @unknown default: throw URLError(.badServerResponse)
        }
        requests.append(try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any]))
        sent.fulfill()
    }
    func receive() async throws -> URLSessionWebSocketTask.Message {
        if disconnected { throw URLError(.networkConnectionLost) }
        if !queued.isEmpty { return queued.removeFirst() }
        return try await withCheckedThrowingContinuation { receiver = $0 }
    }
    func reply(to index: Int, status: Int = 200) throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "id": requests[index]["id"]!, "status": status, "body": ["path": requests[index]["path"]!]
        ])
        let message = URLSessionWebSocketTask.Message.data(data)
        if let receiver { self.receiver = nil; receiver.resume(returning: message) }
        else { queued.append(message) }
    }
    func expectSend(_ expectation: XCTestExpectation) { sent = expectation }
    func disconnect() {
        disconnected = true
        let pending = receiver; receiver = nil
        pending?.resume(throwing: URLError(.networkConnectionLost))
    }
}

final class ForegroundReadSessionTests: XCTestCase {
    private func socket(_ transport: FakeReadTransport) -> ReadSocket {
        ReadSocket(request: URLRequest(url: URL(string: "wss://files.example/companion/v1/fs/session")!),
                   connection: Connection(name: "Test", url: URL(string: "https://files.example/companion")!), transport: transport)
    }
    func testOutOfOrderRepliesRemainMatchedToRequests() async throws {
        let sent = expectation(description: "Two requests"); sent.expectedFulfillmentCount = 2
        let transport = FakeReadTransport(sent: sent); let socket = socket(transport)
        let first = Task { try await socket.read(path: "/first", query: ["path": "/a+b & c"]) }
        let second = Task { try await socket.read(path: "/second", query: [:]) }
        await fulfillment(of: [sent], timeout: 2)
        try await transport.reply(to: 1, status: 403)
        try await transport.reply(to: 0)
        let a = try await first.value; let b = try await second.value
        let firstBody = try XCTUnwrap(JSONSerialization.jsonObject(with: a.0) as? [String: String])
        let secondBody = try XCTUnwrap(JSONSerialization.jsonObject(with: b.0) as? [String: String])
        XCTAssertEqual(firstBody["path"], "/first"); XCTAssertEqual(secondBody["path"], "/second")
        XCTAssertEqual([a.1, b.1].sorted(), [200, 403])
        await socket.close()
    }
    func testCancellationIgnoresLateReplyWithoutClosingSharedSocket() async throws {
        let sent = expectation(description: "Sent")
        let transport = FakeReadTransport(sent: sent); let socket = socket(transport)
        let pending = Task { try await socket.read(path: "/old", query: [:]) }
        await fulfillment(of: [sent], timeout: 2)
        pending.cancel()
        do { _ = try await pending.value; XCTFail("Cancelled request completed") }
        catch { XCTAssertTrue(error is CancellationError) }
        try await transport.reply(to: 0)
        let nextSent = expectation(description: "Next request")
        await transport.expectSend(nextSent)
        let next = Task { try await socket.read(path: "/current", query: [:]) }
        await fulfillment(of: [nextSent], timeout: 2)
        try await transport.reply(to: 1)
        let result = try await next.value
        XCTAssertEqual(result.1, 200)
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: result.0) as? [String: String])
        XCTAssertEqual(body["path"], "/current")
        await socket.close()
    }
    func testDisconnectFailsPendingRequests() async throws {
        let sent = expectation(description: "Sent")
        let transport = FakeReadTransport(sent: sent); let socket = socket(transport)
        let pending = Task { try await socket.read(path: "/folder", query: [:]) }
        await fulfillment(of: [sent], timeout: 2)
        await transport.disconnect()
        do { _ = try await pending.value; XCTFail("Disconnected request completed") }
        catch { XCTAssertEqual((error as? URLError)?.code, .networkConnectionLost) }
        await socket.close()
    }
    func testBrowserRepositoryOptsInWhileProviderRemainsHTTP() throws {
        let connection = Connection(name: "Test", url: URL(string: "https://files.example/companion")!)
        let store = SharedStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let browser = try Repository(connection: connection, store: store, token: "fixture", useForegroundSession: true)
        XCTAssertTrue(browser.client.useForegroundSession)
        XCTAssertTrue(browser.companion?.useForegroundSession == true)
        let provider = try Repository(connection: connection, store: store, token: "fixture", fileProvider: true, useForegroundSession: true)
        XCTAssertFalse(provider.client.useForegroundSession)
        XCTAssertFalse(provider.companion?.useForegroundSession == true)
    }
    func testInactivePoolDoesNotOpenConnection() async throws {
        let pool = ForegroundReadSession()
        let connection = Connection(name: "Test", url: URL(string: "https://files.example/companion")!)
        let client = FilesystemClient(connection: connection, token: "fixture")
        let result = try await pool.data(client.request("resources", query: ["source": "disk", "path": "/"]), connection: connection)
        XCTAssertNil(result)
        client.close()
    }
}
