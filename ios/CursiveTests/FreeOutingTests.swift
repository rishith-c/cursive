import CoreLocation
import SwiftData
import XCTest
@testable import Cursive

/// A workout started from anywhere, with no place chosen: recorded, kept, found again, and never taken for a visit.
@MainActor final class FreeOutingTests: XCTestCase {
    let folder = Fake.folder()
    private func launch() throws -> Tracker {
        Tracker(ModelContext(try .cursive(at: folder.appending(path: "cursive.store"))), file: folder.appending(path: "outing"), asking: FakeAsking(), health: FakeHealth())
    }
    private func walk(_ live: LiveRun, from: Int = 0, to: Int, metres: Double = 14, every: Double = 5) {
        for k in from...to {
            let at = live.start + Double(k) * every
            live.take([CLLocation(Fake.top.moved(east: 0, north: Double(k) * metres), at: at)]); live.tick(at: at)
        }
    }

    func testItIsKeptWithoutAPlace() throws {
        let t = try launch()
        t.go(Workout(kind: .run, aim: .distance(1000)))
        let live = try XCTUnwrap(t.live)
        XCTAssertNil(live.plan); XCTAssertNil(live.ahead); XCTAssertEqual(live.kind, .run)
        walk(live, to: 40)
        XCTAssertEqual(live.left ?? 0, 1000 - live.distance, accuracy: 0.1)
        let run = try XCTUnwrap(t.finish())
        XCTAssertNil(t.failure)
        let o = try XCTUnwrap(t.outings.one(run.id), "Finish forgot the workout")
        XCTAssertFalse(o.placed); XCTAssertFalse(o.reached, "a workout is no visit"); XCTAssertNil(o.plan)
        XCTAssertEqual(o.workout?.aim, .distance(1000)); XCTAssertEqual(o.kind, .run)
        XCTAssertEqual(o.placeName, Workout.name(.run, at: run.start, calendar: .current))
        XCTAssertEqual(Point(lat: o.latitude, lon: o.longitude).distance(to: Fake.top), 0, accuracy: 1, "it stands where it began")
        XCTAssertEqual(o.run?.metres ?? 0, 560, accuracy: 5)
        XCTAssertEqual(t.outings.at(place: "").count, 0, "workouts have no place in common")
        XCTAssertTrue(try t.outings.context.fetch(FetchDescriptor<Place>()).isEmpty, "a workout made a place")
    }

    /// Without any reading there is a time and nothing else, and it can still be opened.
    func testWithoutGPS() throws {
        let t = try launch()
        t.go(Workout(kind: .walk))
        let live = try XCTUnwrap(t.live)
        live.tick(at: live.start + 600)
        let run = try XCTUnwrap(t.finish(at: live.start + 600)), o = try XCTUnwrap(t.outings.one(run.id))
        XCTAssertEqual(o.metres, 0); XCTAssertEqual(o.elapsed, 600, accuracy: 1); XCTAssertNotNil(o.run); XCTAssertNil(o.plan)
    }

    /// Killed in the middle of the third step: the next launch goes on in it and says nothing twice.
    func testAKilledWorkoutGoesOnInItsStep() throws {
        var t = try launch()
        let minute = Step(effort: .hard, length: .time(60)), easy = Step(effort: .easy, length: .time(60))
        t.go(Workout.rounds(.run, name: "Six pickups", times: 6, hard: minute, easy: easy, warmUp: .time(60), coolDown: .time(60)))
        let first = try XCTUnwrap(t.live)
        walk(first, to: 30)
        XCTAssertEqual(first.step?.words, "Easy · 1 of 6"); XCTAssertEqual(first.step?.next, "Fast for 1 min")
        t = try launch()
        let u = try XCTUnwrap(t.unfinished, "the workout was lost")
        XCTAssertNil(u.plan); XCTAssertEqual(u.name, "Six pickups")
        t.resumeUnfinished()
        let live = try XCTUnwrap(t.live)
        var said: [String] = []
        live.say = { said.append($0) }
        live.tick(at: Clock.now + 1)
        XCTAssertEqual(live.step?.words, "Easy · 1 of 6"); XCTAssertEqual(said, [], "said again after the restart")
        XCTAssertEqual(live.name, "Six pickups"); XCTAssertNotNil(live.workout)
        t.finish()
        XCTAssertEqual(t.outings.all().map(\.placeName), ["Six pickups"])
    }

    /// An outing written to disk by the app before workouts existed still opens.
    func testAnOldUnfinishedOutingStillOpens() throws {
        let u = Unfinished(id: UUID(), plan: Fake.plan(), kind: .hike, recorder: Recorder(start: Fake.start), trip: nil, saved: Fake.start + 60)
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(u)) as? [String: Any])
        old["workout"] = nil; old["coach"] = nil
        let read = try JSONDecoder().decode(Unfinished.self, from: JSONSerialization.data(withJSONObject: old))
        XCTAssertEqual(read.name, "Fake Hill"); XCTAssertNil(read.workout)
    }

    /// Each step and each mile is said once, and the end once.
    func testItSaysEachStepOnce() throws {
        let t = try launch()
        t.go(Workout(kind: .run, aim: .steps([Step(effort: .warmUp, length: .time(30)), Step(effort: .hard, length: .time(30))])))
        let live = try XCTUnwrap(t.live)
        var said: [String] = []
        live.say = { said.append($0) }
        walk(live, to: 40, metres: 1)
        XCTAssertEqual(said.count, 3, "\(said)")
        XCTAssertTrue(said[0].hasPrefix("Warm up")); XCTAssertTrue(said[1].hasPrefix("Fast")); XCTAssertTrue(live.complete)
        XCTAssertNil(live.step); XCTAssertNil(live.recorder.samples.last?.heart)
        t.finish()
    }

    /// On a loop home is the end, not the distance: a loop is never exactly as long as the GPS says.
    func testALoopEndsAtHome() throws {
        let t = try launch(), side = 300.0
        let corners = [(0.0, 0.0), (side, 0), (side, side), (0, side), (0, 0)].map { Fake.top.moved(east: $0.0, north: $0.1) }
        t.go(Workout(kind: .walk, aim: .distance(4 * side - 200), loop: Route(name: "Test Loop", metres: 4 * side, points: corners, turns: [])))
        let live = try XCTUnwrap(t.live)
        var said: [String] = [], n = 0.0
        live.say = { said.append($0) }
        func go(_ from: Int, _ to: Int) {
            for m in stride(from: from, through: to, by: 10) {
                n += 7
                let leg = min(3, m / Int(side)), k = Double(m - leg * Int(side)) / side, a = corners[leg], b = corners[leg + 1]
                live.take([CLLocation(Point(lat: a.lat + (b.lat - a.lat) * k, lon: a.lon + (b.lon - a.lon) * k), at: live.start + n)]); live.tick(at: live.start + n)
            }
        }
        go(0, 1100)
        XCTAssertFalse(live.complete, "done before home: \(said)"); XCTAssertEqual(live.left ?? 0, 100, accuracy: 15)
        go(1110, 1190)
        XCTAssertTrue(live.complete); XCTAssertEqual(said.filter { $0.contains("back where you started") }.count, 1, "\(said)")
        t.finish()
    }

    /// Three seconds, then it runs. Cancel stops it, and nothing is recorded.
    func testTheCountdown() async throws {
        let t = try launch()
        await t.start(Workout(kind: .run))
        XCTAssertEqual(t.counting, 3); XCTAssertNil(t.live, "it recorded before Go")
        t.cancel()
        XCTAssertNil(t.counting)
        try await Task.sleep(for: .seconds(3.4))
        XCTAssertNil(t.live, "a cancelled countdown started a recording")
        await t.start(Workout(kind: .run))
        try await Task.sleep(for: .seconds(3.4))
        XCTAssertNotNil(t.live); XCTAssertNil(t.counting)
        t.finish()
    }

    func testTheCardFollowsTheSteps() throws {
        let t = try launch(), card = LockScreen()
        t.go(Workout(kind: .run, aim: .steps([Step(effort: .hard, length: .time(60)), Step(effort: .easy, length: .distance(400))])))
        let live = try XCTUnwrap(t.live)
        walk(live, to: 4)
        var s = card.state(live, sure: false)
        XCTAssertEqual(s.step, "Fast"); XCTAssertEqual(s.ends?.timeIntervalSince(s.read) ?? 0, 40, accuracy: 0.5); XCTAssertNil(s.left)
        live.toggle(at: live.start + 20)
        s = card.state(live, sure: false)
        XCTAssertEqual(s.mode, .paused); XCTAssertNil(s.ends, "the card counts on in a pause"); XCTAssertEqual(s.left, "0:40")
        XCTAssertLessThan(try JSONEncoder().encode(s).count, 4000)
        XCTAssertEqual(LockScreen.titles(live).kind, "", "the kind is in the name")
        t.finish()
    }
}
