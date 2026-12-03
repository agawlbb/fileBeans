import XCTest
@testable import myFiles

final class MediaEditTests: XCTestCase {
    func testCropMovementStaysInsideImage() {
        let crop = MediaEditCrop(x: 0.2, y: 0.3, width: 0.4, height: 0.5)
        let moved = MediaEditGeometry.moved(crop, dx: 3, dy: -2)
        XCTAssertEqual(moved.x, 0.6, accuracy: 0.000001)
        XCTAssertEqual(moved.y, 0)
        XCTAssertEqual(moved.width, crop.width)
        XCTAssertEqual(moved.height, crop.height)
    }

    func testAllCropCornersKeepPositiveBounds() {
        let crop = MediaEditCrop(x: 0.2, y: 0.3, width: 0.4, height: 0.5)
        for corner in 0..<4 {
            for delta in [-3.0, 3.0] {
                let result = MediaEditGeometry.resized(crop, corner: corner, dx: delta, dy: delta)
                XCTAssertGreaterThanOrEqual(result.x, 0)
                XCTAssertGreaterThanOrEqual(result.y, 0)
                XCTAssertGreaterThanOrEqual(result.width, 0.049999)
                XCTAssertGreaterThanOrEqual(result.height, 0.049999)
                XCTAssertLessThanOrEqual(result.x + result.width, 1.000001)
                XCTAssertLessThanOrEqual(result.y + result.height, 1.000001)
            }
        }
    }

    func testResizingKeepsOppositeCornerFixed() {
        let crop = MediaEditCrop(x: 0.2, y: 0.3, width: 0.4, height: 0.5)
        let result = MediaEditGeometry.resized(crop, corner: 0, dx: 0.1, dy: 0.1)
        XCTAssertEqual(result.x, 0.3, accuracy: 0.000001)
        XCTAssertEqual(result.y, 0.4, accuracy: 0.000001)
        XCTAssertEqual(result.x + result.width, 0.6, accuracy: 0.000001)
        XCTAssertEqual(result.y + result.height, 0.8, accuracy: 0.000001)
    }

    func testEditInfoDecodesOriginalReferral() throws {
        let data = Data(#"{"editable":false,"image":false,"width":0,"height":0,"duration":0,"original":{"source":"disk","path":"/Originals/photo.png","available":true,"server":"owner"}}"#.utf8)
        let info = try JSONDecoder().decode(MediaEditInfo.self, from: data)
        XCTAssertFalse(info.editable)
        XCTAssertEqual(info.original?.path, "/Originals/photo.png")
        XCTAssertEqual(info.original?.server, "owner")
    }
}
