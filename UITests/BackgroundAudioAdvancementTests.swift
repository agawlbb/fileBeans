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
            self.value("name", in: probe) == "first.m4a" &&
                (Double(self.value("rate", in: probe) ?? "0") ?? 0) > 0 &&
                (Double(self.value("time", in: probe) ?? "0") ?? 0) > 0.3 &&
                (Int(self.value("queued", in: probe) ?? "0") ?? 0) >= 2
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [started], timeout: 15), .completed, probe.label)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 25)
        app.activate()
        XCTAssertTrue(probe.waitForExistence(timeout: 10))
        let advanced = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.value("name", in: probe) == "third.m4a" &&
                (Int(self.value("background", in: probe) ?? "0") ?? 0) >= 2 &&
                (Double(self.value("rate", in: probe) ?? "0") ?? 0) > 0
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [advanced], timeout: 5), .completed, probe.label)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Open Viewer"].waitForExistence(timeout: 5))
    }

    private func value(_ key: String, in probe: XCUIElement) -> String? {
        probe.label.split(separator: ";").first { $0.hasPrefix(key + "=") }.map { String($0.dropFirst(key.count + 1)) }
    }
}
