import XCTest
import GoogleCastDynamic
@testable import myFiles

@MainActor
final class CastStartupTests: XCTestCase {
    func testCreatingCoordinatorDoesNotInitializeCastSDK() {
        XCTAssertFalse(GCKCastContext.isSharedInstanceInitialized())
        _ = CastCoordinator.shared
        XCTAssertFalse(GCKCastContext.isSharedInstanceInitialized(),
                       "The SDK must stay inactive until the user opens casting.")
    }
}
