import XCTest

final class BackgroundAudioAdvancementTests: XCTestCase {
    func testNaturalTrackEndAdvancesTwiceWhileAppIsBackgrounded() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--background-audio-test"]
        app.launch()
        app.buttons["Open Viewer"].tap()
        let probe = app.staticTexts["Background Audio Probe"]
        XCTAssertTrue(probe.waitForExistence(timeout: 15))
        let started = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let status = probe.label
            return self.value("name", in: status) == "first.m4a" &&
                (Double(self.value("rate", in: status) ?? "0") ?? 0) > 0 &&
                (Double(self.value("time", in: status) ?? "0") ?? 0) > 0.3 &&
                (Int(self.value("queued", in: status) ?? "0") ?? 0) >= 2
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [started], timeout: 15), .completed, probe.label)
        // Explicit app activation is reliable even when the simulator ignores Home.
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.activate()
        XCTAssertEqual(settings.state, .runningForeground)
        let backgrounded = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let state = app.state
            return state == .runningBackground || state == .runningBackgroundSuspended
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [backgrounded], timeout: 10), .completed, "Application state: \(app.state.rawValue)")
        Thread.sleep(forTimeInterval: 25)
        let state = app.state
        XCTAssertTrue(state == .runningBackground || state == .runningBackgroundSuspended, "Application state: \(state.rawValue)")
        let foregroundRequested = ProcessInfo.processInfo.systemUptime
        app.activate()
        XCTAssertTrue(probe.waitForExistence(timeout: 10))
        let advanced = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let status = probe.label
            return ["third.m4a", "fourth.m4a"].contains(self.value("name", in: status) ?? "") &&
                (Int(self.value("advances", in: status) ?? "0") ?? 0) >= 2 &&
                (Double(self.value("second", in: status) ?? "0") ?? 0) > 0 &&
                (Double(self.value("second", in: status) ?? "0") ?? 0) < foregroundRequested &&
                (Double(self.value("rate", in: status) ?? "0") ?? 0) > 0 &&
                (Double(self.value("time", in: status) ?? "0") ?? 0) > 0.3
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [advanced], timeout: 5), .completed, probe.label)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Open Viewer"].waitForExistence(timeout: 5))
    }

    private func value(_ key: String, in status: String) -> String? {
        status.split(separator: ";").first { $0.hasPrefix(key + "=") }.map { String($0.dropFirst(key.count + 1)) }
    }
}
