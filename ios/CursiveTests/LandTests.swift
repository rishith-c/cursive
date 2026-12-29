import CoreLocation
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

    /// Ink on the sky at every hour, and on the darkest wood behind the veil at the header's lowest line: 7:1 or better.
    @MainActor func testInkOnTheSky() {
        func light(_ c: SIMD3<Float>) -> Double { func f(_ v: Float) -> Double { v <= 0.04045 ? Double(v) / 12.92 : pow((Double(v) + 0.055) / 1.055, 2.4) }; return 0.2126 * f(c.x) + 0.7152 * f(c.y) + 0.0722 * f(c.z) }
        let ink = light([11 / 255, 12 / 255, 14 / 255]), day = Date(timeIntervalSinceReferenceDate: 780_000_000)
        var worst = 99.0
        for h in 0..<96 {
            let sky = LandLight(at: day + Double(h / 2) * 1800, lat: 10, lon: -150, whole: h % 2 == 1).sky
            let wood = simd_mix(sky[0].colour, [0.06, 0.145, 0.16], SIMD3(repeating: Float(0.2)))
            // No words stand over the land of a replay.
            for c in sky.map(\.colour) + (h % 2 == 1 ? [] : [wood]) { for c in [c, LandLight.quiet(c)] { worst = min(worst, (light(c) + 0.05) / (ink + 0.05)) } }
        }
        print("ink on the sky, worst hour: \(worst)")
        XCTAssertGreaterThanOrEqual(worst, 7)
    }

    /// The net over the hills: a straight slope in the tiles has to stay straight, also where two tiles meet.
    func testHeightsBetweenPixels() {
        func tile(_ kx: Int, _ ky: Int) -> [Float] { (0..<(256 * 256)).map { i in Float(kx * 256 + i % 256) * 2 + Float(ky * 256 + i / 256) * 3 } }
        let tiles = ["4,7": tile(4, 7), "5,7": tile(5, 7), "4,8": tile(4, 8), "5,8": tile(5, 8)]
        let z = Relief.resample(tiles, x0: 1200.3, y0: 1990.7, step: 1.327, count: 120)
        for j in 0..<119 { for i in 0..<119 {
            XCTAssertEqual(z[j * 120 + i + 1] - z[j * 120 + i], 2.654, accuracy: 0.01); XCTAssertEqual(z[(j + 1) * 120 + i] - z[j * 120 + i], 3.981, accuracy: 0.01)
        } }
        XCTAssertEqual(z[0], Float((1200.3 - 0.5) * 2 + (1990.7 - 0.5) * 3), accuracy: 0.01)
        // Whole rows at once and one by one: the same heights on rough ground.
        let rough = Dictionary(uniqueKeysWithValues: tiles.keys.map { k in (k, (0..<65_536).map { Float(($0 * 7919 + k.count * 31) % 997) }) })
        var hole = rough; hole["4,8"]![0] = .nan      // one pixel missing, far from what is compared
        let fast = Relief.resample(rough, x0: 1200.3, y0: 1990.7, step: 1.327, count: 120), slow = Relief.resample(hole, x0: 1200.3, y0: 1990.7, step: 1.327, count: 120)
        XCTAssertTrue(zip(fast, slow).allSatisfy { abs($0 - $1) < 0.2 })
        // Only one tile there: its edge carries on, nothing falls to zero.
        XCTAssertGreaterThan(Relief.resample(["4,7": tile(4, 7)], x0: 1024, y0: 1792, step: 1, count: 256).min()!, 7_000)
    }

    /// The matrix the land is drawn with and the points the line is drawn with agree.
    func testTheLineLiesOnTheLand() throws {
        let c = LandCamera.fit([[0, 1, 0], [30, 9, -20]], yaw: 0.4, aspect: 0.7, room: .init(), nearest: 110), m = c.matrix(aspect: 0.7)
        for p in [SIMD3<Float>(3, 2, 1), [40, 12, -60], [-10, 0, 20]] {
            let q = m * SIMD4(p, 1), s = try XCTUnwrap(c.project(p, aspect: 0.7))
            XCTAssertEqual((q.x / q.w + 1) / 2, s.x, accuracy: 0.0001); XCTAssertEqual((1 - q.y / q.w) / 2, s.y, accuracy: 0.0001)
            XCTAssertTrue((0...1).contains(q.z / q.w))
        }
    }

    /// The blur keeps a level plain and the sum of a bump, and spreads it evenly both ways.
    func testSoftening() {
        XCTAssertTrue(Land.soft([Float](repeating: 7, count: 40 * 30), width: 40, by: 2.3).allSatisfy { abs($0 - 7) < 0.001 })
        var z = [Float](repeating: 0, count: 41 * 31); z[15 * 41 + 20] = 100
        let s = Land.soft(z, width: 41, by: 2)
        XCTAssertEqual(s.reduce(0, +), 100, accuracy: 0.01); XCTAssertEqual(s[15 * 41 + 20], 100 / (2 * .pi * 4), accuracy: 0.1)
        for (a, b) in [(15 * 41 + 23, 15 * 41 + 17), (18 * 41 + 20, 12 * 41 + 20), (15 * 41 + 23, 18 * 41 + 20)] { XCTAssertEqual(s[a], s[b], accuracy: 0.0001); XCTAssertEqual(s[a] / s[15 * 41 + 20], exp(-9 / 8), accuracy: 0.001) }
    }

    /// Finer ground near the place runs into the wide ground without a step, and the mesh is close where the outing is.
    func testTheFinerGround() {
        func grid(_ n: Int, _ step: Double, _ f: (Double, Double) -> Double) -> HeightGrid {
            let m = Double(n - 1) / 2
            return HeightGrid(width: n, height: n, spacing: step, values: (0..<(n * n)).map { Float(f((Double($0 % n) - m) * step, (Double($0 / n) - m) * step)) }, originX: 0, originY: 0, step: 1, zoom: 0)
        }
        let hill = { (x: Double, z: Double) in 300 + 0.1 * x - 0.05 * z }
        let g = LandGround(wide: grid(101, 40, hill), fine: grid(201, 8) { hill($0, $1) + 6 })
        XCTAssertEqual(g.height(0, 0), 306, accuracy: 0.01); XCTAssertEqual(g.height(1200, 0), 420, accuracy: 0.01)
        var last = g.height(0, 100)
        for x in stride(from: Float(1), to: 1500, by: 1) { let h = g.height(x, 100); XCTAssertLessThan(abs(h - last), 0.2, "a step at \(x)"); last = h }
        XCTAssertEqual(g.height(99_999, 0), g.height(2000, 0), "past the edge it is the edge's")
        let l = LandGround.lines(-300, 500, step: 8, wide: 52, to: 2000), gaps = zip(l, l.dropFirst()).map { $1 - $0 }
        XCTAssertEqual(l.first, -2000); XCTAssertEqual(l.last, 2000)
        XCTAssertTrue(gaps.allSatisfy { $0 >= 0 && $0 <= 52.01 }); XCTAssertTrue(zip(l, gaps).allSatisfy { $0 < -300 || $0 >= 499 || $1 <= 8.01 })
    }

    /// The sea lies flat over its floor; a polder behind its dike and a desert below the sea stay dry.
    func testTheSea() throws {
        func grid(_ lat: Double, _ lon: Double, _ f: (Int, Int) -> Float) -> HeightGrid {
            let n = 61, p = Relief.pixel(.init(latitude: lat, longitude: lon), zoom: 12)
            return HeightGrid(width: n, height: n, spacing: 30, values: (0..<(n * n)).map { f($0 % n, $0 / n) }, originX: p.x - 30, originY: p.y - 30, step: 1, zoom: 12)
        }
        // The floor falls away to the west of a beach; to the east, behind a dike, the ground lies three metres deep.
        let coast = { (x: Int, _: Int) -> Float in x < 30 ? Float(x - 30) : x > 45 ? -3 : 4 }
        var g = grid(37.8, -122.6, coast); let sea = try XCTUnwrap(Sea.flood(&g))
        XCTAssertEqual(g.at(3, 30), 0); XCTAssertEqual(g.at(29, 30), 0); XCTAssertEqual(g.at(35, 30), 4); XCTAssertEqual(g.at(50, 30), -3)
        XCTAssertEqual(sea.at(3, 30), 1, accuracy: 0.001); XCTAssertEqual(sea.at(50, 30), 0, accuracy: 0.001)
        var valley = grid(36.25, -116.85, coast); XCTAssertNil(Sea.flood(&valley), "Death Valley"); XCTAssertEqual(valley.at(3, 30), -27)
        var hills = grid(37.8, -122.6) { x, y in Float(x + y) }; XCTAssertNil(Sea.flood(&hills))
    }

    /// Gentle hills are drawn twice as high as they are, walls hardly higher.
    @MainActor func testSteepGroundIsNotMadeSteeper() async throws {
        func rise(_ slope: Float) async throws -> Float {
            let n = 101, c = CLLocationCoordinate2D(latitude: 10, longitude: -150), p = Relief.pixel(c, zoom: 14), s = 20 / Relief.metresPerPixel(lat: 10, zoom: 14)
            let g = HeightGrid(width: n, height: n, spacing: 20, values: (0..<(n * n)).map { Float($0 % n) * 20 * slope }, originX: p.x - 50 * s, originY: p.y - 50 * s, step: s, zoom: 14)
            return try await Land(ground: LandGround(wide: g, fine: nil), span: 1000, place: c, route: []).rise
        }
        let hill = try await rise(0.3), wall = try await rise(2.5), between = try await rise(0.77)
        XCTAssertEqual(hill, 2); XCTAssertEqual(wall, 1.2, accuracy: 0.001); XCTAssertEqual(between, 1.15 / 0.77, accuracy: 0.01)
    }

    /// A photo from the air lies the way the heights do, north up, and runs out softly beside a tile nobody has.
    func testAPhotoLiesOnItsGround() async throws {
        // Where four tiles meet, far out on the ocean: three made here, the fourth is not there.
        let z = 16, kx = 20_000, ky = 33_000, n = Double(1 << z)
        let c = CLLocationCoordinate2D(latitude: atan(sinh(.pi * (1 - 2 * Double(ky) / n))) * 180 / .pi, longitude: Double(kx) / n * 360 - 180)
        let made = [(-1, -1, UIColor.red), (0, -1, .green), (-1, 0, .blue)].map { (dx, dy, colour) -> URL in
            let f = UIGraphicsImageRendererFormat(); f.scale = 1
            let file = Relief.folder.appending(path: "photo-\(z)-\(kx + dx)-\(ky + dy).jpg")
            try? UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256), format: f).jpegData(withCompressionQuality: 1) { colour.setFill(); $0.fill(CGRect(x: 0, y: 0, width: 256, height: 256)) }.write(to: file)
            return file
        }
        defer { made.forEach { try? FileManager.default.removeItem(at: $0) } }
        let found = await Aerial.square(around: c, metres: 400 * Relief.metresPerPixel(lat: c.latitude, zoom: z), zoom: z), p = try XCTUnwrap(found)
        XCTAssertEqual(p.side, 400)
        func at(_ x: Int, _ y: Int) -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8) { let i = (y * 400 + x) * 4; return (p.bytes[i + 2], p.bytes[i + 1], p.bytes[i], p.bytes[i + 3]) }
        XCTAssertGreaterThan(at(40, 40).r, 240, "north west"); XCTAssertLessThan(at(40, 40).g, 15)
        XCTAssertGreaterThan(at(350, 5).g, 200, "north east"); XCTAssertGreaterThan(at(5, 350).b, 200, "south west")
        XCTAssertEqual(at(350, 350).a, 0, "nothing is made up where there is no photo")
        XCTAssertLessThan(at(350, 194).a, 30, "it runs out"); XCTAssertGreaterThan(at(350, 5).a, 230)
        XCTAssertEqual(Aerial.url(z: 16, x: 3, y: 7).path.suffix(7), "/16/7/3", "the row comes before the column")
    }

    /// The shadows on a made-up ridge lie where the sun's height says, in real metres, and nowhere at noon.
    @MainActor func testShadowsFallWhereTheyShould() async throws {
        let n = 281, step = 10.0, m = Double(n - 1) / 2
        // A ridge from north to south, 200 m high and 200 m wide on each side, on a plain.
        let z = (0..<(n * n)).map { i in Float(max(0, 200 - abs((Double(i % n) - m) * step))) }
        let c = CLLocationCoordinate2D(latitude: 10, longitude: -150), p = Relief.pixel(c, zoom: 14), s = step / Relief.metresPerPixel(lat: 10, zoom: 14)
        let g = HeightGrid(width: n, height: n, spacing: step, values: z, originX: p.x - m * s, originY: p.y - m * s, step: s, zoom: 14)
        let land = try await Land(ground: LandGround(wide: g, fine: nil), span: 1000, place: c, route: [])
        let gpu = try XCTUnwrap(LandGPU.shared); var light = LandLight(at: .now, lat: 10, lon: -150)
        // From the east, 15 degrees high: the shadow of 200 m is 746 m long, to the west.
        light.cast = [1, tan(15 * .pi / 180), 0]
        let lowSun = await gpu.sunlit(land, light), low = try XCTUnwrap(lowSun)
        func at(_ x: Float, _ v: [(SIMD2<Float>, Float)]) -> Float { v.min { simd_distance($0.0, [x, 0]) < simd_distance($1.0, [x, 0]) }!.1 }
        XCTAssertGreaterThan(at(100, low), 0.95, "the side to the sun"); XCTAssertGreaterThan(at(400, low), 0.95)
        XCTAssertLessThan(at(-300, low), 0.05); XCTAssertLessThan(at(-600, low), 0.05); XCTAssertGreaterThan(at(-900, low), 0.95, "beyond the shadow")
        light.cast = [1, tan(80 * .pi / 180), 0]
        let noonSun = await gpu.sunlit(land, light), noon = try XCTUnwrap(noonSun)
        XCTAssertGreaterThan(at(-100, noon), 0.95); XCTAssertGreaterThan(at(-600, noon), 0.95)
        light.cast = [1, tan(-6 * .pi / 180), 0]
        let nightSun = await gpu.sunlit(land, light), night = try XCTUnwrap(nightSun)
        XCTAssertLessThan(at(400, night), 0.05); XCTAssertLessThan(at(0, night), 0.05)
    }

    /// The details while the clock runs ahead of the last reading: the splits still add up to the moving time above them.
    @MainActor func testTheSheetAddsUp() {
        let r = outing()
        for ahead in [0.0, 0.4, 2, 17] {
            let s = OutingDetails.splits(r, r.seconds + ahead)
            XCTAssertEqual(clock(Double(s.reduce(0) { $0 + $1.seconds })), clock(r.seconds + ahead))
        }
        XCTAssertTrue(OutingDetails.splits(Run(start: .now, name: "", samples: []), 5).isEmpty)
    }

    @MainActor func testAPictureOfTheLandServesTheWholeDay() {
        let here = Point(lat: 37.86, lon: -119.54), noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now)!
        func key(_ d: Date, _ way: [Point] = [], _ side: CGFloat = 440) -> String { LandStill.key(here, on: d, route: way, side: side) }
        XCTAssertEqual(key(noon), key(noon + 61.5)); XCTAssertNotEqual(key(noon), key(noon + 86_400)); XCTAssertNotEqual(key(noon), key(noon, [], 180))
        XCTAssertNotEqual(key(noon, [here, here]), key(noon + 3_600, [here, here]), "two outings from one door on one day")
    }

    func testPhotosFromTheAirAreAskedForOnlyWhereThereAreAny() {
        func covers(_ lat: Double, _ lon: Double) -> Bool { Aerial.covers(.init(latitude: lat, longitude: lon)) }
        XCTAssertTrue(covers(37.86, -119.54), "Yosemite"); XCTAssertTrue(covers(63.07, -151), "Denali"); XCTAssertTrue(covers(21.26, -157.8), "Oahu"); XCTAssertTrue(covers(18.3, -65.78), "El Yunque")
        XCTAssertFalse(covers(50.8697, -115.651), "Mount Assiniboine, the first screen"); XCTAssertFalse(covers(49.4, -123.2), "Vancouver"); XCTAssertFalse(covers(46.54, 7.96), "Switzerland"); XCTAssertFalse(covers(-33.86, 151.2), "Sydney")
    }

    /// In LandTests: a way is never a mirror image in Arabic, Hebrew or Urdu.
    @MainActor func testAWayIsNotMirrored() { XCTAssertEqual(RouteShape(way: []).layoutDirectionBehavior, .fixed) }
}
