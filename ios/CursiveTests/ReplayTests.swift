import simd
import XCTest
@testable import Cursive

/// Moving through a finished outing: time along the way, the camera's path, the sun of each place. Invented places.
@MainActor final class ReplayTests: XCTestCase {
    /// 1 m/s for an hour with a rest of 40 minutes in the middle, a sample every 10 seconds.
    nonisolated static func run(rest: Double = 2400, seconds: Double = 3600) -> Run {
        var r = Run(start: Date(timeIntervalSince1970: 1_797_777_000), mode: "hike", name: "Fake", target: nil, samples: [])
        for t in stride(from: 0.0, through: seconds, by: 10) {
            r.samples.append(Sample(t: t, d: t, climb: nil, height: 100 + t / 20, point: Point(lat: 37.9, lon: -122.6).moved(east: t * 0.8, north: 300 * sin(t / 600)), at: t > seconds / 2 ? t + rest : t))
        }
        return r
    }
    nonisolated static func replay(_ r: Run = run()) -> Replay { Replay(r, way: r.way(300), unit: 1000) }
    /// Low hills under any way.
    nonisolated static func ground(_ x: Float, _ z: Float) -> Float { 2 * sin(x / 9) + 1.5 * cos(z / 7) }
    nonisolated static func on(_ p: [SIMD2<Float>]) -> [SIMD3<Float>] { p.map { [$0.x, ground($0.x, $0.y), $0.y] } }
    /// In grains, about 55 long as every outing is: a hook, a way out and back along the same line, a loop, and one that
    /// stands still in the middle.
    nonisolated static let ways: [String: [SIMD3<Float>]] = [
        "hook": on((0..<300).map { let k = Float($0) / 299; return [-20 + 42 * k, 14 * sin(k * 5)] }),
        "back": on((0..<300).map { let k = abs(Float($0) / 299 * 2 - 1); return [30 * k, 9 * sin(k * 3)] }),
        "loop": on((0..<300).map { let a = Float($0) / 299 * 2 * .pi; return [18 * cos(a), 14 * sin(a)] }),
        "still": on((0..<300).map { let k = Float(min($0, 100) + max(0, $0 - 200)) / 199; return [40 * k, 0] }),
    ]
    nonisolated static func flight(_ name: String = "hook", aspect: Float = 1.15) -> LandFlight {
        var f = LandFlight(replay())
        f.frame(aspect: aspect, room: .init(y: 0.34...0.74))
        f.lay(ways[name]!, place: ways[name]!.last!, ground: ground)
        return f
    }

    /// Until nothing moves; the number of pictures that took.
    @discardableResult nonisolated static func settle(_ f: inout LandFlight) -> Int {
        for k in 0..<900 { if !f.step(1 / 60) { return k } }
        XCTFail("still moving after 15 seconds"); return 900
    }

    func testTimeAlongTheWay() {
        let r = Self.replay()
        XCTAssertEqual(r.points.count, 300); XCTAssertEqual(r.last, 299)
        XCTAssertEqual(r.value(r.metres, at: 0), 0); XCTAssertEqual(r.value(r.metres, at: 299), 3600); XCTAssertEqual(r.value(r.wall, at: 299), 6000, "the clock on the wall counts the rest")
        for (a, b) in zip(0..<299, 1..<300) { XCTAssertGreaterThan(r.value(r.wall, at: Double(b)), r.value(r.wall, at: Double(a))) }
        XCTAssertEqual(r.value(r.metres, at: 10.5), (r.metres[10] + r.metres[11]) / 2, accuracy: 0.001)
        XCTAssertEqual(r.value(r.metres, at: -4), 0); XCTAssertEqual(r.value(r.metres, at: 900), 3600)
        XCTAssertEqual(r.splits.count, 3, "the end of the last stretch is the end of the outing")
        for (k, i) in r.splits.enumerated() { XCTAssertEqual(r.metres[i], Double(k + 1) * 1000, accuracy: 15) }
    }

    func testOneTickForEachSplitAndPhoto() {
        var r = Self.replay(); r.photos = [50]
        let a = r.splits[0]
        XCTAssertTrue(r.passes(from: a - 1, to: a)); XCTAssertFalse(r.passes(from: a, to: a + 1), "felt on arriving, not again on leaving")
        XCTAssertTrue(r.passes(from: a + 1, to: a)); XCTAssertFalse(r.passes(from: a, to: a - 1))
        XCTAssertTrue(r.passes(from: 49, to: 50)); XCTAssertFalse(r.passes(from: 51, to: 60)); XCTAssertTrue(r.passes(from: 0, to: 299))
        XCTAssertEqual((0..<299).count { r.passes(from: $0, to: $0 + 1) }, 4)
    }

    /// Along any way the camera turns and rises gently, and looks the way the way goes.
    func testTheCameraTurnsGently() {
        for (name, way) in Self.ways {
            let path = CameraWay(way, ground: Self.ground)
            var before = path.at(0), most: Float = 0
            for k in 1...2990 {
                let now = path.at(Double(k) / 10)
                most = max(most, abs(now.yaw - before.yaw), abs(now.pitch - before.pitch)); before = now
            }
            print("\(name): at most \(most) rad in a tenth of a step, from \(path.yaw.first!) to \(path.yaw.last!)")
            XCTAssertLessThan(most, 0.02, name)
            XCTAssertTrue(path.pitch.allSatisfy { $0 >= LandCamera.tilt - 0.001 && $0 <= 1.06 }, name)
        }
        // Behind: on a straight way the way ahead is up the view, not down it.
        let straight = Self.on((0..<300).map { [Float($0) / 6, 0] }), yaw = CameraWay(straight, ground: { _, _ in 0 }).at(150).yaw
        let c = LandCamera(target: straight[150], distance: 80, yaw: yaw), a = c.project(straight[150], aspect: 1)!, b = c.project(straight[220], aspect: 1)!
        XCTAssertLessThan(b.y, a.y - 0.03)
        // One place, or none that differ: no turn, no crash.
        XCTAssertTrue(CameraWay([[1, 0, 1], [1, 0, 1]], ground: { _, _ in 0 }).at(1).yaw.isFinite)
    }

    /// Whatever is asked and whenever, the picture never jumps: slides, a leap to the other end, a change of mind halfway.
    func testNothingJumps() {
        for name in Self.ways.keys {
            var f = Self.flight(name), before = f.camera!, k = 0
            func run(_ frames: Int, _ note: String) {
                for _ in 0..<frames {
                    _ = f.step(1 / 120); k += 1
                    let now = f.camera!
                    XCTAssertLessThan(simd_distance(now.position, before.position), 6, "\(name) \(note) \(k)")
                    XCTAssertLessThan(abs(now.yaw - before.yaw), 0.09, "\(name) \(note) \(k)")
                    let m = now.project(f.ground(f.s.x), aspect: f.aspect)!
                    XCTAssertTrue(m.x > 0.05 && m.x < 0.95 && m.y > 0.12 && m.y < 0.9, "\(name) \(note) \(k): the marker is at \(m)")
                    before = now
                }
            }
            for s in stride(from: 299.0, through: 90, by: -3) { f.go(to: s); run(1, "slide") }
            f.go(to: 5); run(20, "leap"); f.go(to: 250); run(20, "change of mind"); f.go(to: 299); run(600, "home")
            XCTAssertFalse(f.step(1 / 120), "\(name): still moving after five seconds")
        }
    }

    /// The far end is exactly the view the page opened with.
    func testTheFarEndIsTheWholeViewAgain() {
        var f = Self.flight(); let whole = f.camera!
        XCTAssertFalse(f.step(1 / 60), "at rest from the start")
        f.go(to: 100); Self.settle(&f)
        XCTAssertLessThan(f.camera!.distance, whole.distance * 0.7, "nearer on the way")
        let there = f.camera!; XCTAssertFalse(f.step(1)); XCTAssertLessThan(simd_distance(f.camera!.position, there.position), 0.02, "letting go keeps the place")
        f.go(to: 299); Self.settle(&f)
        XCTAssertLessThan(simd_distance(f.camera!.position, whole.position), 0.05); XCTAssertEqual(f.camera!.yaw, whole.yaw, accuracy: 0.001)
        for p in Self.ways["hook"]! { let q = f.camera!.project(p, aspect: f.aspect)!; XCTAssertTrue(q.x > 0.05 && q.x < 0.93 && q.y > 0.3 && q.y < 0.78, "\(q)") }
    }

    /// A finger resting on the line, however the land turns under it, keeps its place: nothing runs away.
    func testAFingerThatRestsStays() {
        let size = CGSize(width: 402, height: 350)
        for name in Self.ways.keys {
            var f = Self.flight(name, aspect: Float(size.width / size.height))
            let finger = f.way.map({ f.camera!.on($0, size) })[140]!
            for k in 0..<400 {
                let line = f.way.map { f.camera!.on($0, size) }
                // The finger trembles, so the page asks again and again.
                let p = CGPoint(x: finger.x + (k % 2 == 0 ? 0.3 : -0.3), y: finger.y)
                if let s = LandTouch.place(p, on: line, from: f.goal) { f.trace(to: s) }
                _ = f.step(1 / 60)
                if k == 30 { let m = f.camera!.on(f.ground(f.s.x), size)!; XCTAssertLessThan(hypot(m.x - finger.x, m.y - finger.y), 12, "\(name): the marker is under the finger") }
            }
            if name != "back" { XCTAssertEqual(f.goal, 140, accuracy: name == "still" ? 61 : 8, name) }
        }
    }

    /// The sun of each place is the sun of the time there, and a rest does not throw it across the sky.
    func testTheSunOfEachPlace() {
        let r = Self.replay(); var f = LandFlight(r)
        for s in [0.0, 80, 149, 220] {
            f.go(to: s); Self.settle(&f)
            XCTAssertEqual(f.light.timeIntervalSince(r.start), r.value(r.wall, at: s), accuracy: 3)
            let a = Sun.position(at: f.light, lat: 37.9, lon: -122.6), b = Sun.position(at: r.date(r.value(r.wall, at: s)), lat: 37.9, lon: -122.6)
            XCTAssertEqual(a.altitude, b.altitude, accuracy: 0.05); XCTAssertEqual(a.azimuth, b.azimuth, accuracy: 0.05)
        }
        // Across the rest: 40 minutes are one step of the way.
        f.go(to: 145); Self.settle(&f)
        var before = f.hour.x, most = 0.0; f.go(to: 155)
        while f.step(1 / 60) { most = max(most, abs(f.hour.x - before)); before = f.hour.x }
        XCTAssertLessThan(most, 260, "the light jumps")
    }

    /// Twelve seconds for a stroll and for a day, with a rest at each photo; it never goes back, and starts from anywhere.
    func testTwelveSeconds() {
        for (name, r, photos) in [("hour", Self.run(), [75, 150, 225]), ("day", Self.run(rest: 7200, seconds: 43_200), []), ("many", Self.run(), Array(stride(from: 1, to: 299, by: 5)))] {
            var replay = Self.replay(r); replay.photos = photos
            let reel = Reel(replay); var before = 0.0, still = 0
            for k in 0...1200 {
                let s = reel.place(Double(k) / 100)
                XCTAssertGreaterThanOrEqual(s, before - 1e-9, name); XCTAssertLessThan(s - before, 3, "\(name): a jump at \(k)")
                if k > 0, s == before { still += 1 }
                before = s
            }
            XCTAssertEqual(before, 299, accuracy: 0.01, name)
            if photos.count == 3 { XCTAssertEqual(still, 270, accuracy: 12) } else if photos.isEmpty { XCTAssertEqual(still, 0) } else { XCTAssertLessThan(still, 380, "sixty photos do not make it a slide show") }
            for s in [0.0, 40, 149.5, 298] { XCTAssertEqual(reel.place(reel.clock(s)), s, accuracy: 0.05, name) }

            var f = LandFlight(replay); f.frame(aspect: 1.15, room: .init(y: 0.34...0.74)); f.lay(Self.ways["hook"]!, place: Self.ways["hook"]!.last!, ground: Self.ground)
            f.play(); var time = 0.0; while f.clock != nil, time < 30 { _ = f.step(1 / 60); time += 1 / 60 }
            print("\(name) plays in \(time) s")
            XCTAssertEqual(time, 12, accuracy: 1.2, name); XCTAssertTrue(f.whole); Self.settle(&f); XCTAssertEqual(f.s.x, 299)
        }
    }

    /// A touch takes over at once and keeps the place; play goes on from there.
    func testATouchEndsThePlayingNotTheReplay() {
        let touches: [(inout LandFlight) -> Void] = [{ $0.grab() }, { $0.go(to: 60) }, { $0.trace(to: 60) }, { $0.grab(); $0.turn(by: 0.1, tilt: 0) }]
        for touch in touches {
            var f = Self.flight(); f.play(); for _ in 0..<300 { _ = f.step(1 / 60) }
            let s = f.s.x; XCTAssertTrue(s > 20 && s < 280)
            touch(&f); XCTAssertNil(f.clock); let goal = f.goal; f.lift(); Self.settle(&f)
            XCTAssertEqual(f.goal, goal); XCTAssertFalse(f.whole)
            f.play(); _ = f.step(1 / 60); XCTAssertEqual(f.goal, goal, accuracy: 2, "goes on from here")
        }
        var f = Self.flight(); f.still = true; f.play(); XCTAssertNil(f.clock, "nothing plays with Reduce Motion")
    }

    /// Finer ground that comes later is slid under the way: no jump, and the same view.
    func testFinerGroundComesInGently() {
        for place in [299.0, 120] {
            var f = Self.flight(); f.go(to: place); Self.settle(&f)
            let was = f.camera!, way = Self.ways["hook"]!, better = way.map { $0 + [0, 0.8, 0] }
            f.lay(better, place: better.last!) { Self.ground($0, $1) + 0.8 }
            XCTAssertEqual(f.camera, was); XCTAssertEqual(f.way, way)
            var before = was.position, line = f.way[60]
            while f.step(1 / 60) {
                XCTAssertLessThan(simd_distance(f.camera!.position, before), 0.4); XCTAssertLessThan(simd_distance(f.way[60], line), 0.1)
                before = f.camera!.position; line = f.way[60]
            }
            XCTAssertEqual(f.way, better); XCTAssertEqual(f.goal, place)
        }
    }

    /// Reduce Motion: the place and its light at once, and the camera does not move.
    func testReduceMotion() {
        var f = Self.flight(); let c = f.camera!
        f.still = true; f.go(to: 40)
        XCTAssertFalse(f.step(0)); XCTAssertEqual(f.s.x, 40)
        XCTAssertLessThan(simd_distance(f.camera!.position, c.position), 0.05); XCTAssertEqual(f.camera!.yaw, c.yaw, accuracy: 0.0001)
        f.trace(to: 80); _ = f.step(0); XCTAssertLessThan(simd_distance(f.camera!.position, c.position), 0.05)
    }

    /// A finger beside the line turns the land, on it or on the marker it draws. Nearness is all that decides.
    func testWhichGestureWins() {
        let line: [CGPoint?] = (0...10).map { CGPoint(x: 40 + 30 * $0, y: 200) } + [nil, nil]
        XCTAssertTrue(LandTouch.onLine(CGPoint(x: 100, y: 215), line, at: 9)); XCTAssertFalse(LandTouch.onLine(CGPoint(x: 100, y: 240), line, at: 9))
        XCTAssertTrue(LandTouch.onLine(CGPoint(x: 310, y: 140), line, at: 9), "the marker stands above the line")
        XCTAssertFalse(LandTouch.onLine(CGPoint(x: 100, y: 140), line, at: 9))
        XCTAssertFalse(LandTouch.onLine(.zero, [], at: 0))
        XCTAssertEqual(try XCTUnwrap(LandTouch.place(CGPoint(x: 115, y: 190), on: line, from: 2)), 2.5, accuracy: 0.001)
        // There and back on one line: the finger stays on the leg it is on.
        let back: [CGPoint?] = (0...20).map { CGPoint(x: 40 + 30 * Double($0 > 10 ? 20 - $0 : $0), y: 200) }
        XCTAssertLessThan(try XCTUnwrap(LandTouch.place(CGPoint(x: 130, y: 200), on: back, from: 4)), 10)
        XCTAssertGreaterThan(try XCTUnwrap(LandTouch.place(CGPoint(x: 130, y: 200), on: back, from: 16)), 10)
    }

    /// Turned, let go with speed, stopped by a hand; pinched to its limits; reset. Whole and on the way.
    func testHoldingTheLand() {
        for place in [299.0, 120] {
            var f = Self.flight(); f.go(to: place); Self.settle(&f)
            let rest = f.camera!
            for _ in 0..<30 { f.turn(by: 0.02, tilt: 0.005); _ = f.step(1 / 60) }
            f.leave(turning: 1.2); let left = f.camera!.yaw
            XCTAssertGreaterThan(left - rest.yaw, 0.4); XCTAssertGreaterThan(f.camera!.pitch, rest.pitch)
            for _ in 0..<20 { _ = f.step(1 / 60) }
            XCTAssertGreaterThan(f.camera!.yaw, left + 0.1, "no momentum")
            f.grab(); f.leave(); let caught = f.camera!.yaw
            let k = Self.settle(&f)
            XCTAssertLessThan(k, 60); XCTAssertEqual(f.camera!.yaw, caught, accuracy: 0.12, "a hand stops it")
            XCTAssertEqual(f.goal, place, "turning the land does not move through the outing")
            // Beyond the limits it gives way, and comes back when let go.
            f.pinch(to: 0.01); Self.settle(&f); let nearest = f.camera!.distance
            f.leave(); Self.settle(&f)
            XCTAssertGreaterThan(f.camera!.distance, nearest); XCTAssertEqual(f.held.reach, LandFlight.reaches.lowerBound)
            f.pinch(to: 9); f.leave(); Self.settle(&f); XCTAssertEqual(f.held.reach, LandFlight.reaches.upperBound)
            f.reset(); Self.settle(&f)
            let whole = Self.flight().camera!
            XCTAssertLessThan(simd_distance(f.camera!.position, whole.position), 0.1); XCTAssertEqual(f.goal, place, "the marker stays")
            // Half a turn too many comes back the short way.
            f.turn(by: 9, tilt: 0); Self.settle(&f); let far = f.camera!.yaw
            f.reset(); Self.settle(&f); XCTAssertLessThan(abs(f.camera!.yaw - far), .pi + 0.01)
        }
    }

    /// Without land the marker still moves.
    func testWithoutLand() {
        var f = LandFlight(Self.replay()); f.go(to: 20); Self.settle(&f)
        XCTAssertNil(f.camera); XCTAssertEqual(f.s.x, 20)
    }

    /// The page's window and the whole screen show one picture: opening moves no more than a finger's width at a time, the
    /// way is on the screen at every moment, and closing gives back exactly the view there was.
    func testOpeningToTheWholeScreen() {
        let part: Float = 0.42, room = LandCamera.Room(y: 0.34...0.74), full = LandCamera.Room(y: 0.36...0.62)
        for place in [299.0, 120, 0] {
            var f = LandFlight(Self.replay()); f.frame(aspect: 1.1, room: room, full: full, part: part); f.lay(Self.ways["hook"]!, place: Self.ways["hook"]!.last!, ground: Self.ground)
            f.go(to: place); Self.settle(&f); let was = f.camera!, at = { (f: LandFlight) in f.camera!.on(f.ground(f.s.x), CGSize(width: 440, height: 400))! }
            for opens in [true, false] {
                if opens { f.enter(); f.pinch(to: 0.9) } else { f.leave(); f.close() }
                var before = at(f)
                while f.step(1 / 60) { let now = at(f); XCTAssertLessThan(hypot(now.x - before.x, now.y - before.y), 40, "\(place)"); XCTAssertTrue(now.x > 0 && now.x < 440 && now.y > 40 && now.y < 800, "\(now)"); before = now }
                XCTAssertEqual(f.open.x, opens ? 1 : 0); XCTAssertEqual(f.goal, place)
            }
            XCTAssertLessThan(simd_distance(f.camera!.position, was.position), 0.1); XCTAssertEqual(f.camera!.yaw, was.yaw, accuracy: 0.001)
        }
        XCTAssertTrue(LandTouch.closes(CGPoint(x: 100, y: 1500))); XCTAssertFalse(LandTouch.closes(CGPoint(x: 0, y: 300)), "a tilt"); XCTAssertFalse(LandTouch.closes(CGPoint(x: 1400, y: 1500))); XCTAssertFalse(LandTouch.closes(CGPoint(x: 0, y: -1500)))
    }

    /// The first picture has the whole way ahead in it, to the summit, with room for the sky; then it comes down.
    func testItBeginsWithTheHorizon() {
        for name in ["hook", "loop", "still"] {
            var f = Self.flight(name); f.go(to: 0); Self.settle(&f)
            for p in f.way { let q = f.camera!.project(p, aspect: f.aspect)!; XCTAssertTrue(q.x > 0.03 && q.x < 0.97 && q.y > 0.4 && q.y < 0.85, "\(name) \(q)") }
            let high = f.camera!.distance; f.go(to: 80); Self.settle(&f); XCTAssertLessThan(f.camera!.distance, high * 0.8, name)
        }
    }

    /// No photo ever touches the marker, wherever the marker is and however short the view; the one it is at rises.
    func testPhotosStayOffTheMarker() {
        let runs = Self.ways.keys.flatMap { n in [CGSize(width: 440, height: 400), CGSize(width: 375, height: 240)].flatMap { [(n, $0, true), (n, $0, false)] } }
        // Side by side: the runs share nothing, and one after another they took six minutes.
        DispatchQueue.concurrentPerform(iterations: runs.count) { run in
            let (name, size, whole) = runs[run]
            var f = Self.flight(name, aspect: Float(size.width / size.height)), most: CGFloat = 0
            let pins = [70, 150, 158, 230].map { (index: $0, image: UIImage?.none) }
            var before: [Int: ReplayLine.Shown] = [:]
            for k in 0...2990 {
                let s = Double(k) / 10
                if !whole, k % 10 == 0 { f.go(to: s); Self.settle(&f) }
                let line = ReplayLine(points: f.way.map { f.camera!.on($0, size) }, top: nil, s: s, pins: pins, clear: 54...(size.height - 40))
                guard let marker = line.marker else { continue }
                for shown in line.photos(size) {
                    if shown.seen > 0.01 { XCTAssertFalse(shown.box.intersects(marker), "\(name) \(size) at \(s): \(shown.box) on \(marker)"); XCTAssertGreaterThan(shown.box.minY, 48) }
                    most = max(most, shown.grown)
                    if whole, let b = before[shown.pin], min(b.seen, shown.seen) > 0.3 { XCTAssertLessThan(hypot(b.box.midX - shown.box.midX, b.box.midY - shown.box.midY), 14, "\(name) at \(s): it jumps") }
                    before[shown.pin] = shown
                }
            }
            XCTAssertGreaterThan(most, 0.95, "\(name): none rises")
        }
    }

    func testTheClockIsReadable() {
        for a in stride(from: 0.0, through: 1, by: 0.05) { for now in [true, false] {
            let white = LandMover.light(over: a, a, now: now), contrast = white ? 1.05 / (a + 0.05) : (a + 0.05) / 0.05
            XCTAssertGreaterThan(contrast, 4, "\(a)")
        } }
        XCTAssertTrue(LandMover.light(over: 0.05, 0.08, now: false)); XCTAssertFalse(LandMover.light(over: 0.6, 0.5, now: true))
    }

    // In ReplayTests
    /// The line of a long ride stays on its road: a place about every 25 metres, and never more than the map draws easily.
    func testALongWayKeepsItsBends() {
        XCTAssertEqual(Self.run().way().count, 300); XCTAssertEqual(Self.run(rest: 0, seconds: 43_200).way().count, 1_500)
        XCTAssertEqual(Self.run(rest: 0, seconds: 20_000).way().count, 800)
    }

    // In ReplayTests
    /// A film with its ends left out moves from its first picture on, as fast as the person went.
    func testWithoutItsEndsItMovesAtOnce() {
        let run = Self.run(rest: 0, seconds: 1_000), way = run.way().filter { (200...800).contains(run.samples[$0].d) }, r = Replay(run, way: way, unit: 1000), reel = Reel(r, seconds: 10)
        XCTAssertEqual(r.gone(0), 0); XCTAssertEqual(r.gone(r.last), 1); XCTAssertEqual(r.place(0), 0); XCTAssertEqual(r.place(1), r.last)
        for t in [0.5, 2.5, 5, 9] { XCTAssertEqual(reel.place(t), r.last * t / 10, accuracy: 0.01) }
    }
}
