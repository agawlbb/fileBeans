import XCTest

final class MusicFolderLabelTests: XCTestCase {
    func testListAndGridDisplayTrackTitleAndArtistWithFilenameFallback() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["--music-folder-label-test"]
        app.launch()
        for grid in [false, true] {
            if grid { app.buttons["Grid"].tap() }
            let titled = app.descendants(matching: .any).matching(identifier: "tagged.mp3").firstMatch
            XCTAssertTrue(titled.waitForExistence(timeout: 15))
            let loaded = XCTNSPredicateExpectation(predicate: NSPredicate(format:
                "label CONTAINS %@ AND label CONTAINS %@", "Fixture Song", "Fixture Artist"), object: titled)
            XCTAssertEqual(XCTWaiter.wait(for: [loaded], timeout: 10), .completed)
            XCTAssertFalse(titled.label.contains("tagged.mp3"))
            let untitled = app.descendants(matching: .any).matching(identifier: "untitled.mp3").firstMatch
            let fallback = XCTNSPredicateExpectation(predicate: NSPredicate(format:
                "label CONTAINS %@ AND label CONTAINS %@", "untitled.mp3", "Fixture Artist"), object: untitled)
            XCTAssertEqual(XCTWaiter.wait(for: [fallback], timeout: 10), .completed)
            let document = app.descendants(matching: .any).matching(identifier: "notes.txt").firstMatch
            XCTAssertTrue(document.label.contains("notes.txt"))
            XCTAssertFalse(document.label.contains("Fixture Artist"))
        }
    }
}
