import XCTest
@testable import myFiles

final class CastDiscoveryLogTests: XCTestCase {
    func testIdleAndStoppedCaptureIgnoreEvents() {
        let log = CastDiscoveryLogBuffer()
        log.append("before")
        XCTAssertEqual(log.report(), "")
        log.begin(reset: true); log.append("active")
        log.end(); log.append("background")
        XCTAssertEqual(log.report(), "active")
        log.begin(reset: false); log.append("resumed")
        XCTAssertEqual(log.report(), "active\nresumed")
        log.end(clear: true)
        XCTAssertEqual(log.report(), "")
    }
    func testCapacityAndEntrySizeStayBounded() {
        let log = CastDiscoveryLogBuffer(); log.begin(reset: true)
        for index in 0..<1000 { log.append("\(index):" + String(repeating: "x", count: 5000)) }
        let entries = log.report().split(separator: "\n")
        XCTAssertEqual(entries.count, CastDiscoveryLogBuffer.lineLimit)
        XCTAssertTrue(entries.allSatisfy { $0.count <= CastDiscoveryLogBuffer.characterLimit })
        XCTAssertTrue(entries.last?.hasPrefix("999:") == true)
        log.begin(reset: true)
        XCTAssertEqual(log.report(), "")
    }
    func testURLsCredentialsAndAddressesAreRedacted() {
        let log = CastDiscoveryLogBuffer(); log.begin(reset: true)
        log.append("connect https://server/cast/media/private/token Bearer secret 192.168.1.8 fe80::1234%en0 2001:db8::1 error=-65570")
        let report = log.report()
        for secret in ["https://server", "private", "token", "secret", "192.168.1.8", "fe80::1234", "2001:db8::1", "%en0"] {
            XCTAssertFalse(report.contains(secret))
        }
        XCTAssertTrue(report.contains("error=-65570"))
    }
    func testConnectionFailureRetainsUnderlyingCodesAndRedactsDescriptions() {
        let underlying = NSError(domain: "socket", code: -65570,
            userInfo: [NSLocalizedDescriptionKey: "https://private/token Bearer secret 192.168.1.8"])
        let error = NSError(domain: "CastSDK", code: 103,
            userInfo: [NSLocalizedDescriptionKey: "Application unavailable", NSUnderlyingErrorKey: underlying])
        let failure = CastConnectionFailure(error, stage: "SDK start failed")
        XCTAssertEqual(failure.code, 103)
        XCTAssertTrue(failure.message.contains("103"))
        XCTAssertTrue(failure.report.contains("CastSDK"))
        XCTAssertTrue(failure.report.contains("Application unavailable"))
        XCTAssertTrue(failure.report.contains("-65570"))
        for secret in ["https://private", "token", "secret", "192.168.1.8"] {
            XCTAssertFalse(failure.report.contains(secret))
        }
    }
    func testFailedOrSupersededAttemptCannotOwnAnOldTimeout() {
        var attempt = CastConnectionAttempt()
        let first = attempt.begin()
        XCTAssertTrue(attempt.isCurrent(first))
        attempt.finish()
        XCTAssertFalse(attempt.isCurrent(first))
        let retry = attempt.begin()
        XCTAssertFalse(attempt.isCurrent(first))
        XCTAssertTrue(attempt.isCurrent(retry))
    }

    func testFinishingConnectionCancelsOnlyItsOwnedDeadline() {
        var attempt = CastConnectionAttempt()
        _ = attempt.begin()
        let connection = Task<Void, Never> { try? await Task.sleep(for: .seconds(60)) }
        let media = Task<Void, Never> { try? await Task.sleep(for: .seconds(60)) }
        defer { connection.cancel(); media.cancel() }
        attempt.deadline = connection
        attempt.finish()
        XCTAssertTrue(connection.isCancelled)
        XCTAssertFalse(media.isCancelled)
        XCTAssertNil(attempt.deadline)
    }

}
