import simd
import XCTest
@testable import Cursive

/// The land of an outing: where points fall, what a place on the way says, and ink on its sky. Invented places.
final class LandTests: XCTestCase {
    /// Whatever side it is seen from, the way stays inside the room left for it, and runs left to right.
    func testTheWayFitsItsRoom() throws {
        let way = (0...60).map { i in let k = Float(i) / 60; return SIMD3<Float>(-6 + 9 * k + sin(k * 9), 1.4 * k, 5 - 7 * k) }
        let room = LandCamera.Room(x: 0.1...0.88, y: 0.36...0.74)
        for turn in stride(from: Float(0), to: 2 * .pi, by: 0.5) {
            let c = LandCamera.fit(way, yaw: LandCamera.yaw(from: way[0], to: way[60]) + turn, aspect: 0.8, room: room, nearest: 1)
            for p in way {
                let q = try XCTUnwrap(c.project(p, aspect: 0.8))
                XCTAssertTrue(q.x > 0.08 && q.x < 0.9 && q.y > 0.34 && q.y < 0.76, "turned \(turn): \(q)")
            }
        }
        let c = LandCamera.fit(way, yaw: LandCamera.yaw(from: way[0], to: way[60]), aspect: 0.8, room: room, nearest: 1)
        let a = try XCTUnwrap(c.project(way[0], aspect: 0.8)), b = try XCTUnwrap(c.project(way[60], aspect: 0.8))
        XCTAssertLessThan(a.x, b.x); XCTAssertGreaterThan(a.y, b.y, "the far end is higher on the screen")
        // One place alone: near, and not closer than allowed.
        XCTAssertEqual(LandCamera.fit([[1, 0, 1]], yaw: 0, aspect: 0.8, room: room, nearest: 7).distance, 7, accuracy: 0.01)
        XCTAssertNil(c.project(c.position - c.forward, aspect: 0.8), "behind the camera")
    }

    private func outing(aboveSea: Bool = true) -> Run {
        // 1 m/s for 10 minutes, a pause of 2 minutes after 5, then 2 m/s.
        var r = Run(start: Date(timeIntervalSinceReferenceDate: 1_000), mode: "hike", name: "Fake", target: nil, samples: [])
        for t in stride(from: 0.0, through: 600, by: 5) {
            let d = t <= 300 ? t : 300 + (t - 300) * 2
            r.samples.append(Sample(t: t, d: d, climb: d / 10, height: 100 + d / 10, point: Point(lat: 10, lon: -150).moved(east: d, north: 0), at: t > 300 ? t + 120 : t))
        }
        r.aboveSea = aboveSea
        return r
    }
    func testAPlaceOnTheWay() throws {
        let r = outing(), s = r.spot(100)
        XCTAssertEqual(s.moving, 500); XCTAssertEqual(s.metres, 700); XCTAssertEqual(try XCTUnwrap(s.pace), 0.5, accuracy: 0.001)
        XCTAssertEqual(s.date, r.start + 620, "the time on the wall counts the pause")
        XCTAssertEqual(s.height, 170); XCTAssertEqual(s.climb, 70)
        XCTAssertNil(outing(aboveSea: false).spot(100).height, "a shape is not a height above the sea")
        XCTAssertEqual(r.spot(9_999).index, 120); XCTAssertEqual(r.spot(-4).index, 0)
        var still = r; still.samples = Array(r.samples.prefix(3)); XCTAssertNil(still.spot(1).pace, "ten seconds say nothing about a pace")
    }
    func testTheWayAndItsHeights() {
        var r = outing()
        XCTAssertEqual(r.way(20).count, 20); XCTAssertEqual(r.way(20).first, 0); XCTAssertEqual(r.way(20).last, 120)
        let p = r.profile(40)
        XCTAssertEqual(p.first?.x, 0); XCTAssertEqual(p.last?.x ?? 0, 1, accuracy: 0.0001); XCTAssertEqual(p.last?.y ?? 0, 1, accuracy: 0.0001)
        for i in r.samples.indices { r.samples[i].height = 5 }
        XCTAssertTrue(r.profile().allSatisfy { $0.y == 0 }, "flat ground is drawn flat")
        for i in r.samples.indices { r.samples[i].height = nil; r.samples[i].point = nil }
        XCTAssertTrue(r.profile().isEmpty); XCTAssertTrue(r.way().isEmpty)
    }

    /// Ink on the land's sky at every hour, 7:1 or better.
    @MainActor func testInkOnTheSky() {
        func light(_ c: SIMD3<Float>) -> Double { func f(_ v: Float) -> Double { v <= 0.04045 ? Double(v) / 12.92 : pow((Double(v) + 0.055) / 1.055, 2.4) }; return 0.2126 * f(c.x) + 0.7152 * f(c.y) + 0.0722 * f(c.z) }
        let ink = light([11 / 255, 12 / 255, 14 / 255]), day = Date(timeIntervalSinceReferenceDate: 780_000_000)
        var worst = 99.0
        for h in 0..<48 {
            let plan = Plan(placeID: "x", placeName: "x", kind: .peak, lat: 10, lon: -150, moment: day + Double(h) * 1800, momentName: "x"), s = Land.sky(Land.light(plan))
            for k in stride(from: Float(0), through: 1, by: 0.25) { worst = min(worst, (light(simd_mix(s.top, s.bottom, [k, k, k])) + 0.05) / (ink + 0.05)) }
        }
        print("ink on the sky, worst hour: \(worst)")
        XCTAssertGreaterThanOrEqual(worst, 7)
    }
}
