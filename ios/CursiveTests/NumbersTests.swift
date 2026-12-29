import XCTest
@testable import Cursive

/// The numbers of an outing: heights from two sensors, two clocks, there and back, and what counts as a visit.
/// Every coordinate is an offset from a made-up point in the Pacific.
final class NumbersTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_000_000), top = Point(lat: 10, lon: -150)

    /// The barometer reads 0 at Start, the GPS reads metres above the sea. One series, one climb.
    func testTheTwoHeightsAreNeverMixed() {
        var r = Recorder(start: start)
        // GPS heard first, at 612 m (12 m too high at first); the barometer a moment later. Then 100 m up over 500 s.
        r.rise(to: 612, by: .gps)
        for k in 0...100 {
            let t = start + Double(k) * 5
            r.rise(to: Double(k), by: .barometer)
            r.rise(to: 600 + Double(k) + (k % 2 == 0 ? 6 : -6), by: .gps)   // noisy, right on average
            r.add(Fix(time: t, point: top.moved(east: 0, north: Double(k) * 7), accuracy: 5))
        }
        XCTAssertEqual(r.climb ?? 0, 100, accuracy: 1.5, "the step from one sensor to the other counted as climb")
        let (samples, aboveSea) = r.levelled
        XCTAssertTrue(aboveSea)
        let heights = samples.compactMap(\.height)
        XCTAssertEqual(heights.first ?? 0, 600, accuracy: 8)
        XCTAssertEqual(heights.last ?? 0, 700, accuracy: 8)
        let steps = zip(heights, heights.dropFirst()).map { abs($1 - $0) }.max() ?? 99
        XCTAssertLessThan(steps, 3, "the profile jumps between the sensors")
    }

    func testHeightsWithOneSensor() {
        var gps = Recorder(start: start), none = Recorder(start: start), baro = Recorder(start: start)
        for k in 0...50 {
            let f = Fix(time: start + Double(k) * 5, point: top.moved(east: 0, north: Double(k) * 7), accuracy: 5)
            gps.rise(to: 200 + Double(k), by: .gps); gps.add(f)
            baro.rise(to: Double(k), by: .barometer); baro.add(f)
            none.add(f)
        }
        XCTAssertTrue(gps.levelled.aboveSea); XCTAssertEqual(gps.levelled.samples.last?.height ?? 0, 250, accuracy: 0.1)
        XCTAssertEqual(gps.climb ?? 0, 50, accuracy: 4)
        XCTAssertFalse(baro.levelled.aboveSea, "a relative height was called height above the sea")
        XCTAssertEqual(baro.levelled.samples.last?.height ?? 0, 50, accuracy: 0.1)
        XCTAssertNil(none.climb); XCTAssertTrue(none.levelled.samples.allSatisfy { $0.height == nil })
    }

    /// After the app was closed and opened again the barometer starts from 0 in another place.
    func testTheBarometerStartingAgain() {
        var r = Recorder(start: start)
        func walk(_ from: Int, _ to: Int, base: Double, zero: Double) {
            for k in from...to {
                r.rise(to: base + Double(k) - zero, by: .barometer); r.rise(to: base + Double(k), by: .gps)
                r.add(Fix(time: start + Double(k) * 5, point: top.moved(east: 0, north: Double(k) * 7), accuracy: 5))
            }
        }
        walk(0, 40, base: 300, zero: 300)
        r.reopen(at: start + 300, stopped: start + 200)
        walk(61, 100, base: 300, zero: 361)
        XCTAssertEqual(r.climb ?? 0, 79, accuracy: 3)
        let h = r.levelled.samples.compactMap(\.height)
        XCTAssertEqual(h.first ?? 0, 300, accuracy: 2); XCTAssertEqual(h.last ?? 0, 400, accuracy: 2)
    }

    func testElapsedAndMovingAreTwoClocks() {
        var r = Recorder(start: start)
        for k in 0...20 { r.add(Fix(time: start + Double(k) * 5, point: top.moved(east: 0, north: Double(k) * 7), accuracy: 5)) }
        r.pause(at: start + 100)
        XCTAssertEqual(r.moving(at: start + 400), 100, accuracy: 0.01)
        XCTAssertEqual(r.elapsed(at: start + 400), 400, accuracy: 0.01)
        r.finish(at: start + 700)   // Finish pressed while paused
        let run = Run(start: start, name: "", samples: r.samples)
        XCTAssertEqual(run.seconds, 100, accuracy: 0.01); XCTAssertEqual(run.elapsed, 700, accuracy: 0.01)
    }

    func testPauses() {
        var r = Recorder(start: start)
        func walk(_ from: Int, _ to: Int) { for k in from...to { r.add(Fix(time: start + Double(k) * 5, point: top.moved(east: 0, north: Double(k) * 7), accuracy: 5)) } }
        walk(0, 20); r.pause(at: start + 102)
        r.resume(at: start + 402); walk(81, 100); r.finish(at: start + 500)
        let p = Run(start: start, name: "", samples: r.samples).pauses
        XCTAssertEqual(p.count, 1)
        XCTAssertEqual(p[0].lowerBound, 102, accuracy: 0.01); XCTAssertEqual(p[0].upperBound, 402, accuracy: 0.01)
    }

    /// Finish is pressed while it is paused: Health is told of that pause too, and that it never ended.
    func testTheLastPauseIsNotMoving() {
        var r = Recorder(start: start)
        func walk(_ from: Int, _ to: Int) { for k in from...to { r.add(Fix(time: start + Double(k) * 5, point: top.moved(east: 0, north: Double(k) * 7), accuracy: 5)) } }
        walk(0, 20); r.pause(at: start + 102)
        r.resume(at: start + 402); walk(81, 100); r.pause(at: start + 502); r.finish(at: start + 1_100)
        let run = Run(start: start, name: "", samples: r.samples), stops = run.stops
        XCTAssertEqual(stops.map(\.paused), [true, false, true])
        for (s, at) in zip(stops, [102.0, 402, 502]) { XCTAssertEqual(s.at, at, accuracy: 0.01) }
        // What Health makes of it: the time outside the pauses is the time on the move.
        var moving = 0.0, from: Double? = 0
        for s in stops { if s.paused { moving += s.at - (from ?? s.at); from = nil } else { from = s.at } }
        if let from { moving += run.elapsed - from }
        XCTAssertEqual(moving, run.seconds, accuracy: 0.5)
    }

    // MARK: A visit

    private func run(_ north: [Double]) -> Run {
        Run(start: start, name: "", samples: north.enumerated().map { Sample(t: Double($0.offset) * 60, d: 0, point: top.moved(east: 0, north: $0.element)) })
    }
    func testAVisitNeedsAnOuting() {
        XCTAssertFalse(run([20, 25, 15, 20]).reached(top), "started and ended beside the pin without going anywhere")
        XCTAssertFalse(run([150, 160, 180, 220, 240]).reached(top), "a car park 150 m away, 90 m of wandering")
        XCTAssertTrue(run([-1000, -500, -100, -500, -1000]).reached(top), "there and back from a kilometre away")
        XCTAssertTrue(run([-150, -80, 0]).reached(top), "150 m up from the car park")
        XCTAssertTrue(run([10, 400, 900, 400, 10]).reached(top), "a loop from the trailhead, where the pin is")
        XCTAssertFalse(run([-1000, -600, -1000]).reached(top), "turned round 600 m short")
        XCTAssertFalse(run([]).reached(top))
    }

    func testARideMayBeFast() {
        for (kind, counts) in [(OutingKind.ride, true), (.hike, false)] {
            var r = Recorder(start: start, kind: kind)
            for k in 0...20 { r.add(Fix(time: start + Double(k), point: top.moved(east: 0, north: Double(k) * 16), accuracy: 5)) }   // 58 km/h downhill
            XCTAssertEqual(r.distance > 300, counts, "\(kind) \(r.distance)")
        }
    }
}
