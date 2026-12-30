import XCTest
@testable import Cursive

/// The GPS made better: by the speed it tells, and by the steps where it is silent.
final class BestFixTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_800_000_000), home = Point(lat: 37.77, lon: -122.45)

    /// The same wandering for every run: some metres off, slowly turning.
    private func off(_ t: Int, _ metres: Double) -> (east: Double, north: Double) {
        let s = Double(t)
        return (metres * (0.8 * sin(s / 9) + 0.5 * sin(s / 3.1)), metres * (0.8 * cos(s / 7) + 0.5 * cos(s / 2.3)))
    }
    private func fix(_ t: Int, east: Double, accuracy: Double = 5, off: (east: Double, north: Double) = (0, 0), speed: Double? = nil) -> Fix {
        Fix(time: start + Double(t), point: home.moved(east: east + off.east, north: off.north), accuracy: accuracy,
            motion: speed.flatMap { Fix.Motion(speed: $0, course: 90, speedAccuracy: 0.3, courseAccuracy: 5) })
    }

    func testTheToldSpeedMakesTheDistanceExact() {
        func walked(told: Bool) -> Double {
            var r = Recorder(start: start, kind: .walk)
            for t in 0...900 { r.add(fix(t, east: Double(t) * 1.4, accuracy: 8, off: off(t, 5), speed: told ? 1.4 : nil)) }
            return abs(r.distance - 1260) / 1260
        }
        XCTAssertLessThan(walked(told: true), 0.02)
        XCTAssertLessThan(walked(told: true), walked(told: false))
    }

    func testWhatTheGPSDoesNotKnowIsNoSpeed() {
        XCTAssertNil(Fix.Motion(speed: -1, course: -1, speedAccuracy: -1, courseAccuracy: -1))
        XCTAssertNil(Fix.Motion(speed: 3, course: -1, speedAccuracy: 0.5, courseAccuracy: -1), "a speed without a direction leads nowhere")
        XCTAssertEqual(Fix.Motion(speed: 0.2, course: -1, speedAccuracy: 0.5, courseAccuracy: -1)?.goes, false)
        XCTAssertEqual(Fix.Motion(speed: 3, course: 90, speedAccuracy: 0.3, courseAccuracy: 5)?.goes, true)
    }

    /// 90 seconds without GPS on a way with a bend: the straight line is 60 m, the steps say 120.
    func testStepsFillAGap() {
        func walked(steps: Bool) -> Double {
            var r = Recorder(start: start, kind: .walk)
            for t in 0...60 { if steps { r.stepped(Double(t) * 1.3) }; r.add(fix(t, east: Double(t) * 1.3)) }
            if steps { r.stepped(60 * 1.3 + 120) }
            for t in 150...153 { r.add(fix(t, east: 78 + 60 + Double(t - 150) * 1.3)) }
            return r.distance
        }
        XCTAssertEqual(walked(steps: true) - walked(steps: false), 60, accuracy: 8)
    }

    /// The first reading comes after ten minutes, on Start and again after a pause: the steps know the way until then.
    func testStepsFillAGapBeforeTheFirstReading() {
        var r = Recorder(start: start, kind: .run)
        for t in 1...1200 { r.stepped(Double(t) * 3); if t > 600 { r.add(fix(t, east: Double(t) * 3)) }; r.tick(at: start + Double(t)) }
        XCTAssertEqual(r.distance, 3600, accuracy: 20)
        r.pause(at: start + 1200); r.stepped(3900); r.resume(at: start + 1300)
        for t in 1301...1420 { r.stepped(3900 + Double(t - 1300) * 3); if t > 1360 { r.add(fix(t, east: Double(t) * 3)) } }
        r.finish(at: start + 1420)
        XCTAssertEqual(r.distance, 3960, accuracy: 20)
        // A few seconds are the usual wait, in which nobody walked far: nothing is added for them.
        var soon = Recorder(start: start, kind: .run)
        for t in 1...10 { soon.stepped(Double(t) * 3) }
        soon.add(fix(10, east: 0))
        XCTAssertEqual(soon.distance, 0)
    }
    /// Steps made in a pause, or while standing about, are not on the way.
    func testStepsInAPauseDoNotCount() {
        var r = Recorder(start: start, kind: .walk)
        for t in 0...60 { r.stepped(Double(t) * 1.3); r.add(fix(t, east: Double(t) * 1.3)) }
        let before = r.distance
        r.pause(at: start + 61); r.stepped(500); r.resume(at: start + 200)
        for t in 201...203 { r.stepped(500); r.add(fix(t, east: 78)) }
        XCTAssertEqual(r.distance, before, accuracy: 3)
    }

    func testClimbIsWholeHills() {
        var gust = Recorder(start: start), hill = Recorder(start: start)
        for t in 0..<600 {
            let noise = 0.6 * sin(Double(t) * 2.1) + 0.4 * sin(Double(t) * 0.9)
            gust.rise(to: noise, by: .barometer, at: start + Double(t))
            hill.rise(to: 30 * (1 - cos(Double(t) / 600 * 2 * .pi)) + noise, by: .barometer, at: start + Double(t))
        }
        XCTAssertEqual(gust.climb ?? -1, 0, accuracy: 0.5)
        XCTAssertEqual(hill.climb ?? 0, 60, accuracy: 3)
    }

    /// An outing on disk from before the speed was kept still opens.
    func testAnOldRecordingStillOpens() throws {
        var r = Recorder(start: start)
        for t in 0...30 { r.add(fix(t, east: Double(t) * 3)) }
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(r)) as? [String: Any])
        for key in ["carried", "strode", "counted", "smooth", "risen", "high"] { old[key] = nil }
        var again = try JSONDecoder().decode(Recorder.self, from: JSONSerialization.data(withJSONObject: old))
        for t in 31...40 { again.add(fix(t, east: Double(t) * 3)) }
        XCTAssertEqual(again.distance, 120, accuracy: 6)
    }

    /// The last ten minutes without GPS, then Finish: no reading comes back, but the steps know the way.
    func testStepsFillAGapThatNeverEnds() {
        var r = Recorder(start: start, kind: .run)
        for t in 1...1800 { r.stepped(Double(t) * 3); if t <= 1200 { r.add(fix(t, east: Double(t) * 3)) }; r.tick(at: start + Double(t)) }
        r.finish(at: start + 1800)
        XCTAssertEqual(r.distance, 5400, accuracy: 20)
        // Paused in there: what is walked in the pause is no part of it, what comes after is.
        var p = Recorder(start: start, kind: .run)
        for t in 1...60 { p.stepped(Double(t) * 3); p.add(fix(t, east: Double(t) * 3)) }
        p.stepped(360); p.pause(at: start + 120); p.stepped(500); p.resume(at: start + 200); p.stepped(800); p.finish(at: start + 300)
        XCTAssertEqual(p.distance, 660, accuracy: 10)
        // Never a reading: an outing of time only.
        var none = Recorder(start: start, kind: .run)
        for t in 1...600 { none.stepped(Double(t) * 3) }
        none.finish(at: start + 600)
        XCTAssertEqual(none.distance, 0)
    }
}
