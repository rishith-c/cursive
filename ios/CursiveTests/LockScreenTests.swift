import ActivityKit
import CoreLocation
import SwiftData
import XCTest
@testable import Cursive

/// The card on the Lock Screen says what the recording says, and its buttons act on that recording.
@MainActor final class LockScreenTests: XCTestCase {
    /// The same folder again is the app launched again after it was killed.
    private func tracker(_ screen: LockScreen? = nil, in folder: URL = Fake.folder()) throws -> Tracker {
        Tracker(ModelContext(try .cursive(at: folder.appending(path: "cursive.store"))), file: folder.appending(path: "outing"), asking: FakeAsking(), health: FakeHealth(), lockScreen: screen)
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
        t.finishFromLockScreen(sure: true, at: now + Tracker.sureFor + 1); XCTAssertNotNil(t.live, "the first tap counted for ever")
        t.watched = true
        t.finishFromLockScreen(sure: true, at: now + Tracker.sureFor + 3)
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
        let folder = Fake.folder(), t = try tracker(LockScreen(), in: folder)
        await t.start(Fake.plan(walk: 1000))
        try await up(1, "no card")
        t.finish()
        try await up(0, "the card outlived the outing")
        await t.start(Fake.plan(walk: 1000))
        try await up(1, "no second card")
        let again = try tracker(LockScreen(), in: folder)
        try await Task.sleep(for: .seconds(1))
        try await up(1, "the card of an unfinished outing went at the next launch")
        again.saveUnfinished()
        try await up(0, "the card outlived the saved outing")
        t.finish()
    }

    // MARK: Long pauses and a killed app

    /// A distance filter can let iOS suspend the app in a long pause. The GPS asks for less, but never sets one.
    func testTheGPSIsNeverGivenADistanceFilter() async throws {
        let t = try tracker()
        await t.start(Fake.plan(walk: 1000))
        let live = try XCTUnwrap(t.live), last = walk(live, to: -500)
        XCTAssertEqual(live.asked, kCLLocationAccuracyBest); XCTAssertEqual(live.filter, kCLDistanceFilterNone)
        live.toggle(); live.take([CLLocation(Fake.top.moved(east: 0, north: -500), at: last + 60)])
        XCTAssertEqual(live.asked, kCLLocationAccuracyHundredMeters, "a pause asks for less")
        XCTAssertEqual(live.filter, kCLDistanceFilterNone, "a distance filter while paused")
        live.toggle(); live.take([CLLocation(Fake.top.moved(east: 0, north: -490), at: last + 70)])
        XCTAssertEqual(live.asked, kCLLocationAccuracyBest); XCTAssertEqual(live.filter, kCLDistanceFilterNone)
        t.finish()
    }

    /// A paused card keeps Paused, Resume and Finish for hours. A moving one says after a minute that the app stopped.
    func testAPausedCardNeverGoesStale() {
        let now = Date.now
        XCTAssertNil(LockScreen.stale(.paused, from: now))
        for mode in [LockScreen.State.Mode.going, .resting, .lost, .arrived] { XCTAssertEqual(LockScreen.stale(mode, from: now), now + 60) }
    }

    /// One rule for the app and the card: while the GPS is lost both stand at the last reading, and the gap is counted
    /// once in both when readings come back.
    func testTheAppAndTheCardShowTheSameTime() async throws {
        let t = try tracker(), card = LockScreen()
        await t.start(Fake.plan(walk: 1000))
        let live = try XCTUnwrap(t.live), last = walk(live, to: -400)
        func same(_ why: String) {
            let s = card.state(live, sure: false)
            XCTAssertEqual(s.moving, live.shownSeconds, accuracy: 0.001, why)
            XCTAssertEqual(clock(s.moving), live.value(.time).0, why)
        }
        same("moving")
        let heard = live.shownSeconds
        live.tick(at: last + 90); XCTAssertTrue(live.lost)
        same("GPS lost"); XCTAssertEqual(live.shownSeconds, heard, accuracy: 0.5, "the app counted on without the GPS")
        XCTAssertEqual(live.value(.time).1, "Time at last GPS")
        live.take([CLLocation(Fake.top.moved(east: 0, north: -390), at: last + 95)]); live.tick(at: last + 95)
        same("back"); XCTAssertEqual(live.shownSeconds, live.recorder.moving(at: last + 95), accuracy: 0.001, "the gap by the recorder's rule")
        XCTAssertGreaterThan(live.shownSeconds, heard + 90, "the gap was not counted")
        live.tick(at: last + 96); same("once")
        XCTAssertEqual(live.shownSeconds, live.recorder.moving(at: last + 96), accuracy: 0.001)
        t.finish()
    }

    /// Records, then the app is killed: what is on disk, and a new launch on the same folder.
    private func killed(paused: Bool) async throws -> (again: Tracker, moving: Double, id: UUID, file: URL) {
        let folder = Fake.folder(), t = try tracker(in: folder)
        await t.start(Fake.plan(walk: 1000))
        let live = try XCTUnwrap(t.live)
        let last = walk(live, to: -300)
        if paused { live.toggle(at: last + 10) }
        live.tick(at: last + 30)   // a checkpoint
        let u = try XCTUnwrap(Unfinished.read(folder.appending(path: "outing")))
        let again = try tracker(in: folder)
        XCTAssertNil(again.live); XCTAssertNotNil(again.unfinished)
        return (again, u.run.seconds, live.id, folder.appending(path: "outing"))
    }

    /// Resume after a kill goes on with the same outing, or asks for the app on screen when iOS would not start the GPS.
    /// The time the app was dead is not counted.
    func testResumeAfterAKillGoesOn() async throws {
        for paused in [true, false] {
            let (t, moving, id, _) = try await killed(paused: paused)
            t.canStartLocation = { false }
            XCTAssertTrue(t.pauseFromLockScreen(false), "the GPS cannot start without the app")
            XCTAssertNil(t.live); XCTAssertNotNil(t.unfinished, "lost while waiting for the app")
            // iOS brings the app up: then it goes on, whenever the intent itself gets there.
            t.canStartLocation = { true }
            NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
            XCTAssertFalse(t.pauseFromLockScreen(false), "a late second call")
            let live = try XCTUnwrap(t.live); XCTAssertEqual(live.id, id); XCTAssertNil(t.unfinished); XCTAssertTrue(t.resumed === live)
            XCTAssertFalse(live.paused)
            XCTAssertEqual(live.seconds, moving, accuracy: 1, "the dead time was counted (paused: \(paused))")
            t.finish()
            XCTAssertEqual(t.outings.one(id)?.moving ?? 0, moving, accuracy: 1)
        }
    }

    /// Pause after a kill keeps the outing on disk, the card stands paused, and Finish then saves it as it was.
    func testPauseThenFinishAfterAKillSavesIt() async throws {
        for paused in [true, false] {
            let (t, moving, id, file) = try await killed(paused: paused)
            XCTAssertFalse(t.pauseFromLockScreen(true))
            XCTAssertNil(t.live, "Pause started the GPS"); XCTAssertNotNil(t.unfinished)
            let u = try XCTUnwrap(t.unfinished)
            let card = LockScreen().state(LiveRun(u, units: Tracker.units, reopen: false), sure: false)
            XCTAssertEqual(card.mode, .paused); XCTAssertEqual(card.moving, moving, accuracy: 0.01)
            let now = Clock.now
            t.finishFromLockScreen(sure: false, at: now)
            t.finishFromLockScreen(sure: true, at: now + 1)
            XCTAssertNil(t.unfinished); XCTAssertNil(Unfinished.read(file), "the copy on disk stayed")
            let o = try XCTUnwrap(t.outings.one(id), "Finish lost the outing (paused: \(paused))")
            XCTAssertEqual(o.moving, moving, accuracy: 1, "the dead time was counted")
        }
    }

    /// Resume was tapped, but nobody unlocked the phone; then it was finished on the card. That wish was for this outing: the
    /// next one stays paused when the app is opened.
    func testAForgottenResumeGoesWithItsOuting() async throws {
        let (t, _, id, _) = try await killed(paused: true)
        t.canStartLocation = { false }
        XCTAssertTrue(t.pauseFromLockScreen(false)); XCTAssertTrue(t.resumeWhenOpen)
        let now = Clock.now
        t.finishFromLockScreen(sure: false, at: now); t.finishFromLockScreen(sure: true, at: now + 1)
        XCTAssertNotNil(t.outings.one(id)); XCTAssertFalse(t.resumeWhenOpen)
        t.canStartLocation = { true }
        await t.start(Fake.plan(walk: 1000))
        let live = try XCTUnwrap(t.live); live.toggle(); XCTAssertTrue(live.paused)
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        XCTAssertTrue(live.paused, "opening the app ended the pause")
        t.finish()
    }

    /// A pocket can touch the card of a dead app too: one tap saves nothing, and nothing is lost.
    func testOneFinishTapAfterAKillKeepsItWaiting() async throws {
        let (t, _, id, _) = try await killed(paused: false)
        let now = Clock.now
        XCTAssertTrue(t.finishFromLockScreen(sure: true, at: now), "the intent was not told to take Tap again down")
        t.finishFromLockScreen(sure: true, at: now + Tracker.sureFor + 1)
        XCTAssertNil(t.outings.one(id)); XCTAssertNotNil(t.unfinished)
        t.finishFromLockScreen(sure: true, at: now + Tracker.sureFor + 3)
        XCTAssertNotNil(t.outings.one(id)); XCTAssertNil(t.unfinished)
    }

    /// iOS may end the app it started for the first tap before the second: the second, in a new launch, still finishes.
    func testTheSecondFinishTapCanComeToANewLaunch() async throws {
        let (t, _, id, file) = try await killed(paused: true)
        let now = Clock.now
        t.finishFromLockScreen(sure: false, at: now)
        XCTAssertNotNil(t.unfinished, "one tap finished it")
        let again = try tracker(in: file.deletingLastPathComponent())
        XCTAssertNotNil(again.unfinished)
        again.finishFromLockScreen(sure: true, at: now + 2)
        XCTAssertNil(again.unfinished); XCTAssertNotNil(again.outings.one(id), "the second tap was lost with the first launch")
    }

    // into CursiveTests/LockScreenTests.swift
    /// iOS ends a card after eight hours: a new one goes up before that when the app is open, and else it comes down.
    func testACardIsRenewedBeforeIOSEndsIt() {
        let up = Date.now
        XCTAssertFalse(LockScreen.old(up, front: true, now: up + 3 * 3600)); XCTAssertTrue(LockScreen.old(up, front: true, now: up + 5 * 3600))
        XCTAssertFalse(LockScreen.old(up, front: false, now: up + 7 * 3600)); XCTAssertTrue(LockScreen.old(up, front: false, now: up + 7.95 * 3600))
    }
}
