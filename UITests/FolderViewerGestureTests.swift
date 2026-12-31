import XCTest

final class FolderViewerGestureTests: XCTestCase {
    func testVideoFullScreenHasOneControlAndKeepsDecoding() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--folder-viewer-gesture-test", "--folder-viewer-video-test"]
        app.launch()
        app.buttons["Open Viewer"].tap()
        let probe = app.staticTexts["Playback Probe"]
        XCTAssertTrue(probe.waitForExistence(timeout: 15))
        let started = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.playbackValue("frames", probe: probe).flatMap(Int.init).map { $0 >= 3 } == true
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [started], timeout: 15), .completed)
        let item = playbackValue("item", probe: probe)
        for _ in 0..<3 {
            let fullScreenControls = app.buttons.matching(NSPredicate(format:
                "label CONTAINS[c] 'full screen' OR label CONTAINS[c] 'fullscreen'"))
            XCTAssertEqual(fullScreenControls.count, 1, "Video must expose only the viewer's full-screen control")
            let before = Int(playbackValue("frames", probe: probe) ?? "0") ?? 0
            app.buttons["Full Screen"].tap()
            let moving = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                self.playbackValue("attached", probe: probe) == "true" &&
                self.playbackValue("item", probe: probe) == item &&
                (Int(self.playbackValue("frames", probe: probe) ?? "0") ?? 0) >= before + 3 &&
                !app.buttons["Done"].exists
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [moving], timeout: 10), .completed,
                           "Full screen must keep the same item attached and decoding: \(probe.label)")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
            XCTAssertFalse(app.buttons["Full Screen"].exists, "First surface tap must stay fullscreen")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5)).tap()
            XCTAssertTrue(app.buttons["Full Screen"].waitForExistence(timeout: 5))
            XCTAssertEqual(playbackValue("item", probe: probe), item)
            XCTAssertEqual(playbackValue("attached", probe: probe), "true")
        }
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Open Viewer"].waitForExistence(timeout: 5))
    }

    func testVideoControlsHideWhilePlayingAndCanBeDismissedWhilePaused() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--folder-viewer-gesture-test", "--folder-viewer-video-test"]
        app.launch()
        app.buttons["Open Viewer"].tap()
        let pause = app.buttons["Pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 15))
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            !app.buttons["Pause"].exists
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 6), .completed)
        let surface = app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
        surface.tap()
        XCTAssertTrue(pause.waitForExistence(timeout: 2))
        pause.tap()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 2))
        surface.tap()
        XCTAssertFalse(app.buttons["Play"].exists)
        surface.tap()
        XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 2))
        let probe = app.staticTexts["Playback Probe"]
        let paused = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.playbackValue("rate", probe: probe).flatMap(Float.init) == 0
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [paused], timeout: 2), .completed)
    }

    func testCastButtonIsHiddenInFullscreenForEveryMediaType() {
        for arguments in [[], ["--folder-viewer-video-test"], ["--folder-viewer-audio-test"]] {
            let app = XCUIApplication()
            app.launchArguments = ["--folder-viewer-gesture-test", "--folder-viewer-cast-test"] + arguments
            app.launch()
            app.buttons["Open Viewer"].tap()
            XCTAssertTrue(app.buttons["Cast"].waitForExistence(timeout: 15))
            if arguments.contains("--folder-viewer-video-test") {
                XCTAssertTrue(app.staticTexts["Playback Probe"].waitForExistence(timeout: 15))
            }
            app.buttons["Full Screen"].tap()
            XCTAssertFalse(app.buttons["Cast"].exists)
            let surface = app.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
            surface.tap()
            if arguments.contains("--folder-viewer-video-test") {
                XCTAssertFalse(app.buttons["Full Screen"].exists)
                XCTAssertFalse(app.buttons["Cast"].exists)
                surface.tap()
            }
            XCTAssertTrue(app.buttons["Cast"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    func testLaunchURIOnlyOpensApp() throws {
        if #available(iOS 26.0, *) {
            let app = XCUIApplication()
            app.terminate()
            app.open(URL(string: "filebeans://")!)
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
            XCTAssertFalse(app.navigationBars["Casting"].exists)
            XCTAssertFalse(app.buttons["Stop Casting"].exists)
        } else {
            throw XCTSkip("URL launching through XCUIApplication requires the current simulator.")
        }
    }

    func testCastPickerOpensFromVideoAndCanReopen() {
        assertCastPicker(arguments: ["--folder-viewer-video-test"])
    }

    func testCastPickerOpensFromMusicAndCanReopen() {
        assertCastPicker(arguments: ["--folder-viewer-audio-test"])
    }

    func testCastPickerOpensFromPhotoAndCanReopen() {
        assertCastPicker(arguments: [])
    }

    private func assertCastPicker(arguments: [String], file: StaticString = #filePath, line: UInt = #line) {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--folder-viewer-gesture-test", "--folder-viewer-cast-test"] + arguments
        app.launch()
        app.buttons["Open Viewer"].tap()
        if arguments.contains("--folder-viewer-audio-test") {
            XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 15), file: file, line: line)
        } else if arguments.contains("--folder-viewer-video-test") {
            let probe = app.staticTexts["Playback Probe"]
            XCTAssertTrue(probe.waitForExistence(timeout: 15), file: file, line: line)
            let playing = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                self.playbackValue("rate", probe: probe).flatMap(Float.init).map { $0 > 0 } == true
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [playing], timeout: 15), .completed, file: file, line: line)
        }
        for _ in 0..<2 {
            let castButton = app.buttons["Cast"]
            XCTAssertTrue(castButton.waitForExistence(timeout: 15), file: file, line: line)
            castButton.tap()
            // Exercise the real SDK startup. The older fixture never provided
            // castSource, so prior UI checks could not reach this first-tap path.
            let permission = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
            if permission.waitForExistence(timeout: 2) { permission.tap() }
            let picker = app.navigationBars["Casting"]
            XCTAssertTrue(picker.waitForExistence(timeout: 15), "Cast SDK startup must leave the picker open", file: file, line: line)
            XCTAssertEqual(app.state, .runningForeground, file: file, line: line)
            assertDiscoveryActive(app, file: file, line: line)
            XCTAssertFalse(app.buttons["Copy Diagnostics"].exists, file: file, line: line)
            picker.buttons["Done"].tap()
            XCTAssertTrue(castButton.waitForExistence(timeout: 5), file: file, line: line)
            if arguments.contains("--folder-viewer-audio-test") {
                XCTAssertTrue(app.buttons["Play"].waitForExistence(timeout: 5), file: file, line: line)
            } else if arguments.contains("--folder-viewer-video-test") {
                let paused = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                    self.playbackValue("rate", probe: app.staticTexts["Playback Probe"]).flatMap(Float.init) == 0
                }, object: nil)
                XCTAssertEqual(XCTWaiter.wait(for: [paused], timeout: 5), .completed, file: file, line: line)
            }
        }
    }

    func testCastDiscoveryResumesWithVisiblePicker() {
        let app = XCUIApplication()
        app.launchArguments = ["--folder-viewer-gesture-test", "--folder-viewer-cast-test"]
        app.launch()
        app.buttons["Open Viewer"].tap()
        app.buttons["Cast"].tap()
        let permission = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        if permission.waitForExistence(timeout: 2) { permission.tap() }
        XCTAssertTrue(app.navigationBars["Casting"].waitForExistence(timeout: 15))
        assertDiscoveryActive(app)
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.navigationBars["Casting"].waitForExistence(timeout: 10))
        assertDiscoveryActive(app)
        XCTAssertFalse(app.buttons["Copy Diagnostics"].exists)
        app.navigationBars["Casting"].buttons["Done"].tap()
    }

    private func assertDiscoveryActive(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let probe = app.staticTexts["Cast Discovery Probe"]
        XCTAssertTrue(probe.waitForExistence(timeout: 10), file: file, line: line)
        let scanning = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            probe.label.contains("active=true") && probe.label.contains("passive=false")
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [scanning], timeout: 15), .completed,
                       "SDK discovery must be active while choosing a device: \(probe.label)", file: file, line: line)
    }

    private func playbackValue(_ key: String, probe: XCUIElement) -> String? {
        probe.label.split(separator: ";").first { $0.hasPrefix(key + "=") }
            .map { String($0.dropFirst(key.count + 1)) }
    }

    func testFullScreenTogglePreservesPagingAndSelection() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--folder-viewer-gesture-test", "--folder-viewer-tall-photo-test"]
        app.launch()
        app.buttons["Open Viewer"].tap()
        assertPhoto("first.png", in: app)
        let normalHeight = app.images["first.png"].frame.height
        app.buttons["Full Screen"].tap()
        assertPhoto("first.png", in: app, controlsVisible: false)
        let expanded = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.images["first.png"].frame.height > normalHeight
        }, object: nil)
        let result = XCTWaiter.wait(for: [expanded], timeout: 5)
        if result != .completed { print(app.debugDescription) }
        XCTAssertEqual(result, .completed,
                       "Full screen must expand the media beyond the normal safe area (normal: \(normalHeight), full: \(app.images["first.png"].frame.height))")
        app.swipeLeft()
        assertPhoto("second.png", in: app, controlsVisible: false)
        app.swipeLeft()
        assertPhoto("third.png", in: app, controlsVisible: false)
        app.swipeRight()
        assertPhoto("second.png", in: app, controlsVisible: false)
        app.images["second.png"].tap()
        XCTAssertTrue(app.buttons["Full Screen"].waitForExistence(timeout: 5))
        assertPhoto("second.png", in: app)
        app.swipeRight()
        assertPhoto("first.png", in: app)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Open Viewer"].waitForExistence(timeout: 5))
    }

    func testPhotoSwipesNavigateBothDirectionsAndKeepFullScreen() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--folder-viewer-gesture-test"]
        app.launch()
        app.buttons["Open Viewer"].tap()
        assertPhoto("first.png", in: app)
        app.swipeLeft()
        assertPhoto("second.png", in: app)
        app.swipeLeft()
        assertPhoto("third.png", in: app)
        app.swipeLeft()
        assertPhoto("third.png", in: app)
        app.swipeRight()
        assertPhoto("second.png", in: app)
        app.swipeRight()
        assertPhoto("first.png", in: app)
        app.swipeRight()
        assertPhoto("first.png", in: app)
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Open Viewer"].waitForExistence(timeout: 5))
    }

    func testPhotoCanZoomThenResumeFolderSwiping() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--folder-viewer-gesture-test"]
        app.launch()
        app.buttons["Open Viewer"].tap()
        assertPhoto("first.png", in: app)
        app.images["first.png"].doubleTap()
        app.swipeLeft()
        assertPhoto("first.png", in: app)
        app.images["first.png"].doubleTap()
        app.swipeLeft()
        assertPhoto("second.png", in: app)
    }

    private func assertPhoto(_ name: String, in app: XCUIApplication, controlsVisible: Bool = true, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.images[name].waitForExistence(timeout: 10), "Expected visible photo \(name)", file: file, line: line)
        XCTAssertTrue(app.images[name].isHittable, file: file, line: line)
        let controls = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.buttons["Done"].exists == controlsVisible &&
            app.buttons["Full Screen"].exists == controlsVisible &&
            !app.buttons["Exit Full Screen"].exists
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [controls], timeout: 5), .completed,
                       "Viewer controls must be hidden in full screen", file: file, line: line)
        XCTAssertFalse(app.buttons["Open Viewer"].isHittable, "Viewer must remain full screen", file: file, line: line)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
