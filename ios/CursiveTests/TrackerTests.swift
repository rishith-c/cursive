import CoreLocation
import SwiftData
import XCTest
@testable import Cursive

extension CLLocation {
    convenience init(_ p: Point, at t: Date, accuracy: Double = 5, altitude: Double = 0, vertical: Double = -1) {
        self.init(coordinate: p.coordinate, altitude: altitude, horizontalAccuracy: accuracy, verticalAccuracy: vertical, timestamp: t)
    }
}

/// The recording belongs to the app, not to a screen.
@MainActor final class TrackerTests: XCTestCase {
    private func tracker() throws -> Tracker { Tracker(ModelContext(try .cursive(at: Fake.folder().appending(path: "cursive.store")))) }

    func testFinishKeepsTheOuting() throws {
        let t = try tracker()
        t.start(Fake.plan(), kind: .ride)
        let live = try XCTUnwrap(t.live), begin = live.start
        for k in 1...20 { live.take([CLLocation(Fake.top.moved(east: 0, north: Double(k) * 10 - 1000), at: begin + Double(k) * 4)]) }
        let run = try XCTUnwrap(t.finish())
        XCTAssertNil(t.live); XCTAssertNil(t.failure)
        let o = try XCTUnwrap(t.outings.one(run.id), "Finish forgot the outing")
        XCTAssertEqual(o.metres, 190, accuracy: 1); XCTAssertEqual(o.kind, .ride); XCTAssertEqual(o.placeID, "fake-hill")
        XCTAssertEqual(o.run?.route.count, 20)
    }

    /// Making the tracking screen used to make a recording and a location manager, on every redraw, and start its clock.
    func testTheScreenMakesNoRecording() throws {
        let t = try tracker()
        for _ in 0..<5 { _ = TrackingView(plan: Fake.plan()) }
        XCTAssertNil(t.live)
        t.start(Fake.plan())
        let live = t.live
        XCTAssertEqual(live!.start.timeIntervalSinceNow, 0, accuracy: 1, "the clock did not start at Start")
        t.start(Fake.plan("other"))
        XCTAssertTrue(t.live === live, "a second Start replaced the recording")
        t.finish()
    }
}
