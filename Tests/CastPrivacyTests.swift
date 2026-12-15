import XCTest
import UIKit
@testable import myFiles

@MainActor
private final class PrivacyTransport {
    var connected = true
    var accepts = true
    var messages: [[String: Any]] = []
    var ended = 0
    var transport: CastTransport {
        CastTransport(isConnected: { self.connected }, send: {
            self.messages.append($0); return self.accepts
        }, endSession: { self.ended += 1 })
    }
    var clearID: String? { messages.last { $0["type"] as? String == "clear" }?["requestId"] as? String }
}

@MainActor
final class CastPrivacyTests: XCTestCase {
    private func selectPhoto(_ cast: CastCoordinator, owner: UUID) {
        let file = file("private-photo.jpg")
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 80)).image { context in
            UIColor.red.setFill(); context.fill(CGRect(x: 0, y: 0, width: 40, height: 80))
        }
        cast.select(file, in: [file], content: .image(URL(fileURLWithPath: "/unused/photo.jpg"), image), viewerID: owner)
    }
    private func file(_ name: String) -> FolderViewerFile {
        let connection = Connection(name: "Fixture", url: URL(string: "https://files.example")!)
        return FolderViewerFile(id: name, name: name,
            castSource: CastSource(connection: connection, source: "local", path: name, revision: "fixture")) {
                throw URLError(.cancelled)
            }
    }
    private func load(_ cast: CastCoordinator) throws -> String {
        let id = UUID().uuidString
        try cast.sendLoad(["type": "load", "requestId": id], requestID: id)
        cast.receive(["type": "loaded", "requestId": id])
        return id
    }
    private func assertForgotten(_ cast: CastCoordinator, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertNil(cast.currentID, file: file, line: line)
        XCTAssertEqual(cast.currentName, "", file: file, line: line)
        XCTAssertNil(cast.photo, file: file, line: line)
        XCTAssertNil(cast.preview, file: file, line: line)
        XCTAssertFalse(cast.hasOpenSelection, file: file, line: line)
        XCTAssertFalse(cast.canCastCurrent, file: file, line: line)
        XCTAssertFalse(cast.slideshow, file: file, line: line)
        XCTAssertFalse(cast.playing, file: file, line: line)
        XCTAssertEqual(cast.position, 0, file: file, line: line)
        XCTAssertEqual(cast.duration, 0, file: file, line: line)
        XCTAssertEqual(cast.aspect, .fit, file: file, line: line)
        XCTAssertEqual(cast.framing, CastFraming(), file: file, line: line)
    }

    func testStopImmediatelyForgetsMediaAndConfirmedClearHidesAccessDespiteConnectedTransport() throws {
        let transport = PrivacyTransport(), owner = UUID()
        let cast = CastCoordinator(transport: transport.transport)
        selectPhoto(cast, owner: owner)
        _ = try load(cast)
        cast.aspect = .widescreen; cast.framing = CastFraming(zoom: 3)
        cast.toggleSlideshow()
        cast.receive(["type": "status", "playing": true, "position": 12.0, "duration": 120.0])
        cast.stop()
        cast.stop() // Repeated taps must not replace the outstanding clear ID.
        assertForgotten(cast)
        XCTAssertTrue(cast.visible)
        XCTAssertTrue(cast.busy)
        let clearID = try XCTUnwrap(transport.clearID)
        cast.receive(["type": "cleared", "requestId": clearID])
        XCTAssertEqual(cast.status, "TV cleared")
        XCTAssertTrue(cast.connected) // A raw SDK connection must not retain file access.
        XCTAssertFalse(cast.visible)
        XCTAssertFalse(cast.busy)
        XCTAssertFalse(cast.needsClearRetry)
        cast.viewerDidClose(owner)
        cast.castCurrent()
        XCTAssertEqual(transport.messages.filter { $0["type"] as? String == "load" }.count, 1)
        XCTAssertEqual(transport.messages.filter { $0["type"] as? String == "clear" }.count, 1)
    }

    func testClosingTheOwningPhotoClearsButClosingControlsOrAnotherViewerDoesNot() throws {
        let transport = PrivacyTransport(), owner = UUID()
        let cast = CastCoordinator(transport: transport.transport)
        selectPhoto(cast, owner: owner)
        _ = try load(cast)
        cast.closePicker()
        cast.viewerDidClose(UUID())
        XCTAssertEqual(cast.currentName, "private-photo.jpg")
        XCTAssertNil(transport.clearID)
        cast.viewerDidClose(owner)
        assertForgotten(cast)
        XCTAssertNotNil(transport.clearID)
        XCTAssertEqual(transport.messages.last?["keepSession"] as? Bool, true)
        cast.receive(["type": "cleared", "requestId": transport.clearID!, "sessionKept": true])
        XCTAssertEqual(transport.ended, 0)
        XCTAssertFalse(cast.visible)
    }

    func testClosingPhotoDuringLoadRejectsLateAcknowledgementsAndStatus() throws {
        let transport = PrivacyTransport(), owner = UUID()
        let cast = CastCoordinator(transport: transport.transport)
        selectPhoto(cast, owner: owner)
        let loading = UUID().uuidString
        try cast.sendLoad(["type": "load", "requestId": loading], requestID: loading)
        cast.viewerDidClose(owner)
        cast.receive(["type": "loaded", "requestId": loading])
        cast.receive(["type": "loaded"])
        cast.receive(["type": "status", "playing": true, "position": 20.0, "duration": 90.0])
        cast.receive(["type": "cleared", "requestId": "stale"])
        assertForgotten(cast)
        XCTAssertTrue(cast.busy)
        XCTAssertEqual(cast.status, "Clearing TV…")
        cast.receive(["type": "cleared", "requestId": transport.clearID!])
        cast.receive(["type": "loaded", "requestId": loading])
        XCTAssertFalse(cast.visible)
        assertForgotten(cast)
    }

    func testFailedClearShowsOnlyGenericRetryAndCannotRecastTheClosedPhoto() async throws {
        let transport = PrivacyTransport(), owner = UUID()
        let cast = CastCoordinator(transport: transport.transport)
        selectPhoto(cast, owner: owner)
        _ = try load(cast)
        transport.accepts = false
        cast.viewerDidClose(owner)
        for _ in 0..<100 where !cast.needsClearRetry { await Task.yield() }
        XCTAssertTrue(cast.needsClearRetry)
        XCTAssertTrue(cast.visible)
        XCTAssertFalse(cast.busy)
        XCTAssertEqual(cast.status, "TV clearing unconfirmed")
        assertForgotten(cast)
        cast.castCurrent()
        transport.accepts = true
        cast.retryClear()
        XCTAssertEqual(transport.messages.filter { $0["type"] as? String == "load" }.count, 1)
        XCTAssertEqual(transport.messages.filter { $0["type"] as? String == "clear" }.count, 2)
        XCTAssertEqual(transport.messages.last?["keepSession"] as? Bool, true)
        cast.receive(["type": "cleared", "requestId": transport.clearID!, "sessionKept": true])
        XCTAssertFalse(cast.visible)
    }

    func testClosingAnUnconnectedPhotoDoesNotSendClearOrInitializeCasting() {
        let transport = PrivacyTransport(), owner = UUID()
        transport.connected = false
        let cast = CastCoordinator(transport: transport.transport)
        selectPhoto(cast, owner: owner)
        cast.viewerDidClose(owner)
        assertForgotten(cast)
        XCTAssertTrue(transport.messages.isEmpty)
        XCTAssertFalse(cast.visible)
    }

    func testFreshOpenViewerCannotAdoptALoadFromTheClosedViewer() throws {
        let transport = PrivacyTransport(), oldOwner = UUID()
        let cast = CastCoordinator(transport: transport.transport)
        selectPhoto(cast, owner: oldOwner)
        let oldLoad = try load(cast)
        cast.viewerDidClose(oldOwner)
        cast.receive(["type": "cleared", "requestId": transport.clearID!])
        let newOwner = UUID()
        selectPhoto(cast, owner: newOwner)
        let newLoad = UUID().uuidString
        try cast.sendLoad(["type": "load", "requestId": newLoad], requestID: newLoad)
        cast.receive(["type": "loaded", "requestId": oldLoad])
        XCTAssertTrue(cast.busy)
        cast.viewerDidClose(oldOwner)
        XCTAssertEqual(cast.currentName, "private-photo.jpg")
        cast.receive(["type": "loaded", "requestId": newLoad])
        XCTAssertFalse(cast.busy)
        XCTAssertEqual(cast.status, "Casting")
        cast.viewerDidClose(newOwner)
        cast.receive(["type": "cleared", "requestId": transport.clearID!])
    }

    func testClosingVideoClearsFileAndRetainsConnectionForAFreshSelection() throws {
        let transport = PrivacyTransport(), owner = UUID()
        let cast = CastCoordinator(transport: transport.transport)
        let video = file("video.mp4")
        cast.select(video, in: [video], content: nil, viewerID: owner)
        _ = try load(cast)
        cast.viewerDidClose(owner)
        assertForgotten(cast)
        XCTAssertEqual(transport.messages.last?["keepSession"] as? Bool, true)
        cast.receive(["type": "cleared", "requestId": transport.clearID!, "sessionKept": true])
        XCTAssertEqual(transport.ended, 0)
        XCTAssertFalse(cast.visible)
        selectPhoto(cast, owner: UUID())
        XCTAssertTrue(cast.canCastCurrent)
        _ = try load(cast)
        cast.stop()
        XCTAssertEqual(transport.messages.last?["keepSession"] as? Bool, false)
        cast.receive(["type": "cleared", "requestId": transport.clearID!, "sessionKept": false])
    }

    func testExplicitStopDuringFileClearingEndsTheRetainedSessionAfterAcknowledgment() throws {
        let transport = PrivacyTransport(), owner = UUID()
        let cast = CastCoordinator(transport: transport.transport)
        selectPhoto(cast, owner: owner)
        _ = try load(cast)
        cast.viewerDidClose(owner)
        cast.stop()
        cast.receive(["type": "cleared", "requestId": transport.clearID!, "sessionKept": true])
        XCTAssertEqual(transport.ended, 1)
        assertForgotten(cast)
        XCTAssertFalse(cast.visible)
    }

    func testVideoCompletionKeepsConnectionWithoutRetainingTheFinishedFile() throws {
        let transport = PrivacyTransport(), owner = UUID()
        let cast = CastCoordinator(transport: transport.transport)
        let video = file("video.mp4")
        cast.select(video, in: [video], content: nil, viewerID: owner)
        _ = try load(cast)
        cast.receive(["type": "cleared", "requestId": NSNull(), "reason": "finished", "sessionKept": true])
        assertForgotten(cast)
        XCTAssertFalse(cast.visible)
        XCTAssertEqual(transport.ended, 0)
    }

    func testClosingAudioKeepsActiveRemotePlaybackWithoutOfferingRecast() throws {
        let transport = PrivacyTransport(), owner = UUID()
        let cast = CastCoordinator(transport: transport.transport)
        let file = file("music.m4a")
        cast.select(file, in: [file], content: nil, viewerID: owner)
        _ = try load(cast)
        cast.viewerDidClose(owner)
        XCTAssertTrue(cast.visible)
        XCTAssertFalse(cast.hasOpenSelection)
        XCTAssertFalse(cast.canCastCurrent)
        XCTAssertNil(transport.clearID)
        cast.receive(["type": "status", "playing": true, "position": 2.0, "duration": 80.0])
        XCTAssertTrue(cast.playing)
        XCTAssertEqual(cast.duration, 80)
        cast.stop()
        cast.receive(["type": "cleared", "requestId": transport.clearID!])
        assertForgotten(cast)
    }

    func testNaturalReceiverClearRequiresFreshSelectionBeforeCastingAgain() throws {
        let transport = PrivacyTransport(), owner = UUID()
        let cast = CastCoordinator(transport: transport.transport)
        selectPhoto(cast, owner: owner)
        _ = try load(cast)
        cast.receive(["type": "cleared", "requestId": NSNull(), "reason": "timeout"])
        assertForgotten(cast)
        XCTAssertFalse(cast.visible)
        selectPhoto(cast, owner: UUID())
        XCTAssertTrue(cast.canCastCurrent)
        XCTAssertEqual(cast.status, "Connected")
        cast.stop()
        cast.receive(["type": "cleared", "requestId": transport.clearID!])
    }
}
