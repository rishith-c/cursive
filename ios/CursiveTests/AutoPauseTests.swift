import XCTest
@testable import Cursive

/// Pausing by itself while the person stands still. Invented coordinates, fixes one second apart as a phone gives them.
final class AutoPauseTests: XCTestCase {
    let start = Date(timeIntervalSinceReferenceDate: 700_000_000), home = Point(lat: 10, lon: -150)
    private var r: Recorder!, clock = 0, north = 0.0
    /// The same wander every time: a slow drift with a small shake, as a still phone gives.
    private func shake(_ k: Int, _ size: Double) -> (Double, Double) { (sin(Double(k) * 0.37) * size + cos(Double(k) * 1.9) * size * 0.3, cos(Double(k) * 0.23) * size) }

    override func setUp() { r = Recorder(start: start); r.autoPause = true; clock = 0; north = 0 }

    private func go(_ seconds: Int, speed: Double, accuracy: Double = 5, noise: Double = 1.2, every: Int = 1) {
        for _ in 0..<seconds {
            clock += 1; north += speed
            let now = start + Double(clock), n = shake(clock, noise)
            if clock % every == 0 { r.add(Fix(time: now, point: home.moved(east: n.0, north: north + n.1), accuracy: accuracy)) }
            r.tick(at: now)
        }
    }
    private var now: Date { start + Double(clock) }

    func testStandingFiveMinutesDoesNotCount() {
        go(300, speed: 1.4); XCTAssertFalse(r.resting)
        go(300, speed: 0); XCTAssertTrue(r.resting)
        go(300, speed: 1.4); XCTAssertFalse(r.resting)
        XCTAssertEqual(r.moving(at: now), 600, accuracy: 15); XCTAssertEqual(r.elapsed(at: now), 900, accuracy: 0.1)
        XCTAssertEqual(r.distance, 840, accuracy: 25)
        r.finish(at: now)
        let run = Run(start: start, name: "", samples: r.samples)
        XCTAssertEqual(run.pauses.count, 1); XCTAssertEqual(run.pauses[0].lowerBound, 300, accuracy: 15); XCTAssertEqual(run.pauses[0].upperBound, 600, accuracy: 15)
        // Nothing in the record runs backwards.
        XCTAssertTrue(zip(r.samples, r.samples.dropFirst()).allSatisfy { $0.t <= $1.t && $0.d <= $1.d && $0.at! <= $1.at! })
    }
    func testAShortStopIsNotAPause() {
        go(120, speed: 1.4); go(20, speed: 0); go(120, speed: 1.4)
        XCTAssertFalse(r.resting); XCTAssertEqual(r.moving(at: now), 260, accuracy: 0.1)
    }
    func testASlowClimbIsNotAPause() {
        for accuracy in [5.0, 10, 20] { setUp(); go(900, speed: 0.3, accuracy: accuracy, noise: accuracy / 8); XCTAssertEqual(r.moving(at: now), 900, accuracy: 0.1, "±\(accuracy) m") }
    }
    func testAWanderingPositionDoesNotWakeIt() {
        go(60, speed: 1.4); go(1800, speed: 0, accuracy: 15, noise: 7)
        XCTAssertTrue(r.resting); XCTAssertLessThan(r.moving(at: now), 200); XCTAssertLessThan(r.distance, 130)
    }
    func testOneWildReadingDoesNotWakeIt() {
        go(60, speed: 1.4); go(120, speed: 0); XCTAssertTrue(r.resting)
        r.add(Fix(time: now + 0.5, point: home.moved(east: 60, north: north), accuracy: 20))
        go(5, speed: 0); XCTAssertTrue(r.resting)
    }
    func testCoarseReadingsWhilePausedStillWakeIt() {
        go(60, speed: 1.4); go(120, speed: 0); let stood = r.moving(at: now), far = r.distance
        go(60, speed: 1.4, accuracy: 40, noise: 4, every: 5)     // what a phone asked for less gives
        XCTAssertFalse(r.resting)
        go(60, speed: 1.4)
        XCTAssertEqual(r.moving(at: now) - stood, 120, accuracy: 20); XCTAssertEqual(r.distance - far, 168, accuracy: 15)
    }
    func testNoSignalIsNotStanding() {
        go(120, speed: 1.4); clock += 200; r.tick(at: now); XCTAssertFalse(r.resting)
        go(20, speed: 0); XCTAssertFalse(r.resting)       // back in the open, not yet standing long enough
        XCTAssertEqual(r.moving(at: now), 340, accuracy: 0.1)
    }
    func testStepsMeanWalking() {
        go(60, speed: 1.4); r.cadence = 90; go(300, speed: 0)
        XCTAssertFalse(r.resting)
    }
    func testAPauseByHandStaysAPause() {
        go(60, speed: 1.4); r.pause(at: now); go(300, speed: 1.4)
        XCTAssertTrue(r.paused); XCTAssertFalse(r.resting); XCTAssertEqual(r.moving(at: now), 60, accuracy: 1)
        r.resume(at: now); go(60, speed: 1.4); XCTAssertEqual(r.moving(at: now), 120, accuracy: 1)
    }
    func testResumeByHandWhileStanding() {
        go(60, speed: 1.4); go(120, speed: 0); let was = r.moving(at: now)
        r.resume(at: now); XCTAssertFalse(r.paused)
        go(10, speed: 0); XCTAssertEqual(r.moving(at: now), was + 10, accuracy: 0.1)
    }
    func testPauseByHandWhileStandingHolds() {
        go(60, speed: 1.4); go(120, speed: 0); r.pause(at: now); go(120, speed: 1.4)
        XCTAssertTrue(r.paused)
    }
    func testAKilledRestGoesOn() throws {
        go(60, speed: 1.4); go(120, speed: 0)
        r = try JSONDecoder().decode(Recorder.self, from: JSONEncoder().encode(r)); XCTAssertTrue(r.resting)
        let was = r.moving(at: now), far = r.distance
        clock += 600; north += 500; r.reopen(at: now, stopped: now - 600)
        XCTAssertFalse(r.paused); go(60, speed: 1.4)
        XCTAssertEqual(r.moving(at: now), was + 60, accuracy: 1); XCTAssertEqual(r.distance - far, 84, accuracy: 10, "the way while the app was closed does not count")
    }
    func testTurnedOff() {
        r.autoPause = false; go(60, speed: 1.4); go(300, speed: 0)
        XCTAssertFalse(r.paused); XCTAssertEqual(r.moving(at: now), 360, accuracy: 0.1)
    }
}
