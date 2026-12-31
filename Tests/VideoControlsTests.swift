import XCTest
@testable import myFiles

final class VideoControlsTests: XCTestCase {
    func testPlayingControlsHideAfterThreeSecondsAndCanBeShownAgain() {
        var state = VideoControlsState()
        state.update(playing: true, now: 10)
        state.update(playing: true, now: 12.99)
        XCTAssertTrue(state.visible)
        state.update(playing: true, now: 13)
        XCTAssertFalse(state.visible)
        XCTAssertFalse(state.tap(fullScreen: false, now: 14))
        XCTAssertTrue(state.visible)
        state.update(playing: true, now: 17)
        XCTAssertFalse(state.visible)
    }

    func testPausedControlsCanBeHiddenAndResumeDoesNotRevealThem() {
        var state = VideoControlsState()
        state.update(playing: true, now: 0)
        state.update(playing: false, now: 2)
        state.update(playing: false, now: 10)
        XCTAssertTrue(state.visible)
        XCTAssertFalse(state.tap(fullScreen: false, now: 11))
        XCTAssertFalse(state.visible)
        state.update(playing: true, now: 12)
        XCTAssertFalse(state.visible)
        XCTAssertFalse(state.tap(fullScreen: false, now: 13))
        state.update(playing: true, now: 16)
        XCTAssertFalse(state.visible)
    }

    func testInteractionsResetHideDeadlineAndScrubbingSuspendsIt() {
        var state = VideoControlsState()
        state.update(playing: true, now: 0)
        state.interact(now: 2)
        state.update(playing: true, now: 3)
        XCTAssertTrue(state.visible)
        state.scrub(true, now: 4)
        state.update(playing: true, now: 20)
        XCTAssertTrue(state.visible)
        state.scrub(false, now: 20)
        state.update(playing: true, now: 22.99)
        XCTAssertTrue(state.visible)
        state.update(playing: true, now: 23)
        XCTAssertFalse(state.visible)
    }

    func testResumeStartsFreshDeadlineAndManualDismissalCancelsIt() {
        var state = VideoControlsState()
        state.update(playing: true, now: 0)
        state.update(playing: false, now: 1)
        state.update(playing: true, now: 10)
        state.update(playing: true, now: 12.99)
        XCTAssertTrue(state.visible)
        XCTAssertFalse(state.tap(fullScreen: false, now: 13))
        XCTAssertFalse(state.visible)
        XCTAssertFalse(state.tap(fullScreen: false, now: 14))
        state.update(playing: true, now: 16.99)
        XCTAssertTrue(state.visible, "Old hide deadlines must not dismiss newly shown controls")
        state.update(playing: true, now: 17)
        XCTAssertFalse(state.visible)
    }

    func testFullscreenSecondTapExitsThroughInclusiveTwoSecondBoundary() {
        for interval in [0.1, 1.99, 2.0] {
            var state = VideoControlsState()
            XCTAssertFalse(state.tap(fullScreen: true, now: 10))
            XCTAssertFalse(state.visible, "First tap toggles immediately")
            XCTAssertTrue(state.tap(fullScreen: true, now: 10 + interval))
            XCTAssertFalse(state.visible, "Exit must not toggle controls again")
        }
    }

    func testExpiredFullscreenWindowStartsAnotherToggleSequence() {
        var state = VideoControlsState()
        XCTAssertFalse(state.tap(fullScreen: true, now: 0))
        XCTAssertFalse(state.tap(fullScreen: true, now: 2.01))
        XCTAssertTrue(state.visible)
        XCTAssertTrue(state.tap(fullScreen: true, now: 3))
    }

    func testControlInteractionAndFullscreenChangesClearPendingExit() {
        var state = VideoControlsState()
        XCTAssertFalse(state.tap(fullScreen: true, now: 0))
        state.interact(now: 0.1)
        XCTAssertFalse(state.tap(fullScreen: true, now: 0.2))
        state.scrub(true, now: 0.3)
        XCTAssertFalse(state.tap(fullScreen: true, now: 0.4))
        state.resetFullScreenGesture()
        XCTAssertFalse(state.tap(fullScreen: true, now: 0.5))
    }

    func testHiddenControlsCanBeShownThenSecondTapExits() {
        var state = VideoControlsState()
        state.update(playing: true, now: 0)
        state.update(playing: true, now: 3)
        XCTAssertFalse(state.tap(fullScreen: true, now: 4))
        XCTAssertTrue(state.visible)
        XCTAssertTrue(state.tap(fullScreen: true, now: 6))
    }

    func testNormalSurfaceTapsNeverArmFullscreenExit() {
        var state = VideoControlsState()
        XCTAssertFalse(state.tap(fullScreen: false, now: 0))
        XCTAssertFalse(state.tap(fullScreen: false, now: 0.1))
        XCTAssertTrue(state.visible)
        XCTAssertFalse(state.tap(fullScreen: true, now: 0.2))
    }
}
