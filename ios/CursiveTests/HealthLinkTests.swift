import CoreLocation
import SwiftData
import XCTest
@testable import Cursive

/// An outing that a watch had a part in is kept once, and stands in Health once.
@MainActor final class HealthLinkTests: XCTestCase {
    private let health = FakeHealth(), folder = Fake.folder()
    private func launch() throws -> Tracker {
        Tracker(ModelContext(try .cursive(at: folder.appending(path: "cursive.store"))), file: folder.appending(path: "outing"), asking: FakeAsking(), health: health)
    }
    private func settle() async throws { try await Task.sleep(for: .milliseconds(200)) }
    private func begun(_ t: Tracker) async throws -> LiveRun {
        await t.start(Fake.plan(), kind: .run)
        return try XCTUnwrap(t.live)
    }
    /// What the watch felt at so many seconds, 10 m further north each second.
    private func senses(_ live: LiveRun, _ t: Int, heart: Double = 142) -> Senses {
        let at = live.start + Double(t)
        return Senses(at: at, heart: heart, heartAt: at, cadence: 168, energy: Double(t), fixes: [Fix(time: at, point: Fake.top.moved(east: 0, north: Double(t) * 3), accuracy: 5)])
    }
    /// An outing as the watch recorded it.
    private func wrist(_ id: UUID = UUID(), from start: Date, seconds: Int = 600, inHealth: Bool = false) -> FromWrist {
        var r = Recorder(start: start, kind: .run)
        for t in 0...seconds { r.add(Fix(time: start + Double(t), point: Fake.top.moved(east: 0, north: Double(t) * 3), accuracy: 5)) }
        r.finish(at: start + Double(seconds)); r.energy = 90
        return FromWrist(run: Run(id: id, start: start, mode: "run", name: "Morning run", target: nil, r), plan: nil, workout: Workout(kind: .run), inHealth: inHealth)
    }

    // MARK: Along with the phone

    func testTheWatchIsHeard() async throws {
        let t = try launch(), live = try await begun(t)
        XCTAssertFalse(live.onWatch)
        for k in 10...40 { live.feel(senses(live, k)) }
        XCTAssertEqual(live.recorder.heart, 142); XCTAssertEqual(live.recorder.cadence, 168); XCTAssertEqual(live.recorder.energy, 40)
        XCTAssertEqual(live.distance, 90, accuracy: 6, "the phone heard no GPS: the watch's draws the way")
        live.feel(senses(live, 20, heart: 90))
        XCTAssertEqual(live.recorder.heart, 142, "an older beat took the place of a newer one"); XCTAssertEqual(live.recorder.energy, 40)
        t.finish(at: live.start + 100)
    }
    func testPauseAndFinishFromTheWatch() async throws {
        let t = try launch(), live = try await begun(t)
        live.tick(at: live.start + 50)
        t.pauseFromWatch(true, at: live.start - 5)
        XCTAssertTrue(live.held); XCTAssertGreaterThanOrEqual(live.now, live.start, "a clock that is behind turned the time back")
        t.pauseFromWatch(false, at: .now)
        XCTAssertFalse(live.paused)
        t.watched = true
        t.finishFromWatch(at: .now)
        XCTAssertNil(t.live); XCTAssertEqual(t.elsewhere?.run.id, live.id); XCTAssertNotNil(t.outings.one(live.id))
    }
    /// The watch writes it, with what it felt. The phone waits, and does it itself only when the watch never says so.
    func testThePhoneWaitsForTheWatch() async throws {
        health.writing = .allowed
        let t = try launch(), live = try await begun(t)
        live.feel(senses(live, 30))
        let run = try XCTUnwrap(t.finish(at: live.start + 100))
        try await settle()
        XCTAssertEqual(health.written, [:]); XCTAssertNotNil(t.outings.nextInHealth)
        t.isInHealth(run.id)
        XCTAssertNil(t.outings.nextInHealth); XCTAssertTrue(t.outings.dueInHealth.isEmpty)
        await t.writeToHealth()
        XCTAssertEqual(health.written, [:], "written a second time")
    }
    func testTheWatchCanBeFasterThanThePhone() async throws {
        health.writing = .allowed
        let t = try launch(), live = try await begun(t)
        t.isInHealth(live.id)
        let run = try XCTUnwrap(t.finish(at: live.start + 100))
        try await settle()
        XCTAssertEqual(health.written, [:]); XCTAssertEqual(t.outings.one(run.id)?.inHealth, true)
    }
    func testAnOutingOnDiskKnowsTheWatch() async throws {
        let a = try launch(), live = try await begun(a)
        live.feel(senses(live, 30)); a.live?.checkpoint()
        XCTAssertEqual(try launch().unfinished?.onWatch, true)
    }

    // MARK: From the wrist

    func testAnOutingFromTheWristIsKeptOnce() async throws {
        health.writing = .allowed
        let t = try launch(), f = wrist(from: .now - 3600, inHealth: true)
        XCTAssertTrue(t.take(f)); XCTAssertTrue(t.take(f))
        try await settle()
        let o = try XCTUnwrap(t.outings.all().first)
        XCTAssertEqual(t.outings.all().count, 1); XCTAssertEqual(o.id, f.run.id); XCTAssertTrue(o.inHealth); XCTAssertEqual(o.energy, 90)
        XCTAssertEqual(health.written, [:], "the watch had written it already")
    }
    func testOneTheWatchCouldNotWriteIsWrittenHere() async throws {
        health.writing = .allowed
        let t = try launch(), f = wrist(from: .now - 3600)
        XCTAssertTrue(t.take(f)); try await settle()
        XCTAssertEqual(health.written, [f.run.id: 1])
    }
    /// The watch joined in without a word from the phone and gave it an id of its own.
    func testTheSameOutingUnderAnotherNameIsNotKeptTwice() async throws {
        let t = try launch()
        XCTAssertTrue(t.take(wrist(from: .now - 3600))); XCTAssertTrue(t.take(wrist(from: .now - 3595)))
        XCTAssertEqual(t.outings.all().count, 1)
        XCTAssertTrue(t.take(wrist(from: .now - 9000)))
        XCTAssertEqual(t.outings.all().count, 2, "another outing was taken for the same")
    }
    /// The phone's app was closed on the way and the watch went on: nothing is lost, and nobody is asked about it.
    func testTheLongerRecordingStays() async throws {
        let a = try launch(), live = try await begun(a)
        live.feel(senses(live, 30)); live.tick(at: live.start + 60); a.live?.checkpoint()
        let t = try launch()
        XCTAssertNotNil(t.unfinished)
        XCTAssertTrue(t.take(wrist(live.id, from: live.start, seconds: 900)))
        XCTAssertNil(t.unfinished); XCTAssertEqual(try XCTUnwrap(t.outings.one(live.id)).elapsed, 900, accuracy: 1)
    }
    func testTheLongerRecordingTakesThePlaceOfOneCutShort() async throws {
        let a = try launch(), live = try await begun(a)
        live.feel(senses(live, 30)); live.tick(at: live.start + 60); a.live?.checkpoint()
        let t = try launch()
        t.saveUnfinished()
        XCTAssertTrue(t.take(wrist(live.id, from: live.start, seconds: 900)))
        XCTAssertEqual(t.outings.all().count, 1); XCTAssertEqual(try XCTUnwrap(t.outings.one(live.id)).elapsed, 900, accuracy: 1)
        XCTAssertEqual(t.outings.one(live.id)?.placeID, "fake-hill", "its plan was forgotten")
    }
    /// The phone stayed in the car: its own recording stands still, and the watch has the way. The file can be there before the
    /// word that it is over.
    func testThePhoneStayedBehind() async throws {
        let t = try launch(), f = wrist(from: .now - 900, seconds: 880)
        var still = Recorder(start: f.run.start, kind: .run)
        for k in 1..<180 { still.tick(at: still.start + Double(k) * 5) }
        t.resume(Unfinished(id: f.run.id, plan: Fake.plan(), kind: .run, recorder: still, trip: nil, saved: .now, onWatch: true))
        XCTAssertFalse(t.take(f), "decided before the phone was done")
        t.finishFromWatch(at: f.run.start + 880)
        XCTAssertEqual(try XCTUnwrap(t.outings.one(f.run.id)).elapsed, 880, accuracy: 1, "what came after Finish is in it")
        XCTAssertTrue(t.mayGrow(f.run.id)); XCTAssertTrue(t.take(f)); XCTAssertFalse(t.mayGrow(f.run.id))
        let o = try XCTUnwrap(t.outings.all().first)
        XCTAssertEqual(t.outings.all().count, 1); XCTAssertEqual(o.metres, 2640, accuracy: 30); XCTAssertEqual(o.placeID, "fake-hill")
    }
    /// Finished on the phone; the watch, out of reach, went on until somebody saw it at home.
    func testTheWayHomeIsNoPartOfIt() async throws {
        let t = try launch(), long = wrist(from: .now - 900, seconds: 1800)
        t.resume(Unfinished(id: long.run.id, plan: Fake.plan(), kind: .run, recorder: { var r = Recorder(start: long.run.start, kind: .run); for s in long.run.samples where s.at ?? 0 < 890 { if let p = s.point { r.add(Fix(time: r.start + (s.at ?? 0), point: p, accuracy: 5)) } }; return r }(), trip: nil, saved: .now, onWatch: true))
        t.finish()
        XCTAssertTrue(t.take(long))
        XCTAssertEqual(try XCTUnwrap(t.outings.one(long.run.id)).elapsed, 900, accuracy: 3)
    }
    /// The watch goes on with one cut short here and writes all of it: the phone gives it its ten minutes from now.
    func testOneCutShortIsNotWrittenAtOnce() async throws {
        health.writing = .allowed
        var r = Recorder(start: .now - 3600, kind: .run); r.tick(at: r.start + 600)
        try Unfinished(id: UUID(), plan: Fake.plan(), kind: .run, recorder: r, trip: nil, saved: r.start + 600, onWatch: true).write(to: folder.appending(path: "outing"))
        let t = try launch(); t.saveUnfinished(); try await settle()
        XCTAssertEqual(t.outings.all().count, 1); XCTAssertEqual(health.written, [:])
    }
    func testWhatWasDeletedDoesNotComeBackFromTheWatch() async throws {
        let t = try launch(), f = wrist(from: .now - 3600)
        XCTAssertTrue(t.take(f)); try t.outings.delete(f.run.id)
        XCTAssertTrue(t.take(f)); XCTAssertEqual(t.outings.all().count, 0)
    }
    /// One from the wrist that arrives while the phone records another leaves that one's copy on disk alone.
    func testItComesWhileAnotherIsUnderWay() async throws {
        let t = try launch(), live = try await begun(t)
        XCTAssertTrue(t.take(wrist(from: .now - 7200)))
        XCTAssertTrue(t.live === live); XCTAssertEqual(t.outings.all().count, 1)
        XCTAssertEqual(try launch().unfinished?.id, live.id)
    }
}
