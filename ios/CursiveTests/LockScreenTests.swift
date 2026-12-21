import ActivityKit
import CoreLocation
import SwiftData
import XCTest
@testable import Cursive

/// The card on the Lock Screen says what the recording says, and its buttons act on that recording.
@MainActor final class LockScreenTests: XCTestCase {
    private func tracker(_ screen: LockScreen? = nil) throws -> Tracker {
        let folder = Fake.folder()
        return Tracker(ModelContext(try .cursive(at: folder.appending(path: "cursive.store"))), file: folder.appending(path: "outing"), asking: FakeAsking(), health: FakeHealth(), lockScreen: screen)
    }
    /// Walks north towards the place, a reading every 7 seconds, and returns the time of the last one.
    @discardableResult private func walk(_ live: LiveRun, from: Double = -1000, to: Double, after: Date? = nil) -> Date {
        var t = after ?? live.start
        for m in stride(from: from, through: to, by: 10) { t += 7; live.take([CLLocation(Fake.top.moved(east: 0, north: m), at: t)]) }
        live.tick(at: t)
        return t
    }

    func testTheCardSaysWhatTheAppSays() async throws {
        let t = try tracker(), card = LockScreen()
        await t.start(Fake.plan(walk: 1000))
        let live = try XCTUnwrap(t.live)
        XCTAssertNil(card.state(live, sure: false).distance, "a distance before any reading")
        let last = walk(live, to: -200), s = card.state(live, sure: false)
        XCTAssertEqual(s.mode, .going); XCTAssertEqual(s.distance, live.units.distance(live.distance)); XCTAssertEqual(s.unit, live.units.short)
        XCTAssertEqual(s.moving, live.seconds, accuracy: 0.01); XCTAssertEqual(s.read.timeIntervalSince(last), 0, accuracy: 0.1)
        XCTAssertGreaterThan(s.way.count, 2); XCTAssertNil(s.land, "a picture that was never made")
        live.toggle()
        XCTAssertEqual(card.state(live, sure: false).mode, .paused)
        t.finish()
    }

    func testArrivedOnlyAtThePlace() async throws {
        let t = try tracker(), card = LockScreen()
        await t.start(Fake.plan(walk: 1000))
        let live = try XCTUnwrap(t.live)
        let near = walk(live, to: -100); XCTAssertEqual(card.state(live, sure: false).mode, .going)
        let top = walk(live, from: -90, to: 0, after: near); XCTAssertEqual(card.state(live, sure: false).mode, .arrived)
        walk(live, from: 10, to: 200, after: top); XCTAssertEqual(card.state(live, sure: false).mode, .going, "arrived for ever")
        t.finish()
    }

    /// No GPS for 20 seconds: the card says so, and its clock stands at the last reading.
    func testLostGPSStopsTheCount() async throws {
        let t = try tracker(), card = LockScreen()
        await t.start(Fake.plan(walk: 1000))
        let live = try XCTUnwrap(t.live), last = walk(live, to: -400), before = live.seconds
        live.tick(at: last + 15); XCTAssertEqual(card.state(live, sure: false).mode, .going)
        live.tick(at: last + 90)
        let s = card.state(live, sure: false)
        XCTAssertEqual(s.mode, .lost); XCTAssertEqual(s.moving, before, accuracy: 0.5); XCTAssertTrue(live.lost)
        live.take([CLLocation(Fake.top.moved(east: 0, north: -390), at: last + 95)]); live.tick(at: last + 95)
        XCTAssertEqual(card.state(live, sure: false).mode, .going)
        live.toggle(); live.tick(at: last + 300)
        XCTAssertEqual(card.state(live, sure: false).mode, .paused, "a pause is not a lost GPS")
        t.finish()
    }

    /// iOS refuses more than 4 KB. The longest name, a full way and a picture at its size limit have to fit.
    func testItFitsInWhatIOSTakes() throws {
        // Bytes as mixed as those of a picture: a run of equal ones can take twice the room in JSON.
        var seed: UInt64 = 7
        func mixed(_ n: Int) -> Data { Data((0..<n).map { _ in seed = seed &* 6364136223846793005 &+ 1442695040888963407; return UInt8(seed >> 56) }) }
        let points = mixed(122)
        let s = LockScreen.State(mode: .going, distance: "123.45", unit: "mi", moving: 12345.678, read: .now, sure: true, land: mixed(2200), way: points, planned: points)
        let a = OutingActivity(place: String(repeating: "\u{5C71}", count: 40), kind: "Hike"), size = try JSONEncoder().encode(s).count + JSONEncoder().encode(a).count
        XCTAssertLessThan(size, 4096)
    }

    func testPauseActsOnTheRecordingAndTwiceIsOnce() async throws {
        let t = try tracker()
        t.pauseFromLockScreen(true)   // nothing recorded: nothing happens
        await t.start(Fake.plan(walk: 1000))
        let live = try XCTUnwrap(t.live)
        t.pauseFromLockScreen(true); XCTAssertTrue(live.recorder.paused)
        t.pauseFromLockScreen(true); XCTAssertTrue(live.recorder.paused, "a late second tap went on again")
        t.pauseFromLockScreen(false); XCTAssertFalse(live.recorder.paused)
        t.finish()
    }

    func testFinishWantsAPauseAndTwoTaps() async throws {
        let t = try tracker()
        await t.start(Fake.plan(walk: 1000))
        let live = try XCTUnwrap(t.live), now = Clock.now
        t.finishFromLockScreen(sure: false, at: now); t.finishFromLockScreen(sure: true, at: now + 1)
        XCTAssertNotNil(t.live, "finished on the move")
        t.pauseFromLockScreen(true)
        t.finishFromLockScreen(sure: true, at: now); XCTAssertNotNil(t.live, "finished with one tap")
        t.finishFromLockScreen(sure: true, at: now + 6); XCTAssertNotNil(t.live, "the first tap counted for more than five seconds")
        t.watched = true
        t.finishFromLockScreen(sure: true, at: now + 8)
        XCTAssertNil(t.live); XCTAssertNotNil(t.outings.one(live.id), "finished and not kept"); XCTAssertEqual(t.elsewhere?.run.id, live.id)
    }

    /// The card goes up with the recording and comes down with it; one left by a killed app goes at the next launch.
    func testTheCardEndsWithTheOuting() async throws {
        try XCTSkipUnless(ActivityAuthorizationInfo().areActivitiesEnabled && UIApplication.shared.applicationState == .active, "Live Activities are off here")
        func up(_ n: Int, _ why: String) async throws {
            for _ in 0..<50 where Activity<OutingActivity>.activities.count != n { try await Task.sleep(for: .milliseconds(100)) }
            XCTAssertEqual(Activity<OutingActivity>.activities.count, n, why)
        }
        try await up(0, "a card from before")
        let t = try tracker(LockScreen())
        await t.start(Fake.plan(walk: 1000))
        try await up(1, "no card")
        t.finish()
        try await up(0, "the card outlived the outing")
        await t.start(Fake.plan(walk: 1000))
        try await up(1, "no second card")
        _ = LockScreen()
        try await up(0, "a card left by a killed app")
        t.finish()
    }
}
