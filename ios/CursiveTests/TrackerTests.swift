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
    private func tracker() throws -> Tracker {
        let folder = Fake.folder()
        return Tracker(ModelContext(try .cursive(at: folder.appending(path: "cursive.store"))), file: folder.appending(path: "outing"))
    }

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

/// Never lose one: the app can be closed, killed or crash in the middle of an outing.
@MainActor final class UnfinishedTests: XCTestCase {
    let folder = Fake.folder()
    private func launch() throws -> Tracker {
        Tracker(ModelContext(try .cursive(at: folder.appending(path: "cursive.store"))), file: folder.appending(path: "outing"))
    }
    private func walk(_ live: LiveRun, from: Int, to: Int) {
        for k in from...to { live.take([CLLocation(Fake.top.moved(east: 0, north: Double(k) * 7 - 1000), at: live.start + Double(k) * 5)]) }
    }

    func testAKilledOutingIsOfferedAndSaved() throws {
        var t = try launch()
        XCTAssertNil(t.unfinished)
        t.start(Fake.plan())
        let live = t.live!
        walk(live, from: 0, to: 20)
        live.tick(at: live.start + 100)
        // Killed here: nothing else is called. The next launch finds it.
        t = try launch()
        let u = try XCTUnwrap(t.unfinished, "the outing was lost")
        XCTAssertEqual(u.plan.placeName, "Fake Hill"); XCTAssertEqual(u.run.metres, 140, accuracy: 1)
        t.saveUnfinished()
        XCTAssertNil(t.unfinished)
        let o = try XCTUnwrap(t.outings.one(live.id))
        XCTAssertEqual(o.metres, 140, accuracy: 1)
        XCTAssertNil(try launch().unfinished, "offered again after it was saved")
        XCTAssertEqual(try launch().outings.all().count, 1)
    }

    func testAKilledOutingGoesOn() throws {
        var t = try launch()
        t.start(Fake.plan(), kind: .run)
        let first = t.live!
        walk(first, from: 0, to: 20)
        first.tick(at: first.start + 100)
        t = try launch()
        t.resumeUnfinished()
        let live = try XCTUnwrap(t.live)
        XCTAssertNil(t.unfinished)
        XCTAssertEqual(live.id, first.id); XCTAssertEqual(live.start, first.start); XCTAssertEqual(live.kind, .run)
        XCTAssertEqual(live.distance, 140, accuracy: 1)
        t.finish()
        XCTAssertEqual(t.outings.all().map(\.id), [first.id])
        XCTAssertNil(try launch().unfinished)
    }

    /// A checkpoint at Start, then never more than 30 s without one.
    func testCheckpointsAreAtMost30SecondsApart() throws {
        let t = try launch()
        t.start(Fake.plan())
        let live = t.live!
        XCTAssertNotNil(try launch().unfinished, "nothing on disk right after Start")
        var worst = 0.0
        for s in 1...300 {
            live.tick(at: live.start + Double(s))
            if s % 7 == 0 { worst = max(worst, Double(s) - (try launch().unfinished!.saved.timeIntervalSince(live.start))) }
        }
        XCTAssertLessThanOrEqual(worst, 30)
        t.finish()
    }

    func testGoingToTheBackgroundWritesACheckpoint() throws {
        let t = try launch()
        t.start(Fake.plan())
        walk(t.live!, from: 0, to: 10)
        NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: nil)
        XCTAssertEqual(try XCTUnwrap(try launch().unfinished).run.metres, 70, accuracy: 1)
        t.finish()
    }

    /// A long day out must not stutter the app every 20 seconds.
    func testACheckpointOfTenHoursIsQuick() throws {
        var r = Recorder(start: Fake.start)
        for k in 0..<9000 { r.add(Fix(time: Fake.start + Double(k) * 4, point: Fake.top.moved(east: 0, north: Double(k) * 6), accuracy: 5)) }
        let u = Unfinished(id: UUID(), plan: Fake.plan(), kind: .hike, recorder: r, trip: nil, saved: .now), file = folder.appending(path: "long")
        let from = ContinuousClock.now
        try u.write(to: file)
        let took = ContinuousClock.now - from, bytes = try Data(contentsOf: file).count
        print("checkpoint of 9000 samples: \(took), \(bytes) bytes")
        XCTAssertLessThan(took, .milliseconds(150))
    }
}

/// A walk to a place and back: halfway is the place, not the end.
@MainActor final class RoundTripTests: XCTestCase {
    private func tracker() throws -> Tracker {
        let folder = Fake.folder()
        return Tracker(ModelContext(try .cursive(at: folder.appending(path: "cursive.store"))), file: folder.appending(path: "outing"))
    }

    func testTheTopIsHalfway() throws {
        let t = try tracker()
        t.start(Fake.plan(walk: 1000))
        let live = t.live!
        var said: [String] = [], n = 0.0
        live.say = { said.append($0) }
        func go(_ metres: StrideThrough<Double>) { for m in metres { n += 1; live.take([CLLocation(Fake.top.moved(east: 0, north: m), at: live.start + n * 7)]); live.tick(at: live.start + n * 7) } }
        go(stride(from: -1000, through: 0, by: 10))
        XCTAssertEqual(live.distance, 1000, accuracy: 5)
        XCTAssertFalse(live.complete, "done at the top, with the whole way back to go")
        XCTAssertEqual(live.left ?? 0, 1000, accuracy: 40)
        XCTAssertEqual(said, [], "announced at halfway")
        go(stride(from: -10, through: -500, by: -10))
        XCTAssertEqual(live.left ?? 0, 500, accuracy: 40)
        XCTAssertFalse(live.complete)
        go(stride(from: -510, through: -1000, by: -10))
        XCTAssertTrue(live.complete)
        XCTAssertEqual(said.count, 1)
        XCTAssertEqual(t.finish()?.target ?? 0, 2000)
    }

    /// Without a route there is nothing to be done with, so nothing is announced and nothing is left.
    func testNoRouteIsNeverComplete() throws {
        let t = try tracker()
        var p = Fake.plan(); p.walk = []; p.walkMetres = nil
        t.start(p)
        let live = t.live!
        live.tick(at: live.start + 5)
        XCTAssertFalse(live.complete, "\"That is your run\" five seconds in")
        XCTAssertNil(live.left)
        t.finish()
    }
}
