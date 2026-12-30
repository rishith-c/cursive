import CoreLocation
import HealthKit
import SwiftData
import XCTest
@testable import Cursive

extension CLLocation {
    convenience init(_ p: Point, at t: Date, accuracy: Double = 5, altitude: Double = 0, vertical: Double = -1) {
        self.init(coordinate: p.coordinate, altitude: altitude, horizontalAccuracy: accuracy, verticalAccuracy: vertical, timestamp: t)
    }
}

/// Answers the permission questions, and says what was asked in which order.
@MainActor final class FakeAsking: Asking {
    var location = Permission.allowed, motion = Permission.allowed
    var changed: () -> Void = {}
    var asked: [String] = []
    func askLocation() { asked.append("location") }
    func askPrecise() async { asked.append("precise") }
    func askMotion() async { asked.append("motion") }
}
@MainActor final class FakeHealth: HealthLog {
    var asked = 0, writing = Permission.denied
    /// What Health holds, by outing, with how often each was written.
    var written: [UUID: Int] = [:]
    var fails = false, slow = false
    func ask() async { asked += 1 }
    func write(_ run: Run) async throws {
        if slow { try await Task.sleep(for: .milliseconds(50)) }
        if fails { throw CancellationError() }
        written[run.id, default: 0] += 1
    }
    func heartRate(from start: Date) -> AsyncStream<(Double, Date)> { AsyncStream { $0.finish() } }
}

/// Tells the heart rate it is given.
@MainActor private final class BeatingHealth: HealthLog {
    let writing = Permission.denied
    private let (told, out) = AsyncStream<(Double, Date)>.makeStream()
    var beats: AsyncStream<(Double, Date)>.Continuation { out }
    func ask() async {}
    func write(_ run: Run) async throws {}
    func heartRate(from start: Date) -> AsyncStream<(Double, Date)> { told }
}

/// The recording belongs to the app, not to a screen.
@MainActor final class TrackerTests: XCTestCase {
    private func tracker() throws -> Tracker {
        let folder = Fake.folder()
        return Tracker(ModelContext(try .cursive(at: folder.appending(path: "cursive.store"))), file: folder.appending(path: "outing"), asking: FakeAsking(), health: FakeHealth())
    }

    func testFinishKeepsTheOuting() async throws {
        let t = try tracker()
        await t.start(Fake.plan(), kind: .ride)
        let live = try XCTUnwrap(t.live), begin = live.start
        for k in 1...20 { live.take([CLLocation(Fake.top.moved(east: 0, north: Double(k) * 10 - 1000), at: begin + Double(k) * 4)]) }
        let run = try XCTUnwrap(t.finish())
        XCTAssertNil(t.live); XCTAssertNil(t.failure)
        let o = try XCTUnwrap(t.outings.one(run.id), "Finish forgot the outing")
        XCTAssertEqual(o.metres, 190, accuracy: 1); XCTAssertEqual(o.kind, .ride); XCTAssertEqual(o.placeID, "fake-hill")
        XCTAssertEqual(o.run?.route.count, 20)
    }

    /// The GPS can tell a reading late, or twice: the way, the clock and "GPS lost" are as if it had not.
    func testALateReadingChangesNothing() async throws {
        let t = try tracker()
        await t.start(Fake.plan())
        let live = try XCTUnwrap(t.live), begin = live.start
        func at(_ k: Int) -> CLLocation { CLLocation(Fake.top.moved(east: 0, north: Double(k) * 3 - 1000), at: begin + Double(k)) }
        for k in 1...30 { live.take([at(k)]) }
        let way = live.distance, count = live.recorder.samples.count, heard = live.lastHeard
        live.take([at(30), at(12), at(5)])
        XCTAssertEqual(live.distance, way); XCTAssertEqual(live.recorder.samples.count, count); XCTAssertEqual(live.lastHeard, heard)
        live.tick(at: begin + 55); XCTAssertTrue(live.lost)
        live.take([at(20)]); XCTAssertTrue(live.lost, "an old reading brought the GPS back")
        live.take([at(56)]); XCTAssertFalse(live.lost)
        for k in 57...60 { live.take([at(k)]) }
        XCTAssertEqual(live.distance, 177, accuracy: 4)
        t.finish()
    }

    /// The heart rate comes from Health, which can tell a beat late, or twice: the newest stays on the screen.
    func testAnOlderBeatDoesNotTakeThePlaceOfANewerOne() async throws {
        let health = BeatingHealth(), folder = Fake.folder()
        let t = Tracker(ModelContext(try .cursive(at: folder.appending(path: "cursive.store"))), file: folder.appending(path: "outing"), asking: FakeAsking(), health: health)
        await t.start(Fake.plan())
        let live = try XCTUnwrap(t.live)
        func beat(_ rate: Double, _ at: Date) async throws { health.beats.yield((rate, at)); try await Task.sleep(for: .milliseconds(100)) }
        try await beat(142, live.start + 2); XCTAssertEqual(live.recorder.heart, 142)
        try await beat(90, live.start + 1); XCTAssertEqual(live.recorder.heart, 142, "an older beat took the place of a newer one")
        try await beat(150, live.start + 3); XCTAssertEqual(live.recorder.heart, 150)
        // An old one is not your heart rate now.
        live.tick(at: live.start + 64); XCTAssertNil(live.recorder.heart)
        t.finish()
    }

    /// Making the tracking screen used to make a recording and a location manager, on every redraw, and start its clock.
    func testTheScreenMakesNoRecording() async throws {
        let t = try tracker()
        for _ in 0..<5 { _ = TrackingView(plan: Fake.plan()) }
        XCTAssertNil(t.live)
        await t.start(Fake.plan())
        let live = t.live
        XCTAssertEqual(live!.start.timeIntervalSinceNow, 0, accuracy: 1, "the clock did not start at Start")
        await t.start(Fake.plan("other"))
        XCTAssertTrue(t.live === live, "a second Start replaced the recording")
        t.finish()
    }

    /// Standing still pauses by itself, and the GPS is asked for less until the person walks.
    func testStandingStillPausesAndAsksTheGPSForLess() async throws {
        UserDefaults.standard.removeObject(forKey: "autoPause")
        let t = try tracker()
        await t.start(Fake.plan())
        let live = try XCTUnwrap(t.live), begin = live.start
        func at(_ k: Int, _ north: Double) { live.take([CLLocation(Fake.top.moved(east: 0, north: north), at: begin + Double(k))]) }
        for k in 1...60 { at(k, Double(k) * 1.4) }
        XCTAssertEqual(live.asked, kCLLocationAccuracyBest)
        for k in 61...120 { at(k, 84) }
        XCTAssertTrue(live.resting); XCTAssertTrue(live.paused); XCTAssertEqual(live.asked, kCLLocationAccuracyNearestTenMeters)
        for k in 121...150 { at(k, 84 + Double(k - 120) * 1.4) }
        XCTAssertFalse(live.paused); XCTAssertEqual(live.asked, kCLLocationAccuracyBest)
        live.toggle(); XCTAssertFalse(live.resting); XCTAssertEqual(live.asked, kCLLocationAccuracyHundredMeters)
        live.toggle(); XCTAssertEqual(live.asked, kCLLocationAccuracyBest)
        t.finish()
    }
    func testAutoPauseTurnedOff() async throws {
        UserDefaults.standard.set(false, forKey: "autoPause"); defer { UserDefaults.standard.removeObject(forKey: "autoPause") }
        let t = try tracker()
        await t.start(Fake.plan())
        let live = try XCTUnwrap(t.live), begin = live.start
        for k in 1...300 { live.take([CLLocation(Fake.top, at: begin + Double(k))]) }
        XCTAssertFalse(live.paused)
        t.finish()
    }
}

/// Never lose one: the app can be closed, killed or crash in the middle of an outing.
@MainActor final class UnfinishedTests: XCTestCase {
    let folder = Fake.folder()
    private func launch() throws -> Tracker {
        Tracker(ModelContext(try .cursive(at: folder.appending(path: "cursive.store"))), file: folder.appending(path: "outing"), asking: FakeAsking(), health: FakeHealth())
    }
    private func walk(_ live: LiveRun, from: Int, to: Int) {
        for k in from...to { live.take([CLLocation(Fake.top.moved(east: 0, north: Double(k) * 7 - 1000), at: live.start + Double(k) * 5)]) }
    }

    func testAKilledOutingIsOfferedAndSaved() async throws {
        var t = try launch()
        XCTAssertNil(t.unfinished)
        await t.start(Fake.plan())
        let live = t.live!
        walk(live, from: 0, to: 20)
        live.tick(at: live.start + 100)
        // Killed here: nothing else is called. The next launch finds it.
        t = try launch()
        let u = try XCTUnwrap(t.unfinished, "the outing was lost")
        XCTAssertEqual(u.name, "Fake Hill"); XCTAssertEqual(u.run.metres, 140, accuracy: 1)
        t.saveUnfinished()
        XCTAssertNil(t.unfinished)
        let o = try XCTUnwrap(t.outings.one(live.id))
        XCTAssertEqual(o.metres, 140, accuracy: 1)
        XCTAssertNil(try launch().unfinished, "offered again after it was saved")
        XCTAssertEqual(try launch().outings.all().count, 1)
    }

    func testAKilledOutingGoesOn() async throws {
        var t = try launch()
        await t.start(Fake.plan(), kind: .run)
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
    func testCheckpointsAreAtMost30SecondsApart() async throws {
        let t = try launch()
        await t.start(Fake.plan())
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

    func testGoingToTheBackgroundWritesACheckpoint() async throws {
        let t = try launch()
        await t.start(Fake.plan())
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

    // into CursiveTests/TrackerTests.swift, class UnfinishedTests
    /// The store takes nothing, as with no room left: the outing stays on disk, and the next one does not take its place.
    func testAnOutingThatCouldNotBeSavedIsNotWrittenOver() async throws {
        let store = folder.appending(path: "cursive.store"), file = folder.appending(path: "outing"), schema = Schema([Place.self, Outing.self, OutingTrack.self])
        try ModelContext(.cursive(at: store)).save()
        let shut = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: store, allowsSave: false, cloudKitDatabase: .none))
        let t = Tracker(ModelContext(shut), file: file, asking: FakeAsking(), health: FakeHealth())
        await t.start(Fake.plan())
        let first = try XCTUnwrap(t.live).id
        t.finish()
        XCTAssertNil(t.live); XCTAssertNotNil(t.failure)
        for _ in 0..<2 {
            await t.start(Fake.plan("other"))
            XCTAssertNil(t.live, "a second outing took the place of the first on disk")
            XCTAssertEqual(Unfinished.read(file)?.id, first)
        }
        XCTAssertEqual(try launch().unfinished?.id, first)
    }
}

/// A walk to a place and back: halfway is the place, not the end.
@MainActor final class RoundTripTests: XCTestCase {
    private func tracker() throws -> Tracker {
        let folder = Fake.folder()
        return Tracker(ModelContext(try .cursive(at: folder.appending(path: "cursive.store"))), file: folder.appending(path: "outing"), asking: FakeAsking(), health: FakeHealth())
    }

    func testTheTopIsHalfway() async throws {
        let t = try tracker()
        await t.start(Fake.plan(walk: 1000))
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
    func testNoRouteIsNeverComplete() async throws {
        let t = try tracker()
        var p = Fake.plan(); p.walk = []; p.walkMetres = nil
        await t.start(p)
        let live = t.live!
        live.tick(at: live.start + 5)
        XCTAssertFalse(live.complete, "\"That is your run\" five seconds in")
        XCTAssertNil(live.left)
        t.finish()
    }
}

/// Permissions are asked before the recording starts; only location is needed.
@MainActor final class PermissionTests: XCTestCase {
    let asking = FakeAsking(), health = FakeHealth()
    private func tracker() throws -> Tracker {
        let folder = Fake.folder()
        return Tracker(ModelContext(try .cursive(at: folder.appending(path: "cursive.store"))), file: folder.appending(path: "outing"), asking: asking, health: health)
    }
    private func settle() async { for _ in 0..<20 { await Task.yield() } }

    func testStartAsksThenRecords() async throws {
        asking.location = .notAsked; asking.motion = .notAsked
        let t = try tracker()
        XCTAssertEqual(asking.asked, [], "asked before Start")
        await t.start(Fake.plan())
        XCTAssertEqual(asking.asked, ["location"]); XCTAssertNil(t.live, "recording before location was allowed")
        try await Task.sleep(for: .milliseconds(1200))
        asking.location = .allowed; asking.changed()
        await settle()
        let live = try XCTUnwrap(t.live, "location was allowed after Start and nothing was recorded")
        XCTAssertEqual(live.start.timeIntervalSinceNow, 0, accuracy: 0.5, "the clock ran while the question was open")
        XCTAssertEqual(asking.asked, ["location", "motion"]); XCTAssertEqual(health.asked, 1)
        XCTAssertNil(t.wanted)
        t.finish()
    }

    func testDeniedWaitsForSettings() async throws {
        asking.location = .denied
        let t = try tracker()
        await t.start(Fake.plan())
        XCTAssertNil(t.live); XCTAssertEqual(t.location, .denied)
        XCTAssertTrue(t.location.locationProblem!.contains("Settings")); XCTAssertTrue(t.location.fixedInSettings)
        XCTAssertEqual(asking.asked, [], "Motion and Health asked for an outing that cannot be recorded")
        asking.location = .allowed; asking.changed()
        await settle()
        XCTAssertNotNil(t.live); XCTAssertNil(t.location.locationProblem)
        t.finish()
    }

    func testLeavingTheScreenForgetsTheStart() async throws {
        asking.location = .denied
        let t = try tracker()
        await t.start(Fake.plan()); t.cancel()
        asking.location = .allowed; asking.changed()
        await settle()
        XCTAssertNil(t.live, "a recording began after its screen was left")
    }

    func testMotionAndHealthAreOptional() async throws {
        asking.motion = .denied
        let t = try tracker()
        await t.start(Fake.plan())
        XCTAssertNotNil(t.live); XCTAssertEqual(t.motion, .denied)
        t.finish()
    }

    func testApproximateAsksForPreciseAndSaysWhatIsMissing() async throws {
        asking.location = .approximate
        let t = try tracker()
        await t.start(Fake.plan())
        XCTAssertEqual(asking.asked.first, "precise")
        XCTAssertNotNil(t.live, "time and steps can still be recorded")
        XCTAssertTrue(t.location.locationProblem!.contains("Precise"))
        t.finish()
    }

    func testEveryStateIsToldApart() {
        XCTAssertEqual(PhonePermissions.read(.notDetermined, .fullAccuracy), .notAsked)
        XCTAssertEqual(PhonePermissions.read(.denied, .fullAccuracy), .denied)
        XCTAssertEqual(PhonePermissions.read(.restricted, .fullAccuracy), .restricted)
        XCTAssertEqual(PhonePermissions.read(.authorizedWhenInUse, .reducedAccuracy), .approximate)
        XCTAssertEqual(PhonePermissions.read(.authorizedWhenInUse, .fullAccuracy), .allowed)
        XCTAssertNotEqual(Permission.denied.locationProblem, Permission.restricted.locationProblem)
        XCTAssertFalse(Permission.restricted.fixedInSettings, "a restriction is not the person's to change")
    }
}

/// A finished outing goes to Health once, when that is allowed.
@MainActor final class HealthWriteTests: XCTestCase {
    let health = FakeHealth(), folder = Fake.folder()
    private func launch() throws -> Tracker {
        Tracker(ModelContext(try .cursive(at: folder.appending(path: "cursive.store"))), file: folder.appending(path: "outing"), asking: FakeAsking(), health: health)
    }
    /// An outing of `seconds`, left unfinished on disk by a killed app, then saved.
    private func finish(_ seconds: Double = 100) async throws -> Tracker {
        let a = try launch()
        await a.start(Fake.plan())
        a.live!.tick(at: a.live!.start + seconds)
        let t = try launch()
        t.saveUnfinished()
        return t
    }
    func testFinishWritesIt() async throws {
        health.writing = .allowed
        let t = try launch()
        await t.start(Fake.plan(), kind: .run)
        let live = t.live!, begin = live.start
        for k in 1...20 { live.take([CLLocation(Fake.top.moved(east: 0, north: Double(k) * 10), at: begin + Double(k) * 4)]) }
        let run = try XCTUnwrap(t.finish(at: begin + 100))
        try await settle()
        XCTAssertEqual(health.written, [run.id: 1]); XCTAssertEqual(t.outings.one(run.id)?.inHealth, true)
    }
    private func settle() async throws { try await Task.sleep(for: .milliseconds(200)) }

    func testWrittenOnce() async throws {
        health.writing = .allowed; health.slow = true
        let t = try await finish()
        // Everything that could write it again while the first write is still going on, and after.
        await t.writeToHealth(); try await settle(); await t.writeToHealth()
        await (try launch()).writeToHealth()
        XCTAssertEqual(Array(health.written.values), [1])
        XCTAssertTrue(t.outings.all()[0].inHealth)
    }
    func testNotAllowedWritesNothing() async throws {
        let t = try await finish()
        try await settle()
        health.writing = .allowed   // allowed only later: the past is not poured in
        await t.writeToHealth()
        XCTAssertEqual(health.written, [:]); XCTAssertEqual(t.outings.all().count, 1)
    }
    func testAFailedWriteIsTriedAtTheNextLaunch() async throws {
        health.writing = .allowed; health.fails = true
        let t = try await finish()
        try await settle()
        XCTAssertFalse(t.outings.all()[0].inHealth)
        health.fails = false
        await (try launch()).writeToHealth()
        XCTAssertEqual(Array(health.written.values), [1])
    }
    func testAFewSecondsAreNotAWorkout() async throws {
        health.writing = .allowed
        let t = try await finish(20)
        try await settle()
        XCTAssertEqual(health.written, [:]); XCTAssertEqual(t.outings.all().count, 1)
    }
    func testBothUsageTextsAreThere() {
        // Asking to write without the text crashes the app.
        for key in ["NSHealthShareUsageDescription", "NSHealthUpdateUsageDescription", "NSPhotoLibraryUsageDescription"] { XCTAssertNotNil(Bundle.main.object(forInfoDictionaryKey: key), key) }
    }

    /// The real Health store. It needs the permission, which a UI test gives (OutingTests), so it is skipped without it.
    func testTheRealHealthStoreKeepsOneWorkoutWithItsRoute() async throws {
        let real = Health()
        try XCTSkipUnless(real.writing == .allowed, "Health is not allowed on this simulator")
        var run = Fake.run(start: .now - 3600, rest: 0)
        run.aboveSea = true
        for i in run.samples.indices where i > 75 { run.samples[i].at! += 300 }   // five minutes standing at the top
        try await real.write(run); try await real.write(run)
        let kept = try await real.workouts(of: run.id)
        XCTAssertEqual(kept.count, 1, "written twice")
        let w = try XCTUnwrap(kept.first)
        XCTAssertEqual(w.workoutActivityType, .hiking)
        XCTAssertEqual(w.duration, run.seconds, accuracy: 2, "the pause counts as exercise")
        XCTAssertEqual(w.endDate.timeIntervalSince(w.startDate), run.elapsed, accuracy: 1)
        XCTAssertEqual(w.statistics(for: HKQuantityType(.distanceWalkingRunning))?.sumQuantity()?.doubleValue(for: .meter()) ?? 0, 2000, accuracy: 1)
        let way = try await real.route(of: w)
        XCTAssertEqual(way.count, run.route.count); XCTAssertEqual(way.first?.altitude ?? 0, 100, accuracy: 1)
    }
}
