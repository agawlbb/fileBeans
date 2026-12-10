import XCTest
@testable import myFiles

@MainActor
final class CastCallbackTests: XCTestCase {
    func testSDKOptionalCallbacksAreActuallyExposedToObjectiveC() {
        let coordinator = CastCoordinator.shared
        for name in [
            "sessionManager:didStartSession:",
            "sessionManager:didResumeSession:",
            "sessionManager:didFailToStartSession:withError:",
            "sessionManager:didEndSession:withError:",
            "didInsertDevice:atIndex:",
            "didRemoveDevice:atIndex:",
            "didUpdateDevice:atIndex:",
            "didUpdateDeviceList",
            "didStartDiscoveryForDeviceCategory:"
        ] {
            XCTAssertTrue(coordinator.responds(to: NSSelectorFromString(name)), name)
        }
    }
}
