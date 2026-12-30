import MetalKit
import SwiftUI

/// What a medal is given for. Gold for a record or a first; every other outing of a kilometre or more is silver.
struct MedalReason: Equatable, Sendable {
    /// "Your longest hike". Nil for an outing that set no record.
    var record: String?
    var gold: Bool { record != nil }

    /// An outing as the rules see it.
    struct Past: Sendable { var id: UUID, kind: OutingKind, start: Date, metres: Double, climb: Double?, moving: Double }

    /// Only what was true on that day counts: a later record does not take the gold from an earlier one.
    init(_ run: Past, among all: [Past]) {
        let before = all.filter { $0.kind == run.kind && $0.id != run.id && $0.start < run.start && $0.metres >= Medal.least }
        func most(_ key: (Past) -> Double?) -> Bool { guard let mine = key(run), mine > 0 else { return false }; return before.allSatisfy { (key($0) ?? 0) < mine } }
        record = before.isEmpty ? (run.kind == .run ? tr("Your first run") : run.kind == .ride ? tr("Your first ride") : run.kind == .walk ? tr("Your first walk") : tr("Your first hike"))
            : most(\.metres) ? (run.kind == .run ? tr("Your longest run") : run.kind == .ride ? tr("Your longest ride") : run.kind == .walk ? tr("Your longest walk") : tr("Your longest hike"))
            : most(\.climb) ? tr("Your biggest climb")
            : most { $0.moving > 0 ? $0.metres / $0.moving : nil } ? (run.kind == .run ? tr("Your fastest run") : run.kind == .ride ? tr("Your fastest ride") : run.kind == .walk ? tr("Your fastest walk") : tr("Your fastest hike")) : nil
    }
    init(record: String?) { self.record = record }
    @MainActor static func of(_ run: Run, in outings: Outings) -> MedalReason {
        MedalReason(.init(id: run.id, kind: OutingKind(rawValue: run.mode) ?? .hike, start: run.start, metres: run.metres, climb: run.climb, moving: run.seconds),
                    among: outings.all().map { .init(id: $0.id, kind: $0.kind, start: $0.start, metres: $0.metres, climb: $0.climb, moving: $0.moving) })
    }
}

/// The medal of one outing: its way engraved in the land it went over.
@MainActor enum Medal {
    /// A way worth engraving, in metres.
    nonisolated static let least = 1_000.0
    nonisolated static func earned(_ run: Run) -> Bool { run.metres >= least && run.way().count > 2 }

    private static var struck: [(key: String, stamp: MedalStamp, line: [SIMD2<Float>], land: Bool)] = []

    struct Made { var stamp: MedalStamp, line: [SIMD2<Float>], land: Bool }

    /// `ends`: the first and last 200 m are on it. `named`: the place is. Both are off only for a picture that is shared.
    static func make(_ run: Run, _ plan: Plan, _ why: MedalReason, ends: Bool = true, named: Bool = true) async -> Made? {
        let key = "\(run.id) \(ends) \(named) \(why.record ?? "")"
        if let i = struck.firstIndex(where: { $0.key == key }) { return Made(stamp: struck[i].stamp, line: struck[i].line, land: struck[i].land) }
        guard let press = MedalPress.shared else { return nil }
        let place = Point(lat: plan.lat, lon: plan.lon), whole = run.way().compactMap { run.samples[$0].point }
        let way = ReplayFilm.part(run, run.way(500), ends: ends).compactMap { run.samples[$0].point }
        guard way.count > 1 else { return nil }
        // The same land as the page of the outing, so it is on the phone already.
        let land = try? await Land.load(around: place.coordinate, span: Land.span(of: whole + [place]), route: whole)
        let kind = OutingKind(rawValue: run.mode) ?? .hike, profile = run.profile().map { ($0.x, $0.y) }
        let foot = run.start.formatted(.dateTime.day().month(.wide).year())
        let small = [Say.distance(run.metres), run.climb.flatMap { $0 >= 1 ? tr("\(Say.height($0)) climbed") : nil }].compactMap { $0 }.joined(separator: " · ")
        let top = named ? plan.placeName : kind.name, large = clock(run.seconds), ground = land?.ground
        let die = await Task.detached(priority: .userInitiated) { () -> MedalDie in
            var d = Self.die(way: way.map { $0.offset(from: place) }, ground: ground.map { g in { g.height($0, $1) } })
            d.profile = Self.even(profile)
            d.top = top; d.foot = foot; d.large = large; d.small = small; d.why = why.record ?? kind.name; d.gold = why.gold
            return d
        }.value
        guard let stamp = await press.strike(die) else { return nil }
        struck = struck.suffix(3) + [(key, stamp, die.way, !die.land.isEmpty)]
        return Made(stamp: stamp, line: die.way, land: !die.land.isEmpty)
    }

    /// The way and the land in the coin's own measure. `ground` gives a height for metres east and south of the place.
    nonisolated static func die(way: [(x: Double, y: Double)], ground: ((Float, Float) -> Float)?) -> MedalDie {
        var d = MedalDie()
        guard let a = way.map(\.x).min(), let b = way.map(\.x).max(), let c = way.map(\.y).min(), let e = way.map(\.y).max() else { return d }
        let mx = (a + b) / 2, my = (c + e) / 2
        // The farthest point from the middle lies well inside the ring of words.
        let far = max(120, way.map { hypot($0.x - mx, $0.y - my) }.max() ?? 0), metres = far / 0.55
        d.way = tidy(way.map { SIMD2(Float(($0.x - mx) / metres), Float(($0.y - my) / metres)) })
        guard let ground else { return d }
        let n = 384
        var z = [Float](repeating: 0, count: n * n), low = Float.infinity, high = -Float.infinity
        for j in 0..<n {
            let v = 1 - (Float(j) + 0.5) / Float(n) * 2
            for i in 0..<n {
                let u = (Float(i) + 0.5) / Float(n) * 2 - 1
                guard u * u + v * v < 0.56 else { continue }
                let h = ground(Float(mx) + u * Float(metres), -(Float(my) + v * Float(metres)))
                z[j * n + i] = h
                if u * u + v * v < 0.42 { low = min(low, h); high = max(high, h) }
            }
        }
        // Level ground stays level: it is not blown up into hills.
        guard high - low > 8 else { return d }
        let tall = max(high - low, Float(metres) * 0.09)
        d.landSide = n
        // Ridges and gullies a little stronger than they are, as on any relief this shallow.
        let part = z.map { max(0, ($0 - low) / tall) }, soft = Land.soft(part, width: n, by: 9)
        d.land = zip(part, soft).map { min(1.15, max(-0.1, $0 + 0.7 * ($0 - $1))) }
        return d
    }

    /// Without the shaking of a GPS, which a groove this wide would show as a blot.
    nonisolated static func tidy(_ p: [SIMD2<Float>]) -> [SIMD2<Float>] {
        guard p.count > 4 else { return p }
        // Even small steps first: a way of few points would keep a corner at each.
        var along: [Float] = [0]; for i in 1..<p.count { along.append(along[i - 1] + simd_distance(p[i - 1], p[i])) }
        guard let all = along.last, all > 1e-6 else { return p }
        let n = max(160, p.count); var i = 0
        var out = (0..<n).map { k -> SIMD2<Float> in
            let s = all * Float(k) / Float(n - 1)
            while i < p.count - 2, along[i + 1] < s { i += 1 }
            return mix(p[i], p[i + 1], t: min(1, max(0, (s - along[i]) / max(1e-9, along[i + 1] - along[i]))))
        }
        for _ in 0..<12 { let q = out; for i in 1..<(q.count - 1) { out[i] = q[i - 1] * 0.25 + q[i] * 0.5 + q[i + 1] * 0.25 } }
        return out
    }
    /// The height line at even steps of distance.
    nonisolated static func even(_ p: [(Double, Double)], _ n: Int = 160) -> [Float] {
        guard p.count > 2 else { return [] }
        var i = 0
        return (0..<n).map { k in
            let x = Double(k) / Double(n - 1)
            while i < p.count - 2, p[i + 1].0 < x { i += 1 }
            let a = p[i], b = p[i + 1], t = b.0 > a.0 ? min(1, max(0, (x - a.0) / (b.0 - a.0))) : 0
            return Float(a.1 + (b.1 - a.1) * t)
        }
    }

    /// A small picture of it.
    static func image(_ made: Made, side: CGFloat, scale: CGFloat = 3, pose: MedalPose = MedalPose()) async -> UIImage? {
        await MedalPress.shared?.still(made.stamp, pose, side: Int(side * scale)).map { UIImage(cgImage: $0, scale: scale, orientation: .up) }
    }
}

/// A medal drawn as it is held now. Drawn again only when that changes.
struct MedalSurface: UIViewRepresentable {
    var stamp: MedalStamp, pose: MedalPose
    /// Moving: two rays for a point are enough.
    var moves = false

    func makeUIView(context: Context) -> MTKView {
        let v = MTKView(frame: .zero, device: MedalPress.shared?.device)
        v.isPaused = true; v.enableSetNeedsDisplay = true; v.delegate = context.coordinator
        v.colorPixelFormat = .bgra8Unorm; v.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0); v.isOpaque = false
        (v.layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        v.isUserInteractionEnabled = false; v.presentsWithTransaction = true
        return v
    }
    func updateUIView(_ v: MTKView, context: Context) {
        let c = context.coordinator
        guard c.pose != pose || c.stamp !== stamp || c.moves != moves else { return }
        c.pose = pose; c.stamp = stamp; c.moves = moves
        v.setNeedsDisplay()
    }
    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor final class Coordinator: NSObject, MTKViewDelegate {
        var pose: MedalPose?, stamp: MedalStamp?, moves = false
        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { view.setNeedsDisplay() }
        func draw(in view: MTKView) {
            guard let stamp, let pose, let press = MedalPress.shared, view.drawableSize.width > 0, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable, let buffer = press.queue.makeCommandBuffer() else { return }
            press.draw(stamp, pose, width: Int(view.drawableSize.width), height: Int(view.drawableSize.height), fine: !moves, into: pass, buffer)
            // In the same moment as the line drawn over it.
            buffer.commit(); buffer.waitUntilScheduled(); drawable.present()
        }
    }
}
