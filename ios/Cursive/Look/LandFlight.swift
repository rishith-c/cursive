import simd
import Foundation

/// The side and the height the land is looked at from, all along a way: behind it, turning gently with it.
struct CameraWay {
    /// Even steps along the way, in length.
    static let steps = 200
    /// The most it turns between two steps: half a turn takes a quarter of the way.
    static let gentle: Float = 0.065
    /// Behind and a little to the side, so the way ahead is a line on the view and not a point.
    static let aside: Float = 0.6
    private let along: [Float]
    let yaw: [Float], pitch: [Float]

    /// `ground` is the height of the land at an x and a z.
    init(_ p: [SIMD3<Float>], ground: (Float, Float) -> Float) {
        var d: [Float] = [0]
        for (a, b) in zip(p, p.dropFirst()) { d.append(d.last! + simd_distance(SIMD2(a.x, a.z), SIMD2(b.x, b.z))) }
        let all = d.last!, n = Self.steps
        guard p.count > 1, all > 0.01 else { along = p.map { _ in 0 }; yaw = Array(repeating: 0, count: n + 1); pitch = Array(repeating: LandCamera.tilt, count: n + 1); return }
        along = d.map { $0 / all }
        func place(_ x: Float) -> SIMD3<Float> {
            let x = min(max(x, 0), all), i = min(max(1, d.firstIndex { $0 >= x } ?? p.count - 1), p.count - 1)
            return simd_mix(p[i - 1], p[i], SIMD3(repeating: d[i] > d[i - 1] ? (x - d[i - 1]) / (d[i] - d[i - 1]) : 1))
        }
        // The heading over a tenth of the way on both sides. Where the way turns back on itself that says nothing, and the
        // headings on both sides are joined.
        let reach = all * 0.1
        var heading: [Float?] = (0...n).map { i in
            let x = all * Float(i) / Float(n), a = place(x - reach), b = place(x + reach), v = SIMD2(b.x - a.x, b.z - a.z)
            return simd_length(v) > reach * 0.35 ? atan2(-v.x, -v.y) : nil
        }
        var before: Float?
        for i in heading.indices { if let h = heading[i] { let u = before.map { Self.near(h, $0) } ?? h; heading[i] = u; before = u } }
        let known = heading.indices.filter { heading[$0] != nil }
        var y = heading.indices.map { i -> Float in
            if let h = heading[i] { return h }
            guard let a = known.last(where: { $0 < i }) else { return known.first.map { heading[$0]! } ?? 0 }
            guard let b = known.first(where: { $0 > i }) else { return heading[a]! }
            return heading[a]! + (heading[b]! - heading[a]!) * Float(i - a) / Float(b - a)
        }
        var wide: Float = 9
        repeat { y = Self.soft(y, wide); wide *= 1.2 } while zip(y, y.dropFirst()).contains { abs($0 - $1) > Self.gentle } && wide < 400
        yaw = y.map { $0 + Self.aside }
        // High enough to look over whatever stands between.
        let high = (0...n).map { i -> Float in
            let o = place(all * Float(i) / Float(n)), back = SIMD2(sin(y[i] + Self.aside), cos(y[i] + Self.aside))
            let over = stride(from: Float(2), through: 70, by: 1.5).map { r in atan((ground(o.x + back.x * r, o.z + back.y * r) - o.y) / r) }.max() ?? 0
            return min(1.05, max(LandCamera.tilt, over + 0.12))
        }
        let top = high.indices.map { i in high[max(0, i - 8)...min(n, i + 8)].max()! }
        pitch = Self.soft(top, 6)
    }

    /// The same angle, by whole turns the nearest to another.
    static func near(_ a: Float, _ b: Float) -> Float { a + ((b - a) / (2 * .pi)).rounded() * 2 * .pi }
    private static func soft(_ v: [Float], _ wide: Float) -> [Float] {
        let r = Int((wide * 2.5).rounded(.up)), k = (0...r).map { exp(-Float($0 * $0) / 2 / wide / wide) }
        return v.indices.map { i in
            var sum: Float = 0, all: Float = 0
            for j in max(0, i - r)...min(v.count - 1, i + r) { let w = k[abs(j - i)]; sum += v[j] * w; all += w }
            return sum / all
        }
    }
    /// At a place between the points of the way.
    func at(_ s: Double) -> (yaw: Float, pitch: Float) {
        guard !along.isEmpty else { return (yaw[0], pitch[0]) }
        let i = min(max(0, Int(s)), along.count - 1), j = min(i + 1, along.count - 1)
        let x = (along[i] + (along[j] - along[i]) * Float(s - Double(i))) * Float(Self.steps), a = min(max(0, Int(x)), Self.steps - 1), f = min(1, x - Float(a))
        return (yaw[a] + (yaw[a + 1] - yaw[a]) * f, pitch[a] + (pitch[a + 1] - pitch[a]) * f)
    }
}

/// Everything that moves while an outing is replayed: the marker, the hour and the camera. No clock and no screen in it:
/// `step` moves it on by a moment, so a finger, the play button, a film and a test all move the same thing.
struct LandFlight {
    var replay: Replay
    /// The way on the ground, in the camera's space. Empty: no land, then only the marker moves.
    private(set) var way: [SIMD3<Float>] = []
    private var path: CameraWay?, seen: [SIMD3<Float>] = [], side = 0.0
    private(set) var aspect: Float = 1
    /// Where the way is kept on the page's window, and where on the whole screen, counted in the same windows.
    private var room = LandCamera.Room(), full = LandCamera.Room()
    /// The page's window as a part of the screen. The screen shows the same picture, with more of it below.
    private(set) var part: Float = 1
    /// On the whole screen: wanted, and how far it is open.
    private(set) var opened = false
    private(set) var open = Glide(0)

    /// Where the marker is wanted.
    private(set) var goal: Double
    /// Looked at whole, not from behind the marker.
    private(set) var whole = true
    /// A finger is on the line: the land stays under it and only turns.
    private(set) var traced = false
    /// How the person holds the land: turned, tilted, and its distance as a part of the usual one.
    private(set) var held = Hold()
    struct Hold: Equatable { var turn = 0.0, tilt = 0.0, reach = 1.0 }
    /// How fast it was turning when the hand left.
    private var spin = 0.0
    /// The camera answers the hand at once, not in its own time.
    private var close = false
    /// It plays by itself: the second it is at. Any touch ends that, and the place stays.
    private(set) var clock: Double?
    private var reel: Reel?
    /// Reduce Motion: nothing glides, the land is always looked at whole.
    var still = false

    /// The marker, and the seconds since Start whose light is shown.
    private(set) var s: Glide, hour: Glide
    /// The camera: a place on the ground, where on the view that is, how far away, from which side and how high.
    private var focus = [Glide(0), Glide(0), Glide(0)], across = Glide(0.5), down = Glide(0.5), depth = Glide(0), yaw = Glide(0), pitch = Glide(Double(LandCamera.tilt))
    private var placed = false
    private var risen: (from: [SIMD3<Float>], to: [SIMD3<Float>], part: Float)?

    /// How near the camera follows, of the distance that shows the whole way.
    static let near: Float = 0.54
    /// The most it turns by itself, in radians a second.
    static let fastest = 2.2
    /// The part of the way over which the camera comes down from the view of the whole to the trail.
    static let descent = 0.18

    init(_ replay: Replay) {
        self.replay = replay; goal = replay.last
        s = Glide(goal); hour = Glide(replay.wall.last ?? 0)
    }

    // MARK: What it moves over

    mutating func lay(_ way: [SIMD3<Float>], place: SIMD3<Float>, ground: (Float, Float) -> Float) {
        path = CameraWay(way, ground: ground)
        seen = stride(from: 0, to: way.count, by: max(1, way.count / 60)).map { way[$0] } + [way[way.count - 1], place]
        let far = seen.max { simd_distance($0, way[0]) < simd_distance($1, way[0]) }!
        side = Double(LandCamera.yaw(from: way[0], to: far))
        // Better ground under the same way: it is moved there gently, and the view stays.
        if placed, way.count == self.way.count { risen = (self.way, way, 0); return }
        self.way = way; risen = nil; placed = false
        yaw.set(side); settle()
    }
    /// `full` is the room on the whole screen, as parts of it.
    mutating func frame(aspect: Float, room: LandCamera.Room, full: LandCamera.Room? = nil, part: Float = 1) {
        let f = full.map { LandCamera.Room(x: $0.x, y: $0.y.lowerBound / part...$0.y.upperBound / part) } ?? room
        guard aspect != self.aspect || room != self.room || f != self.full || !placed else { return }
        self.aspect = aspect; self.room = room; self.full = f; self.part = part; settle()
    }
    /// The room at this moment. `start`: lower, for the beginning of the way, with the summit and the sky over it.
    private func now(start: Bool = false) -> LandCamera.Room {
        func mix(_ a: Float, _ b: Float) -> Float { a + (b - a) * Float(open.x) }
        let one = mix(1, 1 / part), low = mix(room.y.lowerBound, full.y.lowerBound) + (start ? 0.16 * one : 0), high = mix(room.y.upperBound, full.y.upperBound) + (start ? 0.04 * one : 0)
        return .init(x: mix(room.x.lowerBound, full.x.lowerBound)...mix(room.x.upperBound, full.x.upperBound), y: low...max(low, high))
    }
    /// The first picture is simply there; it does not fly in.
    private mutating func settle() {
        guard !way.isEmpty else { return }
        placed = true; let r = still; still = true; _ = step(0); still = r
    }

    // MARK: What the person does

    /// Goes to a place; the far end is the whole view again.
    mutating func go(to place: Double) { pause(); aim(place) }
    /// The same for a film, picture by picture.
    mutating func aim(_ place: Double) {
        goal = min(max(place, 0), replay.last); whole = goal >= replay.last; release()
    }
    /// The finger is on the line: the place under it, with the land where it is.
    mutating func trace(to place: Double) {
        let c = camera
        goal = min(max(place, 0), replay.last); whole = false; traced = true; pause(); release()
        guard let c, !still else { return }
        hold(ground(goal), as: c)
    }
    mutating func lift() { traced = false; whole = goal >= replay.last }

    /// The land takes the whole screen, and gives it back. Closed, it is held no more and plays no more; the place stays.
    mutating func enter() { opened = true }
    mutating func close(at once: Bool = false) { opened = false; pause(); held = Hold(); spin = 0; close = false; if once { open.set(0) } }

    /// The way is followed again from behind; how near the person likes to be stays.
    private mutating func release() { held.turn = 0; held.tilt = 0; spin = 0; close = false }

    /// A hand on the land stops it where it is.
    mutating func grab() { spin = 0; pause() }
    mutating func turn(by x: Double, tilt y: Double) {
        close = true; held.turn += x
        held.tilt = min(max(held.tilt + y, Self.tilts.lowerBound), Self.tilts.upperBound)
    }
    /// Beyond the nearest and the farthest it gives way more and more slowly.
    mutating func pinch(to reach: Double) {
        close = true
        let a = Self.reaches.lowerBound, b = Self.reaches.upperBound
        held.reach = reach < a ? a * pow(reach / a, 0.3) : reach > b ? b * pow(reach / b, 0.3) : reach
    }
    /// Let go while turning this fast, in radians a second.
    mutating func leave(turning v: Double = 0) {
        spin = still ? 0 : min(max(v, -6), 6)
        held.reach = min(max(held.reach, Self.reaches.lowerBound), Self.reaches.upperBound)
    }
    /// Plays on from the marker, or from the start when it is at the end.
    mutating func play() {
        guard !still, replay.last > 0 else { return }
        let r = Reel(replay), from = goal >= replay.last ? 0 : goal
        reel = r; aim(from); clock = from == 0 ? 0 : r.clock(from)
    }
    mutating func pause() { clock = nil }

    /// At the beginning, behind the marker, at rest: where a film begins.
    mutating func start() {
        aim(0); s.set(0); hour.set(replay.wall.first ?? 0)
        for _ in 0..<900 where !step(1 / 30) { return }
    }

    /// The whole way again, as the page opened; the marker stays where it is.
    mutating func reset() { whole = true; held = Hold(); spin = 0; close = false }
    static let reaches = 0.4...1.5, tilts = -0.2...0.75

    /// Describes the camera from another place on the ground, without moving it.
    private mutating func hold(_ p: SIMD3<Float>, as c: LandCamera) {
        guard let q = c.project(p, aspect: aspect) else { return }
        for i in 0..<3 { focus[i].set(Double(p[i])) }
        across.set(Double(q.x)); down.set(Double(q.y)); depth.set(log(Double(simd_dot(p - c.position, c.forward))))
    }

    // MARK: What is seen

    func ground(_ s: Double) -> SIMD3<Float> {
        let i = min(max(0, Int(s)), way.count - 1), j = min(i + 1, way.count - 1)
        return simd_mix(way[i], way[j], SIMD3(repeating: Float(s - Double(i))))
    }
    var light: Date { replay.date(hour.x) }
    var camera: LandCamera? {
        guard placed else { return nil }
        return Self.camera(SIMD3(Float(focus[0].x), Float(focus[1].x), Float(focus[2].x)), across: Float(across.x), down: Float(down.x), depth: Float(exp(depth.x)), yaw: Float(yaw.x), pitch: Float(pitch.x), aspect: aspect)
    }
    /// The camera that shows a place on the ground at a place on the view.
    private static func camera(_ p: SIMD3<Float>, across: Float, down: Float, depth: Float, yaw: Float, pitch: Float, aspect: Float) -> LandCamera {
        var c = LandCamera(target: p, distance: depth, yaw: yaw, pitch: pitch)
        let half = tan(LandCamera.view / 2) * depth
        c.target -= c.right * ((across - 0.5) * 2 * half * aspect) + c.up * ((0.5 - down) * 2 * half)
        return c
    }
    private func all(yaw: Float, pitch: Float, start: Bool = false) -> LandCamera { LandCamera.fit(seen, yaw: yaw, pitch: pitch, aspect: aspect, room: now(start: start), nearest: 110) }

    /// The farthest of the way, as this camera sees it: behind it the haze begins.
    func edge(_ c: LandCamera) -> Float { seen.map { simd_dot($0, c.away) }.max() ?? 0 }

    /// The whole view, nearer or farther about the middle of its room.
    private func closer(_ c: LandCamera) -> LandCamera {
        guard held.reach != 1 else { return c }
        let room = now(), x = (room.x.lowerBound + room.x.upperBound) / 2, y = (room.y.lowerBound + room.y.upperBound) / 2, half = tan(LandCamera.view / 2) * c.distance, k = Float(held.reach)
        var c = c
        c.target += (c.right * ((x - 0.5) * 2 * half * aspect) + c.up * ((0.5 - y) * 2 * half)) * (1 - k); c.distance *= k
        return c
    }

    // MARK: A moment later

    /// Moves on by `dt` seconds. False once nothing moves any more.
    mutating func step(_ dt: Double) -> Bool {
        // It starts once the marker is back at the beginning.
        if let c = clock, let reel, abs(s.x - goal) < 8 || c > 0 {
            clock = c + dt
            if c + dt >= Reel.seconds { clock = nil; aim(replay.last) } else { aim(reel.place(c + dt)) }
        }
        if still { open.set(opened ? 1 : 0) } else { open.go(to: opened ? 1 : 0, in: 0.42, dt) }
        let opens = !open.rests(at: opened ? 1 : 0, within: 0.0008)
        if !opens { open.set(opened ? 1 : 0) }
        let light = replay.value(replay.wall, at: goal)
        if still {
            s.set(goal); hour.set(light)
        } else {
            // Close under a finger; a leap to the other end is a short flight.
            s.go(to: goal, in: 0.2 + 0.5 * min(1, abs(goal - s.x) / max(1, replay.last)), dt)
            // A long rest on the way is one step of the marker and an hour of the sun.
            hour.go(to: replay.value(replay.wall, at: s.x), in: 0.5, dt)
        }
        let there = clock == nil && s.rests(at: goal, within: 0.02) && hour.rests(at: light, within: 2)
        if there { s.set(goal); hour.set(light) }
        guard placed, let path else { return !there || opens }

        if spin != 0 {
            held.turn += spin * dt; spin *= exp(-3 * dt)
            if abs(spin) < 0.02 { spin = 0 }
        }
        if let r = risen {
            let part = still ? 1 : min(1, r.part + Float(dt / 0.35))
            way = part < 1 ? zip(r.from, r.to).map { simd_mix($0, $1, SIMD3(repeating: part * part * (3 - 2 * part))) } : r.to
            risen = part < 1 ? (r.from, r.to, part) : nil
        }
        let marker = ground(s.x), toward = path.at(s.x)
        let wide = whole || still
        let goalYaw = (wide ? Float(side) : toward.yaw) + Float(held.turn)
        let come = Float(min(1, s.x / max(1, replay.last) / Self.descent)), begins = wide ? 0 : 1 - come * come * (3 - 2 * come)
        // On the whole screen the way lies lower, where one looks down on it more: that is taken back.
        let goalPitch = min(1.35, max(0.3, (wide ? LandCamera.tilt : toward.pitch + (0.4 - toward.pitch) * begins) - 0.15 * Float(open.x)) + Float(held.tilt))
        // The short way round.
        let turn = Double(CameraWay.near(goalYaw, Float(yaw.x)))
        if still {
            let c = closer(all(yaw: goalYaw, pitch: goalPitch))
            yaw.set(Double(goalYaw)); pitch.set(Double(goalPitch)); hold(marker, as: c)
            return !there || risen != nil || opens
        }
        let slow = close ? 0.12 : traced ? 1.6 : 1.1
        let from = yaw.x
        yaw.go(to: turn, in: slow, dt)
        // Never faster than a head turns.
        if !close, abs(yaw.x - from) > Self.fastest * dt { yaw.v = yaw.x > from ? Self.fastest : -Self.fastest; yaw.x = from + yaw.v * dt }
        pitch.go(to: Double(goalPitch), in: slow, dt)
        var rests = spin == 0 && yaw.rests(at: turn, within: 0.0005) && pitch.rests(at: Double(goalPitch), within: 0.0005)
        if !traced {
            for i in 0..<3 { focus[i].go(to: Double(marker[i]), in: 0.6, dt) }
            let p = SIMD3(Float(focus[0].x), Float(focus[1].x), Float(focus[2].x)), full = closer(all(yaw: Float(yaw.x), pitch: Float(pitch.x)))
            let room = now()
            var x = Double(room.x.lowerBound + room.x.upperBound) / 2, y = Double(room.y.lowerBound + room.y.upperBound) / 2 + 0.03, d = log(Double(full.distance * Self.near))
            if wide, let q = full.project(p, aspect: aspect) { x = Double(q.x); y = Double(q.y); d = log(Double(simd_dot(p - full.position, full.forward))) }
            else if begins > 0 {
                // The beginning: the whole way ahead up to its summit and the sky, then down to the trail.
                let ahead = closer(all(yaw: Float(yaw.x), pitch: Float(pitch.x), start: true)), k = Double(begins)
                if let q = ahead.project(p, aspect: aspect) { x += (Double(q.x) - x) * k; y += (Double(q.y) - y) * k; d += (log(Double(simd_dot(p - ahead.position, ahead.forward))) - d) * k }
            }
            let glide = close ? 0.12 : 0.9
            across.go(to: x, in: glide, dt); down.go(to: y, in: glide, dt); depth.go(to: d, in: glide, dt)
            rests = rests && across.rests(at: x, within: 0.0002) && down.rests(at: y, within: 0.0002) && depth.rests(at: d, within: 0.0005) && (0..<3).allSatisfy { focus[$0].rests(at: Double(marker[$0]), within: 0.002) }
            if rests { across.set(x); down.set(y); depth.set(d); yaw.set(turn); pitch.set(Double(goalPitch)) }
            // Held near while looked at whole, the marker may be out of the view: that is what the person asked for.
            if !wide || held.reach >= 1 { follow(marker) }
        }
        return !(there && rests) || risen != nil || opens
    }

    /// However fast the marker goes, the camera keeps it on the view.
    private mutating func follow(_ marker: SIMD3<Float>) {
        guard let q = camera?.project(marker, aspect: aspect) else { return }
        across.x += Double(min(max(q.x, 0.08), 0.92) - q.x); down.x += Double(min(max(q.y, 0.2), 0.86 + (0.78 / part - 0.86) * Float(open.x)) - q.y)
    }
}
