import XCTest
@testable import myFiles

private final class RouteRecoveryProtocol: URLProtocol {
    private static let lock = NSLock()
    private static var calls = 0
    private static var handler: ((URLRequest, Int) throws -> Int)?
    static var count: Int { lock.withLock { calls } }
    static func configure(_ value: ((URLRequest, Int) throws -> Int)?) {
        lock.withLock { calls = 0; handler = value }
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (handler, count) = Self.lock.withLock {
            Self.calls += 1
            return (Self.handler, Self.calls)
        }
        do {
            let code = try handler!(request, count)
            let response = HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: "HTTP/1.1", headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data("{}".utf8))
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() {}
}

final class ServerRouteTests: XCTestCase {
    private func recoverySession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RouteRecoveryProtocol.self]
        return URLSession(configuration: configuration)
    }
    private var recoveryConnection: Connection {
        Connection(name: "Test", url: URL(string: "https://files.example/companion")!)
    }
    override func tearDown() { RouteRecoveryProtocol.configure(nil) }

    func testPublicDNSFailureRecoversOnceWithSameAuthenticatedRead() async throws {
        let requestURL = URL(string: "https://files.example/companion/v1/fs/resources?source=VPS&path=%2Fa%2Bb")!
        var request = URLRequest(url: requestURL)
        request.setValue("Bearer fixture", forHTTPHeaderField: "Authorization")
        RouteRecoveryProtocol.configure { value, count in
            XCTAssertEqual(value.url, requestURL)
            XCTAssertEqual(value.value(forHTTPHeaderField: "Authorization"), "Bearer fixture")
            if count == 1 { throw URLError(.cannotFindHost) }
            return 200
        }
        let session = recoverySession(); defer { session.invalidateAndCancel() }
        let (_, response) = try await ServerRoute(monitorNetwork: false).data(request, connection: recoveryConnection, session: session)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertEqual(RouteRecoveryProtocol.count, 2)
    }
    func testRepeatedDNSFailureStopsAfterOneRetry() async throws {
        RouteRecoveryProtocol.configure { _, _ in throw URLError(.dnsLookupFailed) }
        let session = recoverySession(); defer { session.invalidateAndCancel() }
        do {
            _ = try await ServerRoute(monitorNetwork: false).data(URLRequest(url: recoveryConnection.url), connection: recoveryConnection, session: session)
            XCTFail("Expected DNS failure")
        } catch { XCTAssertEqual((error as? URLError)?.code, .dnsLookupFailed) }
        XCTAssertEqual(RouteRecoveryProtocol.count, 2)
    }
    func testFailedMutationIsNeverReplayed() async throws {
        RouteRecoveryProtocol.configure { _, _ in throw URLError(.networkConnectionLost) }
        let session = recoverySession(); defer { session.invalidateAndCancel() }
        var request = URLRequest(url: recoveryConnection.url); request.httpMethod = "POST"
        do {
            _ = try await ServerRoute(monitorNetwork: false).data(request, connection: recoveryConnection, session: session)
            XCTFail("Expected failed mutation")
        } catch { XCTAssertEqual((error as? URLError)?.code, .networkConnectionLost) }
        XCTAssertEqual(RouteRecoveryProtocol.count, 1)
    }
    func testCertificateFailureIsNotRetried() async throws {
        RouteRecoveryProtocol.configure { _, _ in throw URLError(.serverCertificateUntrusted) }
        let session = recoverySession(); defer { session.invalidateAndCancel() }
        do {
            _ = try await ServerRoute(monitorNetwork: false).data(URLRequest(url: recoveryConnection.url), connection: recoveryConnection, session: session)
            XCTFail("Expected certificate failure")
        } catch { XCTAssertEqual((error as? URLError)?.code, .serverCertificateUntrusted) }
        XCTAssertEqual(RouteRecoveryProtocol.count, 1)
    }
    func testHTTPAuthenticationFailureDoesNotTriggerTransportRetry() async throws {
        RouteRecoveryProtocol.configure { _, _ in 401 }
        let session = recoverySession(); defer { session.invalidateAndCancel() }
        let (_, response) = try await ServerRoute(monitorNetwork: false).data(URLRequest(url: recoveryConnection.url), connection: recoveryConnection, session: session)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 401)
        XCTAssertEqual(RouteRecoveryProtocol.count, 1)
    }
    func testCancellationDuringRecoveryDoesNotSendAgain() async throws {
        let started = expectation(description: "Initial DNS failure")
        RouteRecoveryProtocol.configure { _, _ in started.fulfill(); throw URLError(.cannotFindHost) }
        let session = recoverySession(); defer { session.invalidateAndCancel() }
        let connection = recoveryConnection
        let task = Task {
            try await ServerRoute(monitorNetwork: false).data(URLRequest(url: connection.url), connection: connection, session: session)
        }
        await fulfillment(of: [started], timeout: 2)
        task.cancel()
        do { _ = try await task.value; XCTFail("Cancelled request completed") }
        catch { XCTAssertTrue(error is CancellationError || (error as? URLError)?.code == .cancelled) }
        XCTAssertEqual(RouteRecoveryProtocol.count, 1)
    }

    func testLegacyConnectionDecodesWithoutLocalPairing() throws {
        let value = try JSONDecoder().decode(Connection.self, from: Data(#"{"id":"00000000-0000-0000-0000-000000000001","name":"Files","url":"https://files.example.com/companion"}"#.utf8))
        XCTAssertNil(value.localURL)
        XCTAssertNil(value.localFingerprint)
        XCTAssertNil(value.serverID)
    }
    func testRoutingPreservesCredentialsBodyAndEscapedQuery() throws {
        var request = URLRequest(url: URL(string: "https://files.example.com/companion/v1/jobs?path=a%2Bb%26c")!)
        request.httpMethod = "POST"
        request.httpBody = Data("body".utf8)
        request.setValue("Bearer fixture", forHTTPHeaderField: "Authorization")
        request.setValue("same-submission-key", forHTTPHeaderField: "Idempotency-Key")
        let routed = try ServerRoute.rebased(request, from: URL(string: "https://files.example.com/companion/")!, to: URL(string: "https://192.168.12.246:8095")!)
        XCTAssertEqual(routed.url?.absoluteString, "https://192.168.12.246:8095/v1/jobs?path=a%2Bb%26c")
        XCTAssertEqual(routed.httpBody, request.httpBody)
        XCTAssertEqual(routed.httpMethod, "POST")
        XCTAssertEqual(routed.value(forHTTPHeaderField: "Authorization"), "Bearer fixture")
        XCTAssertEqual(routed.value(forHTTPHeaderField: "Idempotency-Key"), "same-submission-key")
    }
    func testCannotRouteUnrelatedOriginOrPrefix() throws {
        let base = URL(string: "https://files.example.com/companion")!
        let local = URL(string: "https://192.168.12.246:8095")!
        for value in ["https://other.example.com/companion/v1/jobs", "https://files.example.com/companion-other/v1/jobs", "http://files.example.com/companion/v1/jobs"] {
            XCTAssertThrowsError(try ServerRoute.rebased(URLRequest(url: URL(string: value)!), from: base, to: local))
        }
    }
    func testUnpairedConnectionDoesNotProbeLocalNetwork() async throws {
        let connection = Connection(name: "Files", url: URL(string: "https://files.example.com")!)
        let request = URLRequest(url: connection.url.appendingPathComponent("v1/capabilities"))
        let routed = try await ServerRoute.shared.prepare(request, connection: connection)
        XCTAssertEqual(routed.url, request.url)
    }
}
