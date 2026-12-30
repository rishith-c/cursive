import CoreLocation
import SwiftData
import XCTest
@testable import Cursive

/// Pause, resume and finish by voice act on the outing under way, or on the one the app was closed in the middle of.
@MainActor final class SiriOutingTests: XCTestCase {
    private var before: Tracker?
    override func setUp() async throws { before = Siri.tracker }
    override func tearDown() async throws { Siri.tracker = before }
    private func launch(_ folder: URL) throws -> Tracker {
        Tracker(ModelContext(try .cursive(at: folder.appending(path: "cursive.store"))), file: folder.appending(path: "outing"), asking: FakeAsking(), health: FakeHealth())
    }
    private func walk(_ live: LiveRun) {
        for k in 0...40 { let at = live.start + Double(k) * 5; live.take([CLLocation(Fake.top.moved(east: 0, north: Double(k) * 14), at: at)]); live.tick(at: at) }
    }

    func testNothingUnderWayIsSaid() throws {
        let t = try launch(Fake.folder()); Siri.tracker = t
        XCTAssertThrowsError(try Siri.outing()) { XCTAssertTrue($0 is SiriRefusal) }
        XCTAssertNil(t.finishFromSiri())
        Siri.tracker = nil; XCTAssertThrowsError(try Siri.outing())
    }
    func testFinishKeepsTheOuting() throws {
        let t = try launch(Fake.folder()); Siri.tracker = t
        t.go(RunLength.km5.workout)
        let live = try XCTUnwrap(t.live); walk(live)
        XCTAssertEqual(live.left ?? 0, 5_000 - live.distance, accuracy: 0.1)
        XCTAssertTrue(try Siri.outing() === t)
        let run = try XCTUnwrap(t.finishFromSiri())
        XCTAssertNil(t.live); XCTAssertNil(t.elsewhere, "no screen was open to go on to the summary")
        XCTAssertEqual(try XCTUnwrap(t.outings.one(run.id)).metres, 560, accuracy: 5)
        XCTAssertNil(t.finishFromSiri(), "a second time")
    }
    /// The tracking screen is open: it goes on to the summary of this very outing.
    func testAnOpenTrackingScreenIsTold() throws {
        let t = try launch(Fake.folder()); t.watched = true
        t.go(Workout(kind: .walk)); let live = try XCTUnwrap(t.live); walk(live)
        let run = try XCTUnwrap(t.finishFromSiri())
        XCTAssertEqual(t.elsewhere?.run.id, run.id); XCTAssertTrue(t.elsewhere?.over === live)
    }
    /// iOS closed the app in the middle: Finish keeps what was recorded until then.
    func testOneThatWasCutShortIsKept() throws {
        let folder = Fake.folder(), first = try launch(folder)
        first.go(Workout(kind: .run)); walk(try XCTUnwrap(first.live))
        let t = try launch(folder); Siri.tracker = t
        XCTAssertNotNil(t.unfinished); XCTAssertTrue(try Siri.outing() === t)
        let run = try XCTUnwrap(t.finishFromSiri())
        XCTAssertNil(t.unfinished); XCTAssertNotNil(t.outings.one(run.id))
    }
}
