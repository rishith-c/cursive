import XCTest
@testable import Cursive

final class MedalTests: XCTestCase {
    private func past(_ day: Double, _ metres: Double, climb: Double? = 100, moving: Double = 1000, kind: OutingKind = .hike) -> MedalReason.Past {
        .init(id: UUID(), kind: kind, start: Date(timeIntervalSince1970: day * 86_400), metres: metres, climb: climb, moving: moving)
    }

    func testWhatIsGold() {
        let a = past(1, 2000), b = past(2, 3000), c = past(3, 2500, climb: 300), d = past(4, 2500, moving: 700), e = past(5, 1500), ride = past(6, 900 * 10, kind: .ride)
        let all = [a, b, c, d, e, ride]
        XCTAssertEqual(all.map { MedalReason($0, among: all).record }, ["Your first hike", "Your longest hike", "Your biggest climb", "Your fastest hike", nil, "Your first ride"])
        // The same distance again is no record, and a test too short for a medal is not somebody's first hike.
        XCTAssertNil(MedalReason(past(7, 3000), among: all).record)
        XCTAssertEqual(MedalReason(past(2, 2000), among: [past(1, 300)]).record, "Your first hike")
    }

    /// Whatever the outing's size and shape, its way stays clear of the ring of words, and up is north.
    func testTheWayFitsTheCoin() {
        for metres in [150.0, 1200, 40_000] {
            let way = (0...200).map { i in let k = Double(i) / 200 * 6; return (x: 5000 + metres * cos(k), y: -900 + metres * 0.4 * sin(k)) }
            let d = Medal.die(way: way, ground: nil)
            XCTAssertEqual(d.way.count, way.count)
            XCTAssertLessThan(d.way.map { ($0 * $0).sum().squareRoot() }.max()!, 0.56)
            XCTAssertTrue(d.land.isEmpty)
        }
        let north = Medal.die(way: (0...10).map { (x: 0, y: Double($0) * 300) }, ground: nil).way
        XCTAssertGreaterThan(north.last!.y, north.first!.y)
    }

    func testLandIsNotMadeUp() {
        let way = (0...10).map { (x: Double($0) * 200, y: 0.0) }
        XCTAssertTrue(Medal.die(way: way, ground: { x, _ in x * 0.001 }).land.isEmpty, "level ground was made into hills")
        // Ground rising to the north (z runs south) is highest at the top of the coin.
        let d = Medal.die(way: way, ground: { _, z in 500 - z * 0.3 }), n = d.landSide
        XCTAssertEqual(d.land.count, n * n)
        XCTAssertGreaterThan(d.land[n / 4 * n + n / 2], d.land[n * 3 / 4 * n + n / 2])
    }

    func testMotionJoinsUp() {
        var last = MedalMotion.at(0)
        XCTAssertEqual(last.drawn, 0); XCTAssertEqual(last.coin, 0); XCTAssertEqual(last.carved, 0)
        for i in 1...840 {
            let m = MedalMotion.at(Double(i) / 120)
            XCTAssertLessThan(abs(m.spin - last.spin).truncatingRemainder(dividingBy: 2 * .pi), 0.12); XCTAssertLessThan(abs(m.size - last.size), 0.02); XCTAssertGreaterThanOrEqual(m.carved, last.carved)
            last = m
        }
        XCTAssertEqual(last, MedalMotion.Moment())
    }

    /// Thrown or let go, it ends on a face, never on its edge.
    func testItRestsOnAFace() {
        for v in [-60.0, -7, -0.5, 0, 2, 9, 200] {
            let now = Date(), s = MedalSpin(from: 1.3, speed: v, at: now)
            XCTAssertEqual(s.angle(now), 1.3, accuracy: 1e-9)
            XCTAssertEqual((s.angle(now + 2.2) / .pi).rounded() * .pi, s.angle(now + 2.2), accuracy: 0.01)
        }
    }

    @MainActor func testItIsDrawn() async throws {
        var d = Medal.die(way: (0...50).map { (x: Double($0) * 40, y: 300 * sin(Double($0) / 8)) }, ground: nil)
        d.top = "A very long name of a place that has to fit on the coin"; d.foot = "29 December 2026"; d.large = "1:12:28:31"; d.gold = true
        let press = try XCTUnwrap(MedalPress.shared), made = await press.strike(d), stamp = try XCTUnwrap(made), drawn = await press.still(stamp, side: 300), image = try XCTUnwrap(drawn)
        let data = try XCTUnwrap(image.dataProvider?.data as Data?), row = image.bytesPerRow
        func alpha(_ x: Int, _ y: Int) -> UInt8 { data[y * row + x * 4 + 3] }
        XCTAssertEqual(alpha(2, 2), 0); XCTAssertEqual(alpha(150, 150), 255); XCTAssertEqual(alpha(150, 20), 255)
    }
}
