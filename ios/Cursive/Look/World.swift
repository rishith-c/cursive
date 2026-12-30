import MapKit
import SwiftUI

/// Where the earth is looked at from: a place on it, how far away, from which side and how steeply.
struct Gaze: Equatable {
    /// Metres away; degrees clockwise from north; degrees up from straight down.
    var at: Point, far: Double, turn = 0.0, tilt = 0.0
    /// How wide Apple's camera sees, from the top of the view to its foot.
    static let angle = 30.0
    private static func rad(_ d: Double) -> Double { d * .pi / 180 }
    private static let half = tan(rad(angle / 2))
    private var half: Double { Self.half }
    /// `foot`: how much of the view lies under words. The map puts what it is told to look at in the middle of the rest, so it
    /// is told a place that much further away: then this place is in the middle of the whole view.
    /// `over`: how many metres the ground there is higher than the map takes it for. It is told a place further along the line
    /// of sight by just that much, and shows this one.
    @MainActor func camera(foot: Double = 0, over up: Double = 0) -> MKMapCamera {
        let s = half * foot, t = Self.rad(tilt), g = moved(right: 0, away: (foot > 0 ? far * s / max(0.1, cos(t) - s * sin(t)) : 0) + up * tan(t))
        return MKMapCamera(lookingAtCenter: g.at.coordinate, fromDistance: max(far * 0.1, far + up / max(0.2, cos(t))), pitch: CGFloat(tilt), heading: turn)
    }
    /// How many metres higher than the map takes it for a place is that is drawn so many points above the middle of the view.
    func rise(_ points: Double, tall: Double) -> Double {
        let t = Self.rad(tilt), below = tall / (2 * half) * sin(t) + points * cos(t)
        return below > 1 ? points * far / below : 0
    }

    /// How steeply Apple's map lets anybody look, by its zoom, in a view so tall: 70 degrees from level 17 on, 60 from 16, and
    /// from further away only 35. Asked for more it gives that and says nothing. Between them it goes over gently, so nothing jumps.
    static func steepest(far: Double, lat: Double, tall: Double) -> Double {
        let zoom = log2(156_543 * cos(rad(lat)) * max(1, tall) / (2 * half * max(1, far)))
        func over(_ a: Double, _ b: Double) -> Double { min(1, max(0, (zoom - a) / (b - a))) }
        return 35 + 25 * over(16.02, 16.3) + 10 * over(17.02, 17.2)
    }
    /// The furthest one can be and still look along the land.
    static func along(lat: Double, tall: Double) -> Double { 156_543 * cos(rad(lat)) * max(1, tall) / (2 * half * exp2(16.3)) }

    /// Moved over the ground: to the right on the view and away from the viewer, in metres. Never over a pole: Apple's map
    /// ends the app when it is told a place that is not on the earth.
    func moved(right: Double, away: Double) -> Gaze {
        let h = Self.rad(turn)
        var g = self
        g.at = at.moved(east: right * cos(h) + away * sin(h), north: away * cos(h) - right * sin(h))
        g.at.lat = min(85, max(-85, g.at.lat))
        return g
    }
    /// Metres on the ground under one point of a view so tall, in its middle.
    func metres(perPoint height: Double) -> Double { 2 * half * far / max(1, height) }

    /// Where a place lies on the view, 0 to 1 across and down. `up`: how many metres it is higher than what is looked at.
    func sees(_ p: Point, up: Double = 0, aspect: Double) -> CGPoint? {
        let o = p.offset(from: at), h = Self.rad(turn), t = Self.rad(tilt)
        let right = o.x * cos(h) - o.y * sin(h), away = o.x * sin(h) + o.y * cos(h), depth = far + away * sin(t) - up * cos(t)
        guard depth > far * 0.05 else { return nil }
        return CGPoint(x: 0.5 + right / (2 * half * depth * aspect), y: 0.5 - (away * cos(t) + up * sin(t)) / (2 * half * depth))
    }
    /// How high the ground is in the middle of the view: as high as the nearest place of a way whose heights are known.
    func level(_ way: [Point], _ heights: [Double]) -> Double? {
        heights.count == way.count ? way.indices.min { way[$0].distance(to: at) < way[$1].distance(to: at) }.map { heights[$0] } : nil
    }
    /// The view of a whole way in a view so large: along the land where it is near enough for that, else from higher up.
    static func whole(_ way: [Point], heights: [Double] = [], turn: Double, size: CGSize, room: CGRect) -> Gaze {
        let aspect = size.width / max(1, size.height), steep = whole(way, heights: heights, turn: turn, tilt: 57, aspect: aspect, room: room)
        return steepest(far: steep.far, lat: steep.at.lat, tall: size.height) >= 57 ? steep : whole(way, heights: heights, turn: turn, tilt: 35, aspect: aspect, room: room)
    }
    /// The view from one side that keeps a whole way in `room`, as near as it can be but no nearer than `nearest`. With the
    /// `heights` of its places a summit is kept in it too.
    static func whole(_ way: [Point], heights: [Double] = [], turn: Double, tilt: Double, aspect: Double, room: CGRect, nearest: Double = 700) -> Gaze {
        guard let first = way.first else { return Gaze(at: Point(lat: 0, lon: 0), far: 20_000_000) }
        let far = way.map { first.distance(to: $0) }.max() ?? 0
        var g = Gaze(at: first, far: max(nearest, far * 3), turn: turn, tilt: tilt)
        for _ in 0..<24 {
            let level = g.level(way, heights)
            let on = way.indices.compactMap { i in g.sees(way[i], up: level.map { heights[i] - $0 } ?? 0, aspect: aspect) }
            guard on.count == way.count, let a = on.first else { g.far *= 1.5; continue }
            let box = on.reduce(CGRect(origin: a, size: .zero)) { $0.union(CGRect(origin: $1, size: CGSize(width: 1e-9, height: 1e-9))) }
            let k = 2 * g.half * g.far
            g = g.moved(right: (box.midX - room.midX) * k * aspect, away: (room.midY - box.midY) * k / max(0.2, cos(rad(tilt))))
            g.far = max(nearest, g.far * max(0.3, max(box.width / room.width, box.height / room.height)))
        }
        return g
    }
    /// The side to see a way from: it runs away from the viewer, up the tall view and a little across it.
    static func side(_ way: [Point]) -> Double {
        guard let a = way.first, let b = way.max(by: { a.distance(to: $0) < a.distance(to: $1) }), a.distance(to: b) > 5 else { return 0 }
        return heading(a, b) - 14
    }
    static func heading(_ a: Point, _ b: Point) -> Double { let o = b.offset(from: a); return atan2(o.x, o.y) * 180 / .pi }
}

/// Moves over the earth, and stops wherever a hand takes it. At rest nothing runs.
@MainActor @Observable final class WorldEye: Moved {
    /// The person has moved it: it stays where they put it, until they ask to go back.
    private(set) var held = false
    /// Its pictures are there. Without a network, and nothing kept from before, they never come.
    fileprivate(set) var ready = false
    fileprivate(set) var failed = false
    /// It is moving now: what goes along with it rests when it does.
    private(set) var moves = false

    @ObservationIgnored fileprivate weak var map: MKMapView?
    /// Told at every moment how steeply it looks and which way: the marks on the ground lie the same way.
    @ObservationIgnored fileprivate var seen: () -> Void = {}
    /// Reduce Motion: it is there at once.
    @ObservationIgnored var still = false
    /// Following somebody it goes back by itself, since hands are busy on a run. However it was turned before Start, it
    /// goes along from then on.
    @ObservationIgnored var follows = false { didSet { if follows, !oldValue { held = false; waits?.cancel() } } }
    /// Where it goes, and where the page wants it: a hand on it changes only the first.
    @ObservationIgnored private var goal: Gaze?
    @ObservationIgnored private var asked: Gaze?
    /// The view of the whole way, from which a place on it is brought near.
    @ObservationIgnored fileprivate var whole: Gaze?
    /// The furthest from which one looks along the land.
    @ObservationIgnored fileprivate var along = 1_300.0
    @ObservationIgnored private var home = Point(lat: 0, lon: 0)
    @ObservationIgnored private var east = Glide(0)
    @ObservationIgnored private var north = Glide(0)
    @ObservationIgnored private var far = Glide(0)
    @ObservationIgnored private var turn = Glide(0)
    @ObservationIgnored private var tilt = Glide(0)
    /// Seconds a move takes, degrees a second it still turns by itself, and whether it sticks to a finger.
    @ObservationIgnored private var slow = 1.6
    @ObservationIgnored private var spin = 0.0
    @ObservationIgnored private var close = false
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var waits: Task<Void, Never>?
    static let farthest = 9_000_000.0, nearest = 90.0

    /// As it is seen now: never steeper than the map allows from there, and from where it is told to be. On the way down a slope
    /// steeper than the line of sight the mountain behind would come in between, and the map would take its height for that of
    /// the place: then it looks from higher up.
    var gaze: Gaze {
        let far = exp(far.x), t = max(0, min(tilt.x, Gaze.steepest(far: far, lat: home.lat, tall: tall)) - lean)
        let told = far + max(0, over) / max(0.2, cos(t * .pi / 180))
        return Gaze(at: home.moved(east: east.x, north: north.x), far: far, turn: turn.x, tilt: min(t, Gaze.steepest(far: told, lat: home.lat, tall: tall)))
    }
    /// How many degrees higher up it looks from now, and how many it should.
    @ObservationIgnored private var lean = 0.0
    private var leans: Double { min(24, max(0, -over / exp(far.x) - 0.05) * 140) }
    /// The same as something to look at: without the lean, which `gaze` takes off again. Or each touch would tip it further.
    private var grip: Gaze { var g = gaze; g.tilt += lean; return g }
    private var tall: Double { Double(map?.bounds.height ?? 800) }
    /// Behind somebody the map's own middle is right: it is above the numbers. A whole way is measured for all of the view.
    private var foot: Double { map.map { follows ? 0 : Double($0.layoutMargins.bottom / max(1, $0.bounds.height)) } ?? 0 }

    /// Looks there, unless a hand holds it. The first time it swings in from the side: one sees at once that it is not a
    /// picture, and can be turned.
    func look(_ g: Gaze, in seconds: Double = 1.6) {
        let first = asked == nil
        asked = g
        guard !held else { return }
        goal = g; slow = seconds
        if first { put(g); if !still { turn.set(g.turn - 38); tilt.set(max(0, g.tilt - 16)); far.set(log(g.far * 1.25)); slow = 3 } }
        spin = 0; close = false; run()
    }
    func back() { held = false; goal = asked; waits?.cancel(); close = false; spin = 0; slow = 1.2; run() }
    /// A turn by itself, to show that it can be turned.
    func swing() { guard let g = goal else { return }; held = true; goal = g; goal?.turn += 70; close = false; slow = 2.2; run() }
    /// The map has come: what was asked before it is done now.
    fileprivate func woke(_ m: MKMapView) {
        map = m; over = 0; lost = false; m.addAnnotation(plumb)
        asleep = UIApplication.shared.applicationState == .background
        for (name, on) in [(UIApplication.didEnterBackgroundNotification, true), (UIApplication.willEnterForegroundNotification, false)] {
            hears.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { [weak self] _ in MainActor.assumeIsolated { self?.pocket(on) } })
        }
        if goal != nil { m.camera = gaze.camera(foot: foot); run() }
        expect()
    }
    /// The map is gone; where it looked stays.
    fileprivate func slept(_ m: MKMapView) {
        guard map === m else { return }
        rest(); map = nil; hopes?.cancel(); drop(); uncover(); over = 0; lean = 0; ready = false; failed = false; partly = false; due = false
        hears.forEach { NotificationCenter.default.removeObserver($0) }; hears = []
    }
    /// Nothing looks for the height any more.
    private func drop() { shows?.cancel(); shows = nil; lifts?.cancel(); lifts = nil; lifted = false }

    // MARK: Its pictures

    /// Some of the pictures did not come.
    @ObservationIgnored private var partly = false
    @ObservationIgnored private var hopes: Task<Void, Never>?

    fileprivate func drawn(all: Bool) {
        #if DEBUG
        // -offline: as it looks without a network, on a phone that has one.
        if Dump.args.contains("-offline") { return }
        #endif
        if lifted, all { above = true }
        // The land has come in more exactly since: where the middle lies now is looked at once more.
        if ready, !moves, !lifted, let map, abs(off(on: map) ?? 99) > 6 { run() }
        guard !ready else { return }
        if all { show() } else { partly = true }
    }
    /// It is shown once it looks where it should.
    private func show() {
        guard !ready, shows == nil else { return }
        shows = Task { [weak self] in
            await self?.settle()
            guard let self, !Task.isCancelled else { return }
            // What is left of the height goes in the next moments, also on a page that stands still.
            ready = true; failed = false; shows = nil; run()
        }
    }
    @ObservationIgnored private var shows: Task<Void, Never>?
    /// The phone was locked while the first height was being taken.
    @ObservationIgnored private var due = false

    // MARK: The height of the ground

    /// Apple's map holds on to a height of the ground it knew once, and does not notice when the land comes in more exactly or
    /// the way climbs. It then draws a place far off the one it was asked for: at the top of a mountain the person would be
    /// under the numbers, or gone. So an empty mark stands in the middle of what is looked at. It stands on the land that is
    /// drawn, and tells how far that is from the middle of the view; and the map is told a place further on by that much.
    final class Plumb: NSObject, MKAnnotation { @objc dynamic var coordinate = CLLocationCoordinate2D() }
    @ObservationIgnored private let plumb = Plumb()
    /// How many metres the ground is higher than the map takes it for.
    @ObservationIgnored private var over = 0.0

    /// How many points above the middle the place in the middle is drawn. Nil: it is out of sight.
    private func off(on map: MKMapView) -> Double? {
        guard let there = map.view(for: plumb)?.center else { return nil }
        return map.convert(map.camera.centerCoordinate, toPointTo: map).y - there.y
    }
    /// One step nearer to the right height. True: it is there, or cannot come nearer.
    private func level(on map: MKMapView, _ dt: Double) -> Bool {
        guard ready else { return true }
        let off = off(on: map)
        lost = off == nil
        guard let off else { return true }
        // Straight from above the height does not show, and a hair's breadth would count for hundreds of metres.
        guard gaze.tilt > 5 else { return true }
        let to = over + gaze.rise(off, tall: tall) * (1 - exp(-dt / 0.16))
        over = min(1_500, max(exp(far.x) * -0.3, to))
        return abs(off) < 2.5 || over != to
    }
    /// The place in the middle is drawn somewhere out of sight.
    @ObservationIgnored private var lost = false

    /// Seen from above for a moment the map takes the height anew. From too high it takes a rough one and from too low none, and
    /// where that begins goes with the size of the view, so the best of a few tries is kept.
    private func settle() async {
        guard let map else { return }
        func far() async -> Double? {
            plumb.coordinate = gaze.camera(foot: foot).centerCoordinate
            try? await Task.sleep(for: .seconds(0.25))
            guard !Task.isCancelled, self.map === map, goal != nil else { return nil }
            return off(on: map).map(abs) ?? .infinity
        }
        let near = max(14, tall * 0.04)
        guard let first = await far(), first > near else { return }
        var best = (part: 0.0, off: first), last = 0.0
        for part in [1, 0.92, 1.1, 1.25] {
            guard await lift(part, on: map, least: 0.4), let now = await far() else { return }
            last = part
            if now < best.off { best = (part, now) }
            if now <= near { return }
        }
        if best.part != last, best.part > 0 { _ = await lift(best.part, on: map, least: 0.4) }
    }
    /// Looks straight down until the land is drawn there, and comes back. False: the map is gone.
    private func lift(_ part: Double, on map: MKMapView, least: Double) async -> Bool {
        let c = gaze.camera(foot: foot), from = Date.now
        above = false; lifted = true; over = 0
        map.camera = MKMapCamera(lookingAtCenter: c.centerCoordinate, fromDistance: 960 * sqrt(max(100, tall)) * part, pitch: 0, heading: c.heading)
        try? await Task.sleep(for: .seconds(least))
        while !above, !Task.isCancelled, Date.now.timeIntervalSince(from) < min(2, least * 5) { try? await Task.sleep(for: .seconds(0.05)) }
        guard !Task.isCancelled, self.map === map, goal != nil else { return false }
        lifted = false; map.camera = gaze.camera(foot: foot); seen(); run()
        return true
    }
    @ObservationIgnored private var lifted = false
    @ObservationIgnored private var above = false

    /// After a long climb the map is so far behind that it could no longer be told a place as steeply as it should be seen. It
    /// takes the height anew under a still picture of what is seen, for a few hundredths of a second.
    private func renew() {
        let much = max(bears, exp(far.x) * 0.13)
        guard ready, lifts == nil, lost || over > much || over < max(-much, exp(far.x) * -0.29), Date.now > again, let map else { return }
        cover(map); take(on: map, after: 0.04)
    }
    private func take(on map: MKMapView, after wait: Double) {
        lifts = Task { [weak self] in
            // The still picture is on the screen before the land moves under it.
            try? await Task.sleep(for: .seconds(wait))
            var left: Double?
            for least in [0.05, 0.4] {
                guard let self, !Task.isCancelled, await lift(1, on: map, least: least) else { return }
                try? await Task.sleep(for: .seconds(0.12))
                guard !Task.isCancelled else { return }
                left = off(on: map).map { abs(self.over + self.gaze.rise($0, tall: self.tall)) }
                if let left, left < 120 { break }
            }
            // The way is drawn anew for the near view: until then it would be a broad pale band.
            try? await Task.sleep(for: .seconds(0.4))
            guard let self, !Task.isCancelled else { return }
            // On a needle of a rock it knows the height no better: then it is left at that for a while.
            bears = 120 + (left ?? 0); again = .now + ((left ?? .infinity) < 120 ? 3 : 20)
            lifts = nil; uncover()
        }
    }
    @ObservationIgnored private var lifts: Task<Void, Never>?
    /// How many metres it may be behind, and when it may be looked for again.
    @ObservationIgnored private var bears = 120.0
    @ObservationIgnored private var again = Date.distantPast

    private func cover(_ map: MKMapView) {
        shade?.removeFromSuperview()
        guard let v = map.snapshotView(afterScreenUpdates: false) else { return shade = nil }
        v.frame = map.bounds; v.isUserInteractionEnabled = false; map.addSubview(v); shade = v
    }
    private func uncover() {
        guard let v = shade else { return }
        shade = nil
        if still || map == nil || asleep { return v.removeFromSuperview() }
        UIView.animate(withDuration: 0.25) { v.alpha = 0 } completion: { _ in v.removeFromSuperview() }
    }
    @ObservationIgnored private var shade: UIView?

    // MARK: In a pocket

    /// There nothing is drawn, so nothing is moved or measured either: it would only cost power. A still picture stays on the
    /// land, and when somebody looks again it melts into the place where they are by then.
    private func pocket(_ on: Bool) {
        guard on != asleep else { return }
        asleep = on
        guard let map else { return }
        if on { rest(); due = due || shows != nil; drop(); if ready { cover(map) }; return }
        if ready, let goal, lost || abs(over) > 60 || goal.at.distance(to: gaze.at) > gaze.far * 0.1 {
            close = false; spin = 0; put(goal); take(on: map, after: 0)
        } else { shade?.removeFromSuperview(); shade = nil }
        run()
        if due { due = false; show() }
    }
    @ObservationIgnored private var asleep = false
    @ObservationIgnored private var hears: [any NSObjectProtocol] = []

    /// Waits for the pictures. Without a network, or when they are too long in coming, the way is shown without them; they are
    /// still welcome after that, but asked for only once a minute: a hike without signal lasts hours.
    private func expect() {
        hopes?.cancel()
        hopes = Task { [weak self] in
            var tries = 0, away = false
            while true {
                try? await Task.sleep(for: .seconds(tries < 6 ? 2 : 60))
                guard !Task.isCancelled, self?.ready == false else { return }
                let online = await Here.online()
                guard !Task.isCancelled, let self, !ready else { return }
                tries += 1
                if online, partly { show(); return }
                if !online || tries >= 6 { failed = true }
                // Back in the network it is asked once more.
                if online, away, let map { map.preferredConfiguration = map.preferredConfiguration }
                away = !online
            }
        }
    }

    private func put(_ g: Gaze) { home = g.at; east.set(0); north.set(0); far.set(log(g.far)); turn.set(g.turn); tilt.set(g.tilt) }

    // MARK: The hand

    func touched(_ t: TouchPad.Touch, height: Double) {
        switch t {
        case .down: spin = 0; waits?.cancel(); if held { goal = grip }
        case .turn(let d): hold { $0.turn += d.x * 0.36; $0.tilt = max(0, $0.tilt - d.y * 0.24) }
        case .twist(let a): hold { $0.turn -= a }
        case .pinch(let metres): hold { $0.far = min(Self.farthest, max(Self.nearest, metres)) }
        case .slide(let d): hold { let k = $0.metres(perPoint: height); $0 = $0.moved(right: -d.x * k, away: d.y * k / max(0.3, cos($0.tilt * .pi / 180))) }
        case .leave(let v): spin = still ? 0 : min(360, max(-360, v.x * 0.36)); wait(); run()
        case .twice: back()
        case .draw, .drawn: break
        }
    }
    private func hold(_ how: (inout Gaze) -> Void) {
        if !held { held = true; goal = grip }
        guard var g = goal else { return }
        how(&g); g.tilt = min(g.tilt, Gaze.steepest(far: g.far, lat: g.at.lat, tall: tall)); goal = g; close = true; run()
    }
    private func wait() {
        waits?.cancel()
        guard follows, held else { return }
        waits = Task { try? await Task.sleep(for: .seconds(14)); if !Task.isCancelled { back() } }
    }

    // MARK: A moment later

    private func run() {
        guard map != nil, !asleep else { return }
        if link == nil {
            let l = CADisplayLink(target: Beat(self), selector: #selector(Beat.tick))
            l.add(to: .main, forMode: .common); link = l; moves = true
        }
        // The small steps behind somebody look the same at thirty pictures a second, and a ride lasts hours.
        let calm = follows && !held && goal.map { abs(far.x - log($0.far)) < 0.1 } == true
        link?.preferredFrameRateRange = calm ? CAFrameRateRange(minimum: 30, maximum: 30, preferred: 30) : CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
    }
    func rest() { link?.invalidate(); link = nil; if moves { moves = false } }
    func tick(_ dt: Double) {
        guard let map, var g = goal else { return rest() }
        if lifted { return }
        let dt = min(dt, 0.05)
        if spin != 0 { g.turn += spin * dt; goal = g; spin *= exp(-2.6 * dt); if abs(spin) < 1 { spin = 0 } }
        let o = g.at.offset(from: home), side = turn.x + remainder(g.turn - turn.x, 360), t = still ? 0 : close ? 0.1 : slow
        if t == 0 { put(g) } else {
            east.go(to: o.x, in: t, dt); north.go(to: o.y, in: t, dt); far.go(to: log(g.far), in: t, dt); turn.go(to: side, in: t, dt); tilt.go(to: g.tilt, in: t, dt)
        }
        let gap = g.far * 0.0004
        let level = level(on: map, dt), leans = leans
        lean += still ? leans - lean : (leans - lean) * (1 - exp(-dt / 0.9))
        let rests = spin == 0 && level && abs(leans - lean) < 0.1 && east.rests(at: t == 0 ? 0 : o.x, within: gap) && north.rests(at: t == 0 ? 0 : o.y, within: gap) && far.rests(at: log(g.far), within: 0.0006) && turn.rests(at: t == 0 ? g.turn : side, within: 0.03) && tilt.rests(at: g.tilt, within: 0.03)
        if rests { put(g); rest() }
        plumb.coordinate = gaze.camera(foot: foot).centerCoordinate
        map.camera = gaze.camera(foot: foot, over: over); seen()
        // Not under a finger that is turning it.
        if rests || !close { renew() }
    }
}

/// How much of what is under way is behind, as a ring on the ground round the person: one piece for each round of a workout.
struct Ring: Equatable { var part: Double, round = 1, rounds = 1 }

/// A way with the height of each of its places, if all are known.
struct Trace: Sendable {
    var points: [Point], heights: [Double] = []
    var last: Double { Double(max(0, points.count - 1)) }

    func at(_ s: Double) -> Point? {
        guard !points.isEmpty else { return nil }
        let i = min(max(0, Int(s)), points.count - 1), a = points[i], b = points[min(i + 1, points.count - 1)], f = min(1, max(0, s - Double(i)))
        return Point(lat: a.lat + (b.lat - a.lat) * f, lon: a.lon + (b.lon - a.lon) * f)
    }
    /// The side the way goes at a place, over a twentieth of it.
    func heading(_ s: Double) -> Double {
        let k = max(1, last / 40)
        guard let a = at(max(0, s - k)), let b = at(min(last, s + k)), let here = at(s) else { return 0 }
        // Where it turns back on itself: the way it came.
        return a.distance(to: b) > 3 ? Gaze.heading(a, b) : Gaze.heading(a, here)
    }
    /// The side a camera behind it looks from all along the way, turning gently.
    func turns() -> CameraWay? {
        guard let from = points.first, points.count > 1 else { return nil }
        return CameraWay(points.map { let o = $0.offset(from: from); return SIMD3(Float(o.x), 0, Float(-o.y)) }) { _, _ in 0 }
    }
}
extension Trace {
    /// The same way with the heights that were measured under it.
    func over(_ hike: Hike) -> Trace {
        var d = 0.0
        let far = points.indices.map { i in if i > 0 { d += points[i - 1].distance(to: points[i]) }; return d }, h = hike.heights
        guard d > 0, h.count > 1 else { return self }
        return Trace(points: points, heights: far.map { x in
            let s = x / d * Double(h.count - 1), i = min(Int(s), h.count - 2)
            return h[i] + (h[i + 1] - h[i]) * (s - Double(i))
        })
    }
    /// `way` is the run's drawn samples (`Run.way`).
    init(_ run: Run, _ way: [Int]) {
        let tall = way.compactMap { run.samples[$0].height }
        self.init(points: way.compactMap { run.samples[$0].point }, heights: tall.count == way.count ? tall : [])
    }
}

/// The whole earth in 3D as it really is: Apple's heights and its photographs from above, with a way lying on it. One finger
/// turns and tilts it, two bring it nearer and move it, a double tap puts it back.
struct World: View {
    var eye: WorldEye
    /// What is still ahead, and what is behind.
    var ahead: [Point] = []
    var walked: [Point] = []
    /// Where it goes, and where the person is, or the place on the way that is looked at.
    var place: Point?
    var you: Point?
    var ring: Ring?
    /// The side the person goes to, where the way behind does not say it.
    var going: Double?
    /// The heights of `ahead` and then of `walked`, so that a summit stays in the view.
    var heights: [Double] = []
    var photos: [Photo] = []
    /// From close behind the person; false: all of the way is in view.
    var follows = false
    /// A place on the way to look at from near by, and from which side. Nil: all of the way.
    var near: Near?
    /// The land stays where it is: a finger is on the way.
    var holds = false
    /// A finger on the way draws a place along it.
    var pull: Pull?
    var kind = OutingKind.run
    /// The part of the view the way is kept in, and how much of its foot lies under words.
    var room = CGRect(x: 0.14, y: 0.2, width: 0.72, height: 0.42), foot: CGFloat = 0
    /// How much of its colour the land keeps: less behind numbers, little while everything rests.
    var colour = 1.0, touch = true
    /// White words stand on it: without its pictures it is dark, not paper.
    var night = false
    /// For VoiceOver.
    var words = ""
    @AppStorage(World.named) private var names = false
    /// Off the screen there is no map: it is large.
    @State private var away = false
    @Environment(\.accessibilityReduceMotion) private var still

    struct Near: Equatable { var at: Point, turn: Double }
    struct Photo: Identifiable, Equatable { var id: String, point: Point, image: UIImage }
    struct Pull { var at: () -> Double, to: (Double) -> Void, done: () -> Void }
    /// Whether places have their names, on every map.
    static let named = "worldNames"
    /// Where a way is kept on the map over a page's words, under the round signs.
    static func room(large: Bool) -> CGRect { large ? CGRect(x: 0.14, y: 0.42, width: 0.72, height: 0.22) : CGRect(x: 0.14, y: 0.36, width: 0.72, height: 0.32) }

    /// The same land over the whole screen.
    func whole(_ eye: WorldEye, foot: CGFloat) -> World {
        var w = self
        w.eye = eye; w.foot = foot; w.colour = 1; w.touch = true; w.night = false; w.room = Self.wide
        return w
    }
    static let wide = CGRect(x: 0.14, y: 0.24, width: 0.72, height: 0.46)

    var body: some View {
        GeometryReader { g in
            ZStack { if !away { Globe(world: self, names: names && touch) } }
                .saturation(colour).animation(still ? nil : .easeInOut(duration: 0.6), value: colour)
                .onChange(of: Aim(way: follows ? [] : all, tall: follows ? [] : heights, close: follows ? close : nil, size: g.size, room: room), initial: true) { _, now in
                    eye.still = still; eye.follows = follows
                    guard g.size.height > 0 else { return }
                    if follows, let mine = you ?? walked.last ?? ahead.first { eye.look(Self.behind(mine, facing: facing, kind)); return }
                    guard !now.way.isEmpty else { return }
                    eye.whole = Gaze.whole(now.way, heights: tall, turn: Gaze.side(ahead.count > 1 ? ahead : walked.count > 1 ? walked : now.way), size: g.size, room: room)
                    eye.along = Gaze.along(lat: now.way[0].lat, tall: g.size.height)
                    look()
                }
                .onChange(of: holds ? nil : Want(near: near)) { if $1 != nil { look() } }
        }
        .overlay { if eye.failed { OnPaper(world: self).transition(.opacity) } else if !eye.ready { Self.dark.transition(.opacity) } }
        .animation(.easeOut(duration: still ? 0.1 : 0.5), value: eye.ready).animation(.easeOut(duration: still ? 0.1 : 0.5), value: eye.failed)
        .accessibilityElement(children: .ignore).accessibilityLabel(tr("Your route on a map of the land")).accessibilityValue(eye.failed ? [words, Self.missing].filter { !$0.isEmpty }.joined(separator: ", ") : words).accessibilityIdentifier("world")
        .accessibilityAction(named: tr("Turn left")) { turn(-120) }
        .accessibilityAction(named: tr("Turn right")) { turn(120) }
        .onAppear { away = false }.onDisappear { eye.rest(); away = true }
    }
    static var missing: String { tr("The 3D model needs a connection the first time.") }
    private func turn(_ by: CGFloat) { eye.touched(.turn(CGPoint(x: by, y: 0)), height: 800); eye.touched(.leave(.zero), height: 800) }

    /// Everything that is kept in view, and how high each place of it is.
    fileprivate var all: [Point] { ahead + walked + [place].compactMap { $0 } }
    private var tall: [Double] {
        let way = ahead + walked
        guard !heights.isEmpty, heights.count == way.count, let place else { return heights }
        return heights + [way.indices.min { way[$0].distance(to: place) < way[$1].distance(to: place) }.map { heights[$0] } ?? 0]
    }
    /// All of the way, or a place on it from close behind. On a very long way from further off: nobody can follow that otherwise.
    private func look() {
        guard !holds, !follows, let whole = eye.whole else { return }
        guard let near else { return eye.look(whole) }
        eye.look(Gaze(at: near.at, far: max(500, min(whole.far * 0.5, max(eye.along, whole.far * 0.07))), turn: near.turn, tilt: 62), in: 0.9)
    }

    /// The ground until its pictures are there: dark, so that white is read on it.
    static let dark = LinearGradient(colors: [Color(hex: "#12303a"), Color(hex: "#24483f"), Color(hex: "#122e34")], startPoint: .top, endPoint: .bottom)

    private struct Aim: Equatable { var way: [Point], tall: [Double], close: Close?, size: CGSize, room: CGRect }
    private struct Want: Equatable { var near: Near? }
    /// It goes along each fifteen metres and each twelfth of a turn: between them the land stands still and rests the phone.
    private struct Close: Equatable { var east: Int, north: Int, side: Int }
    private var close: Close? {
        guard let p = you ?? walked.last ?? ahead.first else { return nil }
        return Close(east: Int(p.lon * 111_195 * cos(p.lat * .pi / 180) / 15), north: Int(p.lat * 111_195 / 15), side: Int((facing / 15).rounded()))
    }
    /// Where the person is heading: along the last hundred metres, or the way ahead before there are any.
    var facing: Double {
        if let now = walked.last, let then = walked.last(where: { $0.distance(to: now) > 90 }) { return Gaze.heading(then, now) }
        guard let a = you ?? ahead.first, let b = ahead.first(where: { $0.distance(to: a) > 120 }) ?? ahead.last else { return 0 }
        return Gaze.heading(a, b)
    }
    /// Behind and above somebody, looking where they go. They stand beside the words, which begin on the other side in Arabic.
    static func behind(_ p: Point, facing: Double, _ kind: OutingKind) -> Gaze {
        let far = switch kind { case .ride: 1_500.0; case .run: 900.0; case .hike: 1_100.0; case .walk: 760.0 }
        return Gaze(at: p, far: far, turn: facing, tilt: 64).moved(right: far * (Tongue.rightToLeft ? 0.022 : -0.022), away: far * 0.075)
    }
}

/// The way without the land, north up, with its height: what is left of the map while its pictures cannot come.
private struct OnPaper: View {
    var world: World
    var body: some View {
        let line = world.night ? Color.white : Kit.accent, way = world.ahead.count > 1 ? world.ahead : world.walked
        GeometryReader { g in
            ZStack(alignment: .bottom) {
                if world.night { World.dark } else { Kit.paper }
                Canvas { c, size in
                    let r = world.room, box = CGRect(x: r.minX * size.width, y: r.minY * size.height, width: r.width * size.width, height: r.height * size.height)
                    let on = Self.flat(world.all + [world.you].compactMap { $0 }, in: box), n = world.ahead.count, m = n + world.walked.count
                    func draw(_ p: ArraySlice<CGPoint>, _ wide: CGFloat) { if p.count > 1 { c.stroke(Path { $0.addLines(Array(p)) }, with: .color(line), style: StrokeStyle(lineWidth: wide, lineCap: .round, lineJoin: .round)) } }
                    draw(on[..<n], 2); draw(on[n..<m], 4)
                    if world.you != nil, let p = on.last {
                        let dot = Path(ellipseIn: CGRect(x: p.x - 8, y: p.y - 8, width: 16, height: 16))
                        c.fill(dot, with: .color(Kit.accent)); c.stroke(dot, with: .color(Kit.paper), lineWidth: 3)
                    }
                }
                if g.size.height > 200 {
                    VStack(spacing: Spacing.x16) {
                        // Over a page the height stands among its words.
                        if g.size.height > 600, world.heights.count >= way.count, way.count > 2 { Rise(heights: Array(world.heights.prefix(way.count))).stroke(line, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).frame(height: 56) }
                        Text(World.missing).kitType(.secondary, 550).multilineTextAlignment(.center).foregroundStyle(world.night ? .white : Kit.muted)
                    }
                    .padding(.horizontal, Kit.margin).padding(.bottom, world.foot).dynamicTypeSize(...DynamicTypeSize.accessibility1)
                }
            }
        }
        .contentShape(.rect)
    }
    /// Places as large as they fit in a box, in their own proportions.
    private static func flat(_ way: [Point], in box: CGRect) -> [CGPoint] {
        guard let from = way.first else { return [] }
        let p = way.map { let o = $0.offset(from: from); return CGPoint(x: o.x, y: -o.y) }
        let a = p.map(\.x).min()!, b = p.map(\.x).max()!, c = p.map(\.y).min()!, d = p.map(\.y).max()!, k = min(box.width / max(60, b - a), box.height / max(60, d - c))
        return p.map { CGPoint(x: box.midX + ($0.x - (a + b) / 2) * k, y: box.midY + ($0.y - (c + d) / 2) * k) }
    }
    /// At least thirty metres tall, so a flat way looks flat.
    private struct Rise: Shape {
        var heights: [Double]
        func path(in r: CGRect) -> Path {
            guard let low = heights.min(), let high = heights.max(), heights.count > 1 else { return Path() }
            return Path { $0.addLines(heights.enumerated().map { CGPoint(x: r.minX + r.width * Double($0) / Double(heights.count - 1), y: r.maxY - r.height * ($1 - low) / max(30, high - low)) }) }
        }
    }
}

/// Apple's own map view: only it can be moved sixty times a second and keep a line lying on the ground.
private struct Globe: UIViewRepresentable {
    var world: World
    var names: Bool

    /// With names only what helps outside: no shops and no restaurants.
    private var look: MKMapConfiguration {
        guard names else { return MKImageryMapConfiguration(elevationStyle: .realistic) }
        let c = MKHybridMapConfiguration(elevationStyle: .realistic)
        c.pointOfInterestFilter = MKPointOfInterestFilter(including: [.park, .nationalPark, .beach, .campground, .marina, .hiking, .rockClimbing, .skiing, .kayaking, .fishing, .surfing, .swimming, .landmark, .nationalMonument, .parking, .restroom, .publicTransport])
        return c
    }

    func makeUIView(context: Context) -> MKMapView {
        let m = MKMapView(frame: .zero)
        m.preferredConfiguration = look; context.coordinator.names = names
        m.showsCompass = false; m.showsScale = false; m.isScrollEnabled = false; m.isZoomEnabled = false
        m.delegate = context.coordinator; m.insetsLayoutMarginsFromSafeArea = false
        m.isAccessibilityElement = false; m.accessibilityElementsHidden = true
        m.register(Mark.self, forAnnotationViewWithReuseIdentifier: "mark")
        if world.touch {
            let hand = TouchPad.Hand(pad: pad(m)); context.coordinator.hand = hand; m.addGestureRecognizer(hand)
        } else { m.isUserInteractionEnabled = false }
        m.isRotateEnabled = false; m.isPitchEnabled = false
        world.eye.seen = { [weak c = context.coordinator, weak m] in if let m { c?.lie(on: m) } }
        world.eye.woke(m)
        return m
    }
    func updateUIView(_ m: MKMapView, context: Context) {
        context.coordinator.hand?.pad = pad(m)
        if context.coordinator.names != names { context.coordinator.names = names; m.preferredConfiguration = look }
        let margins = UIEdgeInsets(top: 0, left: Kit.margin - 8, bottom: world.foot, right: Kit.margin - 8)
        if m.layoutMargins != margins { m.layoutMargins = margins }
        context.coordinator.show(world, on: m)
    }
    static func dismantleUIView(_ m: MKMapView, coordinator: Painter) { coordinator.eye.slept(m) }
    func makeCoordinator() -> Painter { Painter(eye: world.eye) }
    private func pad(_ m: MKMapView) -> TouchPad {
        let ahead = world.ahead.count > 1, way = ahead ? world.ahead : world.walked, pull = world.pull
        let heights = world.heights.count == world.ahead.count + world.walked.count ? Array(ahead ? world.heights.prefix(way.count) : world.heights.suffix(way.count)) : []
        // Where the way is seen on its hills: the map's own answer is for flat land.
        func line(_ m: MKMapView) -> [CGPoint?] {
            let g = world.eye.gaze, size = m.bounds.size, level = g.level(way, heights)
            return way.indices.map { i in g.sees(way[i], up: level.map { heights[i] - $0 } ?? 0, aspect: size.width / max(1, size.height)).map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) } }
        }
        return TouchPad(draws: { [weak m] p in
            guard let m, let pull else { return false }
            return LandTouch.onLine(p, line(m), at: pull.at())
        }, on: { [eye = world.eye, weak m] touch in
            switch touch {
            case .draw(let p): if let m, let pull, let s = LandTouch.place(p, on: line(m), from: pull.at()) { pull.to(s) }
            case .drawn: pull?.done()
            default: eye.touched(touch, height: Double(m?.bounds.height ?? 800))
            }
        }, reach: { [eye = world.eye] in eye.gaze.far })
    }

    /// Draws the way and the marks on it.
    @MainActor final class Painter: NSObject, MKMapViewDelegate {
        let eye: WorldEye
        var hand: TouchPad.Hand?
        var names = false
        private var ahead: [Point] = [], walked: [Point] = [], lines: [Line.Part: [Line]] = [:], you: Pin?, place: Pin?, start: Pin?, photos: [String: Pin] = [:]
        private var ring: Ring?, facing = 0.0
        init(eye: WorldEye) { self.eye = eye }

        func show(_ w: World, on m: MKMapView) {
            if w.ahead != ahead { ahead = w.ahead; draw([.shade, .ahead], w.ahead, on: m) }
            if w.walked != walked { walked = w.walked; draw([.edge, .walked], w.walked, on: m) }
            pin(&place, at: w.place, .place, on: m)
            pin(&start, at: w.follows ? nil : w.ahead.first ?? w.walked.first, .start, on: m)
            // Somebody who walks is heard now and then, and goes there evenly; a mark moved by hand is there at once.
            pin(&you, at: w.you, .you, on: m, in: w.follows && !eye.still ? 0.9 : 0)
            show(w.photos, on: m)
            ring = w.ring; facing = w.going ?? w.facing
            lie(on: m)
        }
        /// The ring lies on the ground and the arrow points along it, from wherever it is looked at.
        func lie(on m: MKMapView) {
            guard let you, let v = m.view(for: you) as? Mark else { return }
            v.lies(tilt: eye.gaze.tilt, arrow: facing - eye.gaze.turn, ring: ring)
        }
        /// The new line first, then the old one away: it never blinks.
        private func draw(_ parts: [Line.Part], _ way: [Point], on m: MKMapView) {
            let c = way.map(\.coordinate)
            for p in parts {
                let old = lines[p] ?? []
                if c.count > 1 { let l = Line(coordinates: c, count: c.count); l.part = p; lines[p] = [l]; m.addOverlay(l, level: .aboveLabels) } else { lines[p] = [] }
                m.removeOverlays(old)
            }
        }
        private func show(_ new: [World.Photo], on m: MKMapView) {
            let ids = Set(new.map(\.id))
            for (id, old) in photos where !ids.contains(id) { m.removeAnnotation(old); photos[id] = nil }
            for p in new where photos[p.id] == nil { let one = Pin(p.point.coordinate, .photo); one.image = p.image; photos[p.id] = one; m.addAnnotation(one) }
        }
        private func pin(_ now: inout Pin?, at p: Point?, _ kind: Pin.Kind, on m: MKMapView, in seconds: Double = 0) {
            guard let p else { if let old = now { m.removeAnnotation(old) }; now = nil; return }
            if let now {
                guard now.coordinate.latitude != p.lat || now.coordinate.longitude != p.lon else { return }
                if seconds == 0 { now.coordinate = p.coordinate } else { UIView.animate(withDuration: seconds, delay: 0, options: [.curveLinear, .beginFromCurrentState]) { now.coordinate = p.coordinate } }
            }
            else { let new = Pin(p.coordinate, kind); now = new; m.addAnnotation(new) }
        }

        func mapView(_ m: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer {
            guard let l = overlay as? Line else { return MKOverlayRenderer(overlay: overlay) }
            let r = MKPolylineRenderer(polyline: l), ink = UIColor(Kit.ink)
            r.lineCap = .round; r.lineJoin = .round
            switch l.part {
            case .shade: r.strokeColor = ink.withAlphaComponent(0.24); r.lineWidth = 4.5
            case .ahead: r.strokeColor = UIColor(Kit.paper).withAlphaComponent(0.92); r.lineWidth = 2.5
            case .edge: r.strokeColor = UIColor(Kit.paper); r.lineWidth = 7.5
            case .walked: r.strokeColor = UIColor(Kit.accent); r.lineWidth = 4.5
            }
            return r
        }
        func mapView(_ m: MKMapView, viewFor a: any MKAnnotation) -> MKAnnotationView? {
            if a is WorldEye.Plumb { let v = MKAnnotationView(annotation: a, reuseIdentifier: "plumb"); v.frame.size = CGSize(width: 1, height: 1); v.displayPriority = .required; return v }
            guard let p = a as? Pin else { return nil }
            let v = m.dequeueReusableAnnotationView(withIdentifier: "mark", for: a)
            (v as? Mark)?.image(p.image); (v as? Mark)?.kind = p.kind
            if p.kind == .you { Task { [weak self, weak m] in if let m { self?.lie(on: m) } } }
            return v
        }
        func mapViewDidFinishRenderingMap(_ m: MKMapView, fullyRendered: Bool) { eye.drawn(all: fullyRendered) }
    }

    final class Line: MKPolyline { enum Part { case shade, ahead, edge, walked }; var part = Part.walked }
    final class Pin: NSObject, MKAnnotation {
        enum Kind { case you, start, place, photo }
        @objc dynamic var coordinate: CLLocationCoordinate2D
        let kind: Kind
        var image: UIImage?
        init(_ c: CLLocationCoordinate2D, _ kind: Kind) { coordinate = c; self.kind = kind }
    }
    /// A small exact mark: the person as an arrow the way they go with the ring round them, a dot where a way begins, a
    /// white flag where it goes.
    final class Mark: MKAnnotationView {
        var kind = Pin.Kind.start { didSet { make() } }
        private let ground = CALayer(), disc = CALayer(), arrow = CAShapeLayer()
        private var ring: Ring?, picture: UIImage?
        func image(_ i: UIImage?) { picture = i }
        override init(annotation: (any MKAnnotation)?, reuseIdentifier: String?) {
            super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
            backgroundColor = .clear; isOpaque = false; displayPriority = .required; collisionMode = .none; isUserInteractionEnabled = false
            for l in [ground, disc] { layer.addSublayer(l) }
            make()
        }
        required init?(coder: NSCoder) { nil }

        private func make() {
            for l in [ground, disc] { l.sublayers?.forEach { $0.removeFromSuperlayer() } }
            ring = nil
            // Of photos taken at one place only one is shown; everything else always is.
            displayPriority = kind == .photo ? .defaultHigh : .required; collisionMode = kind == .photo ? .rectangle : .none
            let ink = UIColor(Kit.ink).cgColor, paper = UIColor(Kit.paper).cgColor
            func round(_ r: CGFloat, _ fill: CGColor, line: CGColor? = nil) { disc.addSublayer(shape(CGPath(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), transform: nil), fill: fill, line: line, 2)) }
            switch kind {
            case .you:
                frame.size = CGSize(width: 104, height: 104); centerOffset = .zero; zPriority = .max
                round(14, paper); round(11.5, UIColor(Kit.accent).cgColor)
                let p = CGMutablePath(); p.addLines(between: [CGPoint(x: 0, y: -8), CGPoint(x: 6, y: 6), CGPoint(x: 0, y: 3), CGPoint(x: -6, y: 6)]); p.closeSubpath()
                arrow.path = p; arrow.fillColor = paper; disc.addSublayer(arrow)
            case .start:
                frame.size = CGSize(width: 32, height: 32); centerOffset = .zero; zPriority = .defaultSelected
                round(8.5, paper); round(5, UIColor(Kit.accent).cgColor)
            case .photo:
                frame.size = CGSize(width: 48, height: 48); centerOffset = CGPoint(x: 0, y: -32); zPriority = .defaultUnselected
                let l = CALayer(); l.frame = CGRect(x: -22, y: -22, width: 44, height: 44); l.contents = picture.map(Self.small)?.cgImage
                l.cornerRadius = 12; l.cornerCurve = .continuous; l.masksToBounds = true; l.borderColor = paper; l.borderWidth = 2; disc.addSublayer(l)
            case .place:
                frame.size = CGSize(width: 48, height: 60); centerOffset = CGPoint(x: 0, y: -15); zPriority = .defaultSelected
                let stick = CGMutablePath(); stick.move(to: CGPoint(x: 0, y: 11)); stick.addLine(to: CGPoint(x: 0, y: -14))
                let flag = CGMutablePath(); flag.addLines(between: [CGPoint(x: 0, y: -14), CGPoint(x: 17, y: -8), CGPoint(x: 0, y: -2)]); flag.closeSubpath()
                disc.addSublayer(shape(stick, fill: nil, line: paper, 2.2)); disc.addSublayer(shape(flag, fill: paper, line: paper, 2))
                disc.addSublayer(shape(CGPath(ellipseIn: CGRect(x: -4, y: 11, width: 8, height: 8), transform: nil), fill: ink, line: paper, 2))
            }
            disc.shadowColor = UIColor.black.cgColor; disc.shadowOpacity = 0.3; disc.shadowRadius = 3; disc.shadowOffset = CGSize(width: 0, height: 1)
            for l in [ground, disc] { l.position = CGPoint(x: frame.width / 2, y: frame.height / 2) }
        }
        /// Upright and cut square, no larger than it is shown.
        private static func small(_ i: UIImage) -> UIImage {
            let k = 44 / max(1, min(i.size.width, i.size.height)), size = CGSize(width: i.size.width * k, height: i.size.height * k)
            return UIGraphicsImageRenderer(size: CGSize(width: 44, height: 44)).image { _ in i.draw(in: CGRect(x: 22 - size.width / 2, y: 22 - size.height / 2, width: size.width, height: size.height)) }
        }
        private func shape(_ p: CGPath, fill: CGColor?, line: CGColor?, _ wide: CGFloat) -> CAShapeLayer {
            let l = CAShapeLayer(); l.path = p; l.fillColor = fill; l.strokeColor = line; l.lineWidth = line == nil ? 0 : wide; l.lineCap = .round; l.lineJoin = .round
            return l
        }

        func lies(tilt: Double, arrow turn: Double, ring new: Ring?) {
            CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
            let flat = max(0.2, cos(tilt * .pi / 180)), a = turn * .pi / 180
            ground.transform = CATransform3DMakeScale(1, flat, 1)
            arrow.transform = CATransform3DMakeRotation(atan2(sin(a), cos(a) * flat), 0, 0, 1)
            guard kind == .you, new != ring else { return }
            ring = new; ground.sublayers?.forEach { $0.removeFromSuperlayer() }
            guard let new else { return }
            let n = max(1, min(new.rounds, 24)), gap = n == 1 ? 0 : min(0.24, 2.4 / Double(n)), piece = 2 * .pi / Double(n), white = UIColor(Kit.paper)
            func arc(_ i: Int, _ part: Double, _ colour: UIColor, _ wide: CGFloat) {
                let from = -Double.pi / 2 + piece * Double(i) + gap / 2, p = CGMutablePath()
                p.addArc(center: .zero, radius: 43, startAngle: from, endAngle: from + (piece - gap) * part, clockwise: false)
                ground.addSublayer(shape(p, fill: nil, line: colour.cgColor, wide))
            }
            for i in 0..<n { arc(i, 1, .black.withAlphaComponent(0.22), 7); arc(i, 1, white.withAlphaComponent(i < new.round - 1 ? 1 : 0.42), 3.5) }
            if new.part > 0.004 { arc(max(0, min(n, new.round) - 1), min(1, new.part), white, 6) }
        }
    }
}
