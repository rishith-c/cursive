import Observation
import os
import simd
import SwiftUI

/// Moves a `LandFlight` on, picture by picture, while something in it moves. At rest, or off the screen, nothing runs.
@MainActor @Observable final class LandMover {
    private(set) var flight: LandFlight
    /// What the page shows of it, changed only when it changes: the page is not drawn again for every picture. The point of
    /// the way the marker goes to; nil is the end.
    private(set) var place: Int?
    private(set) var plays = false
    /// How far the land is open to the whole screen, and whether it is meant to be.
    private(set) var open = 0.0
    private(set) var opened = false
    /// The picture behind the clock and the battery is so dark that they have to be light.
    private(set) var dark = false
    @ObservationIgnored private var link: CADisplayLink?
    /// The page is on the screen.
    @ObservationIgnored var shown = false { didSet { if shown { run() } else { flight.pause(); tell(); stop() } } }
    var moves: Bool { link != nil }

    init(_ replay: Replay) { flight = LandFlight(replay) }

    /// Changes something and lets it move there.
    func change(_ how: (inout LandFlight) -> Void) { how(&flight); tell(); run() }
    private func tell() {
        let i = Int(flight.goal.rounded()), p = i >= Int(flight.replay.last) ? nil : i
        if p != place { place = p }
        if plays != (flight.clock != nil) { plays.toggle() }
        if open != flight.open.x { open = flight.open.x }
        if opened != flight.opened { opened = flight.opened }
    }

    /// Light or dark, whichever is read better at the worse of the two places; a near thing changes nothing.
    func glance(_ a: Double, _ b: Double) {
        let new = Self.light(over: a, b, now: dark)
        if new != dark { dark = new }
    }
    static func light(over a: Double, _ b: Double, now: Bool) -> Bool {
        let white = 1.05 / (max(a, b) + 0.05), black = (min(a, b) + 0.05) / 0.05
        return white > black * (now ? 0.85 : 1.15)
    }

    private func run() {
        guard link == nil, flight.step(0), shown else { return }
        let link = CADisplayLink(target: Beat(self), selector: #selector(Beat.tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }
    private func stop() {
        link?.invalidate(); link = nil
        #if DEBUG
        Pace.tell()
        #endif
    }
    private func tick(_ dt: Double) {
        #if DEBUG
        Pace.beat()
        #endif
        if !flight.step(min(dt, 0.05)) { stop() }
        tell()
    }

    /// A display link holds on to its target; this does not hold on to the mover.
    @MainActor private final class Beat: NSObject {
        weak var mover: LandMover?
        private var last: CFTimeInterval?
        init(_ m: LandMover) { mover = m }
        @objc func tick(_ link: CADisplayLink) {
            guard let mover else { link.invalidate(); return }
            defer { last = link.targetTimestamp }
            mover.tick(link.targetTimestamp - (last ?? link.timestamp))
        }
    }
}

#if DEBUG
/// -flight: how long the pictures took while something moved, printed when it rests.
enum Pace {
    @MainActor private static var last: CFTimeInterval?, gaps: [Double] = []
    /// Seconds on the GPU, from Metal's own thread.
    nonisolated static let gpu = OSAllocatedUnfairLock(initialState: [Double]())
    @MainActor static func beat() { let now = CACurrentMediaTime(); if let last { gaps.append(now - last) }; last = now }
    @MainActor static func tell() {
        defer { gaps = []; last = nil }
        let g = gpu.withLock { v in defer { v = [] }; return v }
        guard Dump.args.contains("-flight"), gaps.count > 20 else { return }
        func say(_ v: [Double]) -> String { let s = v.sorted(); return s.isEmpty ? "none" : String(format: "middle %.1f, 95 in 100 under %.1f, longest %.1f ms", s[s.count / 2] * 1000, s[s.count * 95 / 100] * 1000, s.last! * 1000) }
        print("pace: \(gaps.count) pictures; between two: \(say(gaps)); GPU: \(say(g))")
    }
}
#endif

/// A finished outing on its land, moved through by hand. Its numbers and words belong to the page.
struct ReplayLand: View {
    var place: Point
    var mover: LandMover
    var pins: [LandView.Pin] = []
    /// The page's window on the land, from the top of the screen, and where the way is kept on it and on the whole screen.
    var window: CGFloat
    var room = LandCamera.Room(), full = LandCamera.Room(y: 0.36...0.62)
    /// Kept free of photos: under the clock, and above the button on the page and on the whole screen.
    var clear = EdgeInsets(), foot: CGFloat = 0
    /// For VoiceOver: what is at the marker.
    var words = ""
    /// The finger went along the line from one point to another. `step`: VoiceOver asks for one more or one less.
    var slide: (Int, Int) -> Void
    var step: (Int) -> Void
    @State private var land: Land?
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        GeometryReader { g in
            let flight = mover.flight, camera = land == nil ? nil : flight.camera, shown = CGSize(width: g.size.width, height: window), line = points(shown, camera)
            let open = flight.open.x, part = window / max(1, g.size.height), low = window - clear.bottom + (g.size.height - foot - window + clear.bottom) * open
            ZStack {
                if let land, let camera {
                    let light = LandLight(at: flight.light, lat: place.lat, lon: place.lon, whole: true)
                    LinearGradient(stops: light.sky.map { .init(color: Color($0.colour), location: CGFloat($0.at) * (part + (1 - part) * open)) }, startPoint: .top, endPoint: .bottom)
                    LandSurface(land: land, camera: camera, light: light, edge: flight.edge(camera), quiet: false, together: true, part: Float(part), glance: { [mover] in mover.glance($0, $1) }).allowsHitTesting(false).id(ObjectIdentifier(land)).transition(.opacity)
                } else { Kit.paper }
                Canvas { c, size in
                    let over = ReplayLine(points: line.way, top: line.top, s: flight.s.x, pins: pins.map { ($0.index, $0.image) }, clear: clear.top...max(clear.top, low))
                    c.withCGContext { over.draw($0, size) }
                }
                .allowsHitTesting(false)
                // Without land there is nothing to turn: any finger draws along the way.
                TouchPad(draws: { camera == nil || LandTouch.onLine($0, line.way, at: mover.flight.s.x) }, on: { touched($0, line.way) }, reach: { mover.flight.held.reach })
            }
            .onChange(of: [g.size.width, g.size.height, window], initial: true) { mover.change { $0.frame(aspect: Float(shown.width / max(1, window)), room: room, full: full, part: Float(part)) } }
            .overlay(alignment: .top) { Color.clear.frame(height: window + (g.size.height - window) * open).accessibilityElement()
                .accessibilityLabel(land == nil ? "Your route" : "Your route on the land").accessibilityValue(said)
                .accessibilityAdjustableAction { step($0 == .increment ? 1 : -1) }.accessibilityAction(.escape) { mover.change { $0.close() } }
                .accessibilityIdentifier("land").allowsHitTesting(false) }
        }
        .clipped()
        .onChange(of: still, initial: true) { mover.change { $0.still = still } }
        .onAppear { mover.shown = true }.onDisappear { mover.shown = false }
        .task { await lay() }
    }

    /// The land from the phone or the network; where its finer ground is not here yet, that follows and comes in gently.
    private func lay() async {
        guard land?.ground.fine == nil else { return }
        let from = ContinuousClock.now, way = mover.flight.replay.points, span = Land.span(of: way + [place])
        for patient in [false, true] {
            guard let made = try? await Land.load(around: place.coordinate, span: span, route: way, patient: patient), !Task.isCancelled, let top = made.point(place) else { return }
            if patient, made.ground.fine == nil { return }
            let on = way.compactMap(made.point)
            guard on.count == way.count else { return }
            mover.change { $0.lay(on, place: top, ground: made.height) }
            #if DEBUG
            if Dump.args.contains("-flight") { print("the land after \(from.duration(to: .now)), fine: \(made.ground.fine != nil)") }
            #endif
            withAnimation(still ? nil : .easeOut(duration: 0.35)) { land = made }
            if made.ground.fine != nil { return }
        }
    }
    private func touched(_ touch: TouchPad.Touch, _ way: [CGPoint?]) {
        switch touch {
        case .down: mover.change { $0.grab() }
        case .draw(let p):
            guard let s = LandTouch.place(p, on: way, from: mover.flight.goal) else { return }
            let from = Int(mover.flight.goal.rounded()), to = Int(s.rounded())
            mover.change { $0.trace(to: s) }
            if from != to { slide(from, to) }
        case .drawn: mover.change { $0.lift() }
        case .turn(let d): mover.change { $0.turn(by: -d.x * 0.006, tilt: d.y * 0.004) }
        // Brought nearer, it opens to the whole screen under the same two fingers.
        case .pinch(let k): mover.change { if land != nil { $0.enter() }; $0.pinch(to: k) }
        case .leave(let v): mover.change { if $0.opened, LandTouch.closes(v) { $0.close() } else { $0.leave(turning: -v.x * 0.006) } }
        case .twice: mover.change { $0.reset() }
        }
    }
    private var said: String {
        #if DEBUG
        // -flight: where the camera and the marker are, for the UI tests.
        if Dump.args.contains("-flight") { let f = mover.flight, c = f.camera ?? LandCamera(); return String(format: "yaw %.3f pitch %.3f far %.1f s %.1f moves %d end %.1f fine %d open %.2f", c.yaw, c.pitch, c.distance, f.s.x, mover.moves ? 1 : 0, f.way.last.map { simd_distance($0, c.position) } ?? 0, land?.ground.fine == nil ? 0 : 1, f.open.x) }
        #endif
        return words
    }
    /// The way and the place on the view: over the land, or north up on paper where the land is not known.
    private func points(_ size: CGSize, _ camera: LandCamera?) -> (way: [CGPoint?], top: CGPoint?) {
        guard let camera, let land else {
            let all = LandView.flat(mover.flight.replay.points + [place], from: place, room: room, size: size)
            return (all.dropLast().map { $0 }, all.last)
        }
        let on = { (p: SIMD3<Float>) in camera.on(p, size) }
        return (mover.flight.way.map(on), land.point(place).flatMap(on))
    }
}

extension LandCamera {
    /// A point of the land on a view of this size; nil beside or behind the camera.
    func on(_ p: SIMD3<Float>, _ size: CGSize) -> CGPoint? {
        guard simd_dot(p - position, forward) > distance * 0.2, let q = project(p, aspect: Float(size.width / max(1, size.height))) else { return nil }
        return CGPoint(x: CGFloat(q.x) * size.width, y: CGFloat(q.y) * size.height)
    }
}

/// What a finger on the land means.
enum LandTouch {
    /// Let go with this speed, in points a second, it was thrown down: the whole screen closes. Slower, it was tilted.
    static func closes(_ v: CGPoint) -> Bool { v.y > 900 && v.y > 2 * abs(v.x) }
    /// Near enough to the line or the marker to draw along it.
    static func onLine(_ p: CGPoint, _ line: [CGPoint?], at s: Double) -> Bool {
        if let m = point(s, on: line), hypot(m.x - p.x, m.y - p.y) < 44 || hypot(m.x - p.x, m.y - 26 - p.y) < 44 { return true }
        return nearest(p, line, from: s, stay: 0).map { $0.gap < 32 } ?? false
    }
    /// The place on the line under the finger. On the way back along the same line it stays on the leg it is on: the
    /// nearest by position, then by time.
    static func place(_ p: CGPoint, on line: [CGPoint?], from s: Double) -> Double? { nearest(p, line, from: s, stay: 0.05)?.s }

    static func point(_ s: Double, on line: [CGPoint?]) -> CGPoint? {
        guard !line.isEmpty else { return nil }
        let i = min(max(0, Int(s)), line.count - 1), j = min(i + 1, line.count - 1), f = CGFloat(s - Double(i))
        guard let a = line[i], let b = line[j] else { return nil }
        return CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
    }
    private static func nearest(_ p: CGPoint, _ line: [CGPoint?], from s: Double, stay: Double) -> (s: Double, gap: CGFloat)? {
        var best: (s: Double, gap: CGFloat)?, least = Double.infinity
        for i in 0..<max(0, line.count - 1) {
            guard let a = line[i], let b = line[i + 1] else { continue }
            let d = CGPoint(x: b.x - a.x, y: b.y - a.y), l = d.x * d.x + d.y * d.y
            let f = l > 0 ? min(1, max(0, ((p.x - a.x) * d.x + (p.y - a.y) * d.y) / l)) : 0
            let gap = hypot(a.x + d.x * f - p.x, a.y + d.y * f - p.y), at = Double(i) + Double(f), cost = Double(gap) + abs(at - s) * stay
            if cost < least { least = cost; best = (at, gap) }
        }
        return best
    }
}

/// The way over the land, its marker and its photos, as they are drawn on the page and in a film.
struct ReplayLine {
    var points: [CGPoint?], top: CGPoint?
    /// Where the marker is.
    var s: Double
    var pins: [(index: Int, image: UIImage?)] = []
    /// Where photos and the flag may be, from top to bottom: not under the clock, nor under the button.
    var clear: ClosedRange<CGFloat> = -99...9_999

    private func seen(_ y: CGFloat) -> CGFloat { min(1, max(0, min(y - clear.lowerBound, clear.upperBound - y) / 14)) }

    func draw(_ c: CGContext, _ size: CGSize) {
        let dark = UIColor(Kit.accent).cgColor, orange = UIColor(LandView.route).cgColor, white = UIColor.white.cgColor
        c.setLineCap(.round); c.setLineJoin(.round)
        let last = Double(max(1, points.count - 1)), here = LandTouch.point(s, on: points), up = up
        func stroke(_ p: [CGPoint?], _ colour: CGColor, _ width: CGFloat) {
            var on = false
            for q in p { if let q { if on { c.addLine(to: q) } else { c.move(to: q) }; on = true } else { on = false } }
            c.setStrokeColor(colour); c.setLineWidth(width); c.strokePath()
        }
        func disc(_ p: CGPoint, _ r: CGFloat, _ fill: CGColor?, _ line: CGColor?, _ width: CGFloat = 2) {
            let box = CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
            if let fill { c.setFillColor(fill); c.fillEllipse(in: box) }
            if let line { c.setStrokeColor(line); c.setLineWidth(width); c.strokeEllipse(in: box) }
        }
        // Still to come: faint. Walked: full.
        let i = min(Int(s), points.count - 1), done = points.prefix(i + 1) + [here], rest = [here] + points.dropFirst(i + 1)
        if s < last {
            stroke(Array(rest), dark.copy(alpha: 0.35)!, 5); stroke(Array(rest), orange.copy(alpha: 0.5)!, 2.5)
        }
        stroke(Array(done), dark, 6); stroke(Array(done), orange, 3.5)
        if let top, seen(top.y - 20) > 0 {
            c.saveGState(); c.setAlpha(seen(top.y - 20)); defer { c.restoreGState() }
            c.move(to: top); c.addLine(to: CGPoint(x: top.x, y: top.y - 22)); c.addLine(to: CGPoint(x: top.x + 15, y: top.y - 16)); c.addLine(to: CGPoint(x: top.x, y: top.y - 10))
            c.setFillColor(white); c.setStrokeColor(dark); c.setLineWidth(2); c.drawPath(using: .fillStroke)
        }
        // The one at the marker last, over the others.
        for shown in photos(size).sorted(by: { $0.grown < $1.grown }) {
            let image = pins[shown.pin].image, box = shown.box, k = shown.grown
            guard let p = points[pins[shown.pin].index] else { continue }
            c.saveGState(); c.setAlpha(shown.dot); disc(p, 5, white, dark); c.restoreGState()
            guard let image, shown.seen > 0 else { continue }
            c.saveGState(); c.setAlpha(shown.seen); defer { c.restoreGState() }
            c.saveGState(); c.addPath(UIBezierPath(roundedRect: box, cornerRadius: 8 + 6 * k).cgPath); c.clip()
            let wide = max(box.width / image.size.width, box.width / image.size.height), w = image.size.width * wide, h = image.size.height * wide
            UIGraphicsPushContext(c); image.draw(in: CGRect(x: box.midX - w / 2, y: box.midY - h / 2, width: w, height: h)); UIGraphicsPopContext()
            c.restoreGState()
            c.addPath(UIBezierPath(roundedRect: box.insetBy(dx: 1, dy: 1), cornerRadius: 7 + 6 * k).cgPath); c.setStrokeColor(white); c.setLineWidth(2); c.strokePath()
        }
        guard let here else { return }
        if up > 0 {
            if let end = points.last ?? nil { disc(end, 5, dark, white) }
            // A small ring on the ground, seen as flat as the ground is; the trail runs through it.
            c.setStrokeColor(white); c.setLineWidth(2); c.strokeEllipse(in: CGRect(x: here.x - 9 * up, y: here.y - 5 * up, width: 18 * up, height: 10 * up))
            c.setFillColor(white); c.fill(CGRect(x: here.x - 1, y: here.y - 26 * up, width: 2, height: 26 * up))
        }
        let dot = CGPoint(x: here.x, y: here.y - 26 * up)
        disc(dot, 10, white, dark); disc(dot, 6, dark, nil)
    }

    /// Up on its stick on the way, down on the line at the end.
    private var up: CGFloat { let last = Double(max(1, points.count - 1)); return CGFloat(min(1, max(0, (last - s) / last * 40))) }
    /// The marker with its stick, and the room it needs.
    var marker: CGRect? { LandTouch.point(s, on: points).map { CGRect(x: $0.x - 11, y: $0.y - 26 * up - 11, width: 22, height: 26 * up + 11) } }

    struct Shown { var pin: Int, box: CGRect, grown: CGFloat, seen: CGFloat, dot: CGFloat }
    /// Where the photos are, and how much of each is seen. The one the marker comes to grows and is carried up over it; it
    /// goes back to its place once the marker is past. None ever lies on the marker.
    func photos(_ size: CGSize) -> [Shown] {
        let last = Double(max(1, points.count - 1)), here = LandTouch.point(s, on: points), marker = marker
        func soft(_ x: CGFloat) -> CGFloat { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }
        func gap(_ a: CGRect, _ b: CGRect) -> CGFloat { max(abs(a.midX - b.midX) - (a.width + b.width) / 2, abs(a.midY - b.midY) - (a.height + b.height) / 2) }
        var all: [Shown] = [], kept: [CGPoint] = []
        for (n, pin) in pins.enumerated() {
            guard points.indices.contains(pin.index), let p = points[pin.index] else { continue }
            let far = here.map { hypot($0.x - p.x, $0.y - p.y) } ?? 999
            // Near on the view, and on the same stretch of the way: eased in, so standing still by a photo does not snap it.
            let k = soft((0.12 - abs(s - Double(pin.index)) / last) / 0.04) * soft(1.25 - far / 48) * up
            func box(low: CGFloat) -> CGRect {
                let side = 28 + max(0, min(56, low - max(4, clear.lowerBound) - 28)) * k
                return CGRect(x: min(max(p.x, side / 2 + 8), size.width - side / 2 - 8) - side / 2, y: low - side, width: side, height: side)
            }
            var place = box(low: p.y - 10), seen: CGFloat = 1
            if let marker, let here {
                let past = p.y > here.y, held = !past || far < 40, beside = abs(place.midX - marker.midX) - (place.width + marker.width) / 2
                if held {
                    // As far up as it takes, the more the marker is under it.
                    let low = place.maxY + (min(place.maxY, marker.minY - 4) - place.maxY) * soft(1 - beside / 14)
                    place = box(low: low)
                }
                // Past it: gone for the moment it goes back down.
                if past { seen = max(min(1, abs(far - 40) / 8), min(1, max(0, (beside - 10) / 4))) }
                seen = min(seen, min(1, max(0, gap(place, marker) / 3)))
            }
            // Two photos at one place: the first, until the other has room.
            let close = kept.map { hypot($0.x - p.x, $0.y - p.y) }.min() ?? 99, free = min(1, max(0, (close - 26) / 10)) * self.seen(p.y)
            seen *= max(k, free) * self.seen(place.minY + 4)
            if max(k, free) > 0.5 { kept.append(p) }
            all.append(Shown(pin: n, box: place, grown: k, seen: seen, dot: max(k, free)))
        }
        // Nothing looks out from behind the large one.
        if let first = all.indices.max(by: { all[$0].grown < all[$1].grown }), all[first].grown > 0 {
            for i in all.indices where i != first { all[i].seen *= min(1, max(0, (gap(all[i].box, all[first].box) - 2) / 6)) }
        }
        return all
    }
}
