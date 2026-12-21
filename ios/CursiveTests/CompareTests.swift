import XCTest
@testable import Cursive

/// When are two outings the same route, and where was time gained? Every track is made up, on a point in the Pacific.
final class CompareTests: XCTestCase {
    private let home = Point(lat: 10, lon: -150)
    /// A bent way of 3 km.
    private func up(_ k: Double) -> (Double, Double) { (2500 * k + 180 * sin(k * 9), 1500 * k + 220 * sin(k * 6)) }
    /// A recording of a way: a fix every 5 s, with up to `noise` metres of GPS error.
    private func walk(_ way: (Double) -> (Double, Double), to end: Double = 1, speed: Double = 1.3, noise: Double = 8, seed: Int = 1, mode: String = "hike",
                      lose: ClosedRange<Double>? = nil) -> Run {
        let at = (0...3000).map { way(Double($0) / 3000 * end) }
        var along = [0.0]; for (a, b) in zip(at, at.dropFirst()) { along.append(along.last! + hypot(b.0 - a.0, b.1 - a.1)) }
        var r = Run(start: Date(timeIntervalSinceReferenceDate: Double(seed) * 86_400), mode: mode, name: "Fake", samples: []), i = 0
        for (n, d) in stride(from: 0.0, through: along.last!, by: speed * 5).enumerated() {
            while i < along.count - 1, along[i] < d { i += 1 }
            if let lose, lose.contains(d) { continue }
            let w = Double(n * 7 + seed * 31)
            r.samples.append(Sample(t: Double(n) * 5, d: d, climb: d / 9, height: d / 9, point: home.moved(east: at[i].0 + noise * sin(w * 1.7) / 2, north: at[i].1 + noise * cos(w * 2.3) / 2), at: Double(n) * 5))
        }
        return r
    }

    func testTheSameRouteTwice() {
        XCTAssertTrue(SameWay.same(walk(up), walk(up, speed: 1.6, noise: 25, seed: 4)))
        XCTAssertFalse(SameWay.same(walk(up), walk(up, mode: "run")), "a run and a hike are not compared")
        // There and back along the same line, twice.
        let round = { (k: Double) in self.up(k < 0.5 ? k * 2 : 2 - k * 2) }
        XCTAssertTrue(SameWay.same(walk(round), walk(round, speed: 1.1, seed: 9)))
    }
    func testAnotherTrailToTheSamePlace() {
        // Both ends are the same and the length nearly is; the middle is 90 m to 400 m away.
        for side in [90.0, 400] {
            let other = { (k: Double) in let p = self.up(k); return (p.0 - side * sin(k * .pi), p.1 + side * sin(k * .pi)) }
            XCTAssertFalse(SameWay.same(walk(up), walk(other, seed: 2)), "\(side) m to the side")
        }
    }
    func testAVisitCutShort() {
        XCTAssertFalse(SameWay.same(walk(up), walk(up, to: 0.6, seed: 2)), "a shorter visit would be called the fastest")
        XCTAssertFalse(SameWay.same(walk(up, to: 0.9), walk(up)))
        // Stopping 30 m sooner is still the same route.
        XCTAssertTrue(SameWay.same(walk(up), walk(up, to: 0.99, seed: 2)))
    }
    func testTheRouteInReverse() {
        XCTAssertFalse(SameWay.same(walk(up), walk({ self.up(1 - $0) }, seed: 2)))
        // A loop starts and ends at the same place either way round.
        let loop = { (k: Double) in (400 * sin(k * 2 * .pi), 400 - 400 * cos(k * 2 * .pi)) }
        XCTAssertTrue(SameWay.same(walk(loop), walk(loop, speed: 1, seed: 3)))
        XCTAssertFalse(SameWay.same(walk(loop), walk({ loop(1 - $0) }, seed: 3)))
    }
    func testNoTrack() {
        var r = walk(up); for i in r.samples.indices { r.samples[i].point = nil }
        XCTAssertFalse(SameWay.same(r, r)); XCTAssertTrue(SameWay.groups([r]).isEmpty)
    }

    func testGroups() {
        let a = walk(up, seed: 1), b = walk({ self.up(1 - $0) }, seed: 2), c = walk(up, speed: 1.5, seed: 3), d = walk(up, speed: 1.2, seed: 4), e = walk(up, to: 0.5, seed: 5)
        XCTAssertEqual(SameWay.groups([e, d, c, b, a]).map { $0.map(\.id) }, [[d.id, c.id, a.id], [e.id], [b.id]])
    }

    /// The gains add up to the difference of the totals, and the stretches to each total, in miles and in kilometres.
    func testStretchesAddUp() {
        let a = walk(up), b = walk(up, speed: 1.12, seed: 2), c = walk(up, to: 0.99, speed: 1.41, seed: 3)
        for (x, y) in [(a, b), (b, a), (a, c), (c, b)] {
            for unit in [1609.344, 1000] {
                let s = SameWay.stretches(x, y, unit: unit)
                XCTAssertEqual(s.count, Int(x.metres / unit) + 1); XCTAssertTrue(s.allSatisfy(\.recorded))
                XCTAssertEqual(clock(Double(s.reduce(0) { $0 + $1.first })), clock(x.seconds)); XCTAssertEqual(clock(Double(s.reduce(0) { $0 + $1.second })), clock(y.seconds))
                XCTAssertEqual(s.reduce(0) { $0 + $1.metres }, x.metres, accuracy: 0.01)
            }
        }
        // The walk with the lower speed is slower everywhere, and says so.
        XCTAssertTrue(SameWay.stretches(b, a, unit: 1000).allSatisfy { $0.gained < 0 })
        XCTAssertTrue(SameWay.stretches(a, a, unit: 1000).allSatisfy { $0.gained == 0 })
    }
    /// One just over two kilometres, one just under: the same stretches still.
    func testLengthsEitherSideOfAWholeKilometre() {
        let line = { (k: Double) in (2030 * k, 0.0) }, a = walk(line), b = walk(line, to: 0.98, seed: 2)
        XCTAssertTrue(SameWay.same(a, b))
        let s = SameWay.stretches(a, b, unit: 1000)
        XCTAssertEqual(s.count, 2); XCTAssertEqual(s.reduce(0) { $0 + $1.first }, Int(a.seconds.rounded()))
    }
    /// 300 m of the second kilometre lost under trees: that stretch is not compared, the others are.
    func testAGapIsNotCompared() {
        let a = walk(up), b = walk(up, seed: 2, lose: 1300...1600)
        XCTAssertTrue(SameWay.same(a, b))
        XCTAssertEqual(SameWay.stretches(a, b, unit: 1000).map(\.recorded), [true, false, true, true])
    }

    func testClimbAndSamplesOfASplit() throws {
        let r = walk(up)
        for u in Units.allCases {
            let c = try XCTUnwrap(r.climbs(u.metres, u))
            XCTAssertEqual(c.count, r.splits(u.metres).count); XCTAssertEqual(c.reduce(0, +), u.height(try XCTUnwrap(r.climb)))
        }
        let parts = r.splits(1000).indices.map { r.range(ofSplit: $0, 1000) }
        XCTAssertEqual(parts.first?.lowerBound, 0); XCTAssertEqual(parts.last?.upperBound, r.samples.count - 1)
        for (a, b) in zip(parts, parts.dropFirst()) { XCTAssertTrue(b.lowerBound <= a.upperBound && b.lowerBound >= a.upperBound - 1) }
    }
}
