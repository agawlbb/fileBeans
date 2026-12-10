import XCTest
@testable import myFiles

final class CastConnectionAttemptTests: XCTestCase {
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
