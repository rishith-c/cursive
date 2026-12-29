import Accelerate
import CoreLocation
import MetalKit
import SwiftUI

/// Where the land is looked at from, and where a point of it falls on the screen. The route, its marker and the photos are
/// drawn over the land with this, so one set of points draws the line, takes the finger and holds the pins.
/// x is east, y is up, z is south, in grains (`Land.grain`).
struct LandCamera: Equatable {
    /// The part of the view the route is kept in, 0 to 1 both ways.
    struct Room: Equatable { var x: ClosedRange<Float> = 0.1...0.88, y: ClosedRange<Float> = 0.3...0.62 }
    static let view: Float = 16 * .pi / 180            // up and down: long, so far hills stay large
    /// How far down the camera looks when nobody tilts it.
    static let tilt: Float = 0.5

    var target = SIMD3<Float>(0, 0, 0), distance: Float = 10, yaw: Float = 0, pitch = LandCamera.tilt

    var forward: SIMD3<Float> { [-sin(yaw) * cos(pitch), -sin(pitch), -cos(yaw) * cos(pitch)] }
    var right: SIMD3<Float> { [cos(yaw), 0, -sin(yaw)] }
    var up: SIMD3<Float> { simd_cross(right, forward) }
    var position: SIMD3<Float> { target - forward * distance }
    /// Away from the viewer along the ground.
    var away: SIMD3<Float> { [-sin(yaw), 0, -cos(yaw)] }

    /// 0 to 1 across and down; nil behind the camera.
    func project(_ p: SIMD3<Float>, aspect: Float) -> SIMD2<Float>? {
        let v = p - position, depth = simd_dot(v, forward)
        guard depth > 0.01 else { return nil }
        let half = tan(Self.view / 2) * depth
        return [0.5 + simd_dot(v, right) / (2 * half * aspect), 0.5 - simd_dot(v, up) / (2 * half)]
    }
    /// The same as a matrix, for Metal.
    func matrix(aspect: Float) -> simd_float4x4 {
        let t = tan(Self.view / 2), near = distance * 0.2, far = distance * 4, f = forward, r = right / (t * aspect), u = up / t, p = position, k = far / (far - near)
        return simd_float4x4(rows: [SIMD4(r, -simd_dot(r, p)), SIMD4(u, -simd_dot(u, p)), SIMD4(f * k, (-simd_dot(f, p) - near) * k), SIMD4(f, -simd_dot(f, p))])
    }

    /// The view from `yaw` that keeps every point inside `room`, as close as possible but not closer than `nearest`.
    static func fit(_ points: [SIMD3<Float>], yaw: Float, pitch: Float = tilt, aspect: Float, room: Room, nearest: Float) -> LandCamera {
        var c = LandCamera(yaw: yaw, pitch: pitch)
        guard let first = points.first else { return c }
        let ends = points.reduce((first, first)) { (simd_min($0.0, $1), simd_max($0.1, $1)) }
        c.target = (ends.0 + ends.1) / 2
        c.distance = nearest * 4
        // Each round moves the camera to put the points in the middle of the room, then in or out to fill it.
        for _ in 0..<24 {
            let seen = points.compactMap { c.project($0, aspect: aspect) }
            guard seen.count == points.count, let one = seen.first else { c.distance *= 1.5; continue }
            let (lo, hi) = seen.reduce((one, one)) { (simd_min($0.0, $1), simd_max($0.1, $1)) }
            let size = SIMD2<Float>(room.x.upperBound - room.x.lowerBound, room.y.upperBound - room.y.lowerBound)
            let grow = max((hi.x - lo.x) / size.x, (hi.y - lo.y) / size.y)
            let off = (lo + hi) / 2 - SIMD2<Float>(room.x.lowerBound + room.x.upperBound, room.y.lowerBound + room.y.upperBound) / 2
            let half = tan(view / 2) * c.distance
            c.target += c.right * (off.x * 2 * half * aspect) - c.up * (off.y * 2 * half)
            c.distance = max(nearest, c.distance * max(0.3, grow))
        }
        return c
    }

    /// The side to look from so the way runs from the lower left to the upper right.
    static func yaw(from a: SIMD3<Float>, to b: SIMD3<Float>) -> Float {
        let d = b - a
        guard simd_length(SIMD2<Float>(d.x, d.z)) > 0.001 else { return 0 }
        // Heading of the way, less a third of a right angle: mostly across, a little away.
        return atan2(-d.z, d.x) - 0.55
    }
}

/// The light of an hour: where the sun really stands, and how warm the air is.
struct LandLight: Equatable {
    /// Toward the sun: east, up, south.
    var sun: SIMD3<Float>
    /// 1 with the sun near the horizon, 0 in plain day.
    var warm: Float
    /// Where it stands with nothing held back, for the shadows: east, how steep (the tangent of its height), south. Below
    /// the horizon it is negative, and only a summit that looks over the edge still has light.
    var cast: SIMD3<Float>
    /// How much of the shadows is drawn, and how far the day is gone: 1 well before sunrise.
    var shadow: Float, dusk: Float = 0
    /// The share of the sky covered, from a forecast only.
    var grey: Float = 0

    /// `whole`: the hour as it was, dark before sunrise. Without it the slopes have light at any hour, as in the approved
    /// picture: for a page that shows a place, not a time.
    init(at date: Date, lat: Double, lon: Double, whole: Bool = false) {
        let s = Sun.position(at: date, lat: lat, lon: lon)
        // Never lower than 14 degrees, as in the approved picture, so the slopes can be read before dawn too; and never
        // higher than 40, where every slope would look the same.
        let alt = Float(min(40, max(14, s.altitude)) * .pi / 180), az = Float(s.azimuth * .pi / 180)
        sun = [cos(alt) * sin(az), sin(alt), -cos(alt) * cos(az)]
        let t = Float(min(1, max(0, (s.altitude - 5) / 15)))
        warm = 1 - t * t * (3 - 2 * t)
        cast = [sin(az), Float(tan(min(80, s.altitude) * .pi / 180)), -cos(az)]
        func part(_ a: Double, _ b: Double) -> Float { let t = Float(min(1, max(0, (s.altitude - a) / (b - a)))); return t * t * (3 - 2 * t) }
        shadow = whole ? 1 : part(0, 3)
        if whole { dusk = 1 - part(-9, 1.5); warm *= part(-10, -1) }
    }

    /// The sky from the top of the view down, light enough for ink at 7:1 at any hour (a19-mountain.js; the day is the
    /// same blue without the peach). Far hills dissolve into `far`.
    var sky: [(at: Float, colour: SIMD3<Float>)] {
        func mix(_ day: SIMD3<Float>, _ dawn: SIMD3<Float>) -> SIMD3<Float> { simd_mix(day, dawn, [warm, warm, warm]) }
        return [(0, [0.80, 0.875, 0.925]), (0.24, mix([0.87, 0.925, 0.95], [1, 0.88, 0.82])), (0.45, mix([0.9, 0.94, 0.95], [1, 0.82, 0.68]))]
            .map { stop in (stop.0, simd_mix(stop.1, Self.night[stop.0 == 0 ? 0 : stop.0 < 0.3 ? 1 : 2], SIMD3(repeating: dusk))) }
            .map { ($0.0, pale($0.1)) }
    }
    /// Under cloud a colour keeps its lightness and loses most of its hue.
    private func pale(_ c: SIMD3<Float>) -> SIMD3<Float> { simd_mix(c, simd_dot(c, [0.213, 0.715, 0.072]) * [0.985, 1, 1.01], SIMD3(repeating: grey * 0.8)) }
    var far: SIMD3<Float> { pale(simd_mix(simd_mix([0.80, 0.875, 0.915], [0.99, 0.78, 0.62], [warm, warm, warm]), [0.70, 0.73, 0.77], SIMD3(repeating: dusk))) }
    /// The sky before sunrise, from the top down: as dark as ink at 7:1 allows.
    private static let night: [SIMD3<Float>] = [[0.57, 0.65, 0.73], [0.70, 0.74, 0.78], [0.88, 0.80, 0.76]]
    /// What a lit ridge turns to.
    var rim: SIMD4<Float> { simd_mix(SIMD4(0.90, 0.88, 0.74, 0.34), SIMD4(0.98, 0.61, 0.32, 0.59), SIMD4(repeating: warm)) }
    /// A paused outing: a fifth of the colour, a little brighter.
    static func quiet(_ c: SIMD3<Float>) -> SIMD3<Float> { let g = simd_dot(c, [0.213, 0.715, 0.072]); return simd_min(simd_mix([g, g, g], c, [0.22, 0.22, 0.22]) * 1.14, [1, 1, 1]) }
}

/// The measured ground around a place: wide, and finer near it. In metres east and south of the place.
struct LandGround: Sendable {
    let wide: HeightGrid, fine: HeightGrid?
    /// 1 where the sea is, in the cells of `wide`. Nil away from any sea.
    var sea: HeightGrid?
    static func half(_ g: HeightGrid) -> Float { Float(g.width - 1) / 2 * Float(g.spacing) }
    /// How much of the finer ground counts here: all of it near the place, none at its edge.
    func part(_ x: Float, _ z: Float) -> Float {
        guard let fine else { return 0 }
        let h = Self.half(fine), t = min(1, max(0, (h - max(abs(x), abs(z))) / (h * 0.25)))
        return t * t * (3 - 2 * t)
    }
    func height(_ x: Float, _ z: Float) -> Float {
        func at(_ g: HeightGrid) -> Float {
            let h = Self.half(g), s = Float(g.spacing)
            return g.sample(Double((min(max(x, -h), h) + h) / s), Double((min(max(z, -h), h) + h) / s))
        }
        let k = part(x, z)
        guard k > 0, let fine else { return at(wide) }
        return k >= 1 ? at(fine) : at(wide) * (1 - k) + at(fine) * k
    }
    /// 1 on the sea, 0 on land, and in between along the shore.
    func water(_ x: Float, _ z: Float) -> Float {
        guard let sea, height(x, z) < 1 else { return 0 }
        let h = Self.half(sea), s = Float(sea.spacing)
        return sea.sample(Double((min(max(x, -h), h) + h) / s), Double((min(max(z, -h), h) + h) / s))
    }
    /// How steep the steepest tenth of the ground is, this near the middle.
    func steep(within reach: Float) -> Float {
        let s = Float(wide.spacing), m = wide.width / 2, n = min(m - 1, max(2, Int(reach / s)))
        var all: [Float] = []
        for y in stride(from: m - n, through: m + n, by: 2) { for x in stride(from: m - n, through: m + n, by: 2) {
            all.append(simd_length(SIMD2(wide.at(x + 1, y) - wide.at(x - 1, y), wide.at(x, y + 1) - wide.at(x, y - 1))) / (2 * s))
        } }
        all.sort()
        return max(0.05, all[all.count * 9 / 10])
    }
    /// Where the lines of the mesh run, one way: close together between `a` and `b`, then wider and wider to the edge.
    static func lines(_ a: Float, _ b: Float, step: Float, wide: Float, to edge: Float) -> [Float] {
        let n = max(1, Int(((b - a) / step).rounded(.up))), inner = (0...n).map { a + (b - a) * Float($0) / Float(n) }
        func out(_ from: Float) -> [Float] {
            var all: [Float] = [], x = from, d = step
            while x < edge { d = min(wide, d * 1.07); x += d; all.append(min(x, edge)) }
            return all
        }
        return out(-a).reversed().map { -$0 } + inner + out(b)
    }
}

/// The sea. The elevation goes on down to its floor, so the water is laid over it here.
enum Sea {
    /// Land below the sea that no sea reaches: Death Valley, the Salton Trough, the Dead Sea, Turpan, the Danakil, the Qattara
    /// and the Caspian shore. South, west, north, east.
    private static let dry: [(Double, Double, Double, Double)] = [(35.5, -117.4, 37.2, -116.2), (32.4, -116.4, 33.9, -115), (29.5, 35, 33.2, 36), (42.2, 87.8, 43.2, 90.5), (13, 40, 15, 41.5), (28.5, 25.5, 30.8, 29), (36, 46, 50, 56)]

    /// Lays the sea flat and says where it is. Water is what lies below 0 and is joined to a place deeper than five metres:
    /// a polder behind its dike is not.
    static func flood(_ g: inout HeightGrid) -> HeightGrid? {
        let n = 256 * pow(2, Double(g.zoom)), m = Double(g.width - 1) / 2 * g.step
        let lon = (g.originX + m) / n * 360 - 180, lat = atan(sinh(.pi * (1 - 2 * (g.originY + m) / n))) * 180 / .pi
        guard g.low < -5, !dry.contains(where: { lat > $0.0 && lon > $0.1 && lat < $0.2 && lon < $0.3 }) else { return nil }
        var wet = [Float](repeating: 0, count: g.values.count), edge = g.values.indices.filter { g.values[$0] < -5 }
        for i in edge { wet[i] = 1 }
        while let i = edge.popLast() {
            let x = i % g.width
            for k in [x > 0 ? i - 1 : i, x < g.width - 1 ? i + 1 : i, i - g.width, i + g.width] where wet.indices.contains(k) && wet[k] == 0 && g.values[k] < 0.4 { wet[k] = 1; edge.append(k) }
        }
        for i in wet.indices where wet[i] == 1 { g.values[i] = 0 }
        var sea = g; sea.values = Land.soft(wet, width: g.width, by: 0.9)
        return sea
    }
    /// The closer ground by the same sea: nothing below it.
    static func level(_ g: HeightGrid) -> HeightGrid { var g = g; g.values = g.values.map { max(0, $0) }; return g }
}

/// The land around one place: measured elevation as a mesh, drawn by the approved picture's shader
/// (prototypes/gems/a19-mountain.js) in Metal. Its sizes are all in grains, a 55th of the outing, so a short walk and a
/// long ride look alike. In the United States real photos from the air lie on it; elsewhere it is painted, and the tree
/// grain is a drawing style, not a map of trees.
@MainActor final class Land {
    /// The height is drawn up to twice the width: gentle hills need it, and walls as steep as Yosemite's do not.
    let rise: Float
    let ground: LandGround
    /// Metres in one grain.
    let grain: Float
    /// The heights between which the slopes turn from pine to stone.
    let low: Float, high: Float
    /// Metres between two contour lines; every fifth is stronger.
    let interval: Float
    fileprivate let vertices: MTLBuffer, indices: MTLBuffer, count: Int, points: Int
    /// The heights for the shadows, and what they give at each vertex: how open the ground is to the sky, once, and whether
    /// the sun reaches it, again whenever the sun has moved.
    fileprivate let heights: [MTLBuffer], open: MTLBuffer, sunlit: MTLBuffer, size: LandSize
    fileprivate var opened = false, cast: SIMD3<Float>?
    /// The ground from above, as wide as the hills are seen and closer around the way. Nil until it has come, and where
    /// nobody has photographed it.
    fileprivate(set) var photos: Photos?
    struct Photos { let wide: MTLTexture, close: MTLTexture, reach: SIMD2<Float> }
    private let place: CLLocationCoordinate2D, span: Double
    private var coming: Task<Void, Never>?
    /// The photos of the last two outings: the land is made again when its finer heights have come, and they stay on it.
    private static var seen: [(key: String, photos: Photos)] = []
    private var key: String { "\(place.latitude) \(place.longitude) \(span)" }

    /// `around` is the place of the plan, never where the person is: the elevation comes over the network, tile by tile.
    /// `span` is how far the outing goes, in metres. `fine`: also the closer ground around the place, for a view that comes near; `patient`: however long that takes.
    static func load(around c: CLLocationCoordinate2D, span: Double, route: [Point], fine: Bool = true, patient: Bool = false) async throws -> Land {
        let key = "\(c.latitude) \(c.longitude) \(span) \(route.count) \(fine)"
        if let i = kept.firstIndex(where: { $0.key == key }) { return kept[i].land }
        // The hills behind and before the route, as wide as they are seen.
        let metres = span * 5.6, cell = metres / 420
        let zoom = min(15, max(9, Int(log2(Relief.metresPerPixel(lat: c.latitude, zoom: 0) / cell).rounded())))
        let close = fine ? Self.close(around: c, span: span) : nil
        var grid = try await Relief.grid(around: c, metres: metres, zoom: zoom, cells: 420)
        let sea = Sea.flood(&grid)
        // Bumps smaller than a grain are left out, as on any map at this scale: the hills keep their shape and height.
        grid.values = soft(grid.values, width: grid.width, by: span / 55 / grid.spacing)
        // On the phone already: always. Over the network: only if it is quick.
        var near: HeightGrid?
        if let close { let (m, z) = closer(c, span); near = patient || Relief.has(around: c, metres: m, zoom: z) ? await close.value : await soon(close, within: .seconds(0.8)) }
        let land = try await Land(ground: LandGround(wide: grid, fine: near.map { sea == nil ? $0 : Sea.level($0) }, sea: sea), span: span, place: c, route: route)
        // Without its closer ground it is made again next time, when there may be a signal.
        if near != nil || !fine { kept = kept.suffix(1) + [(key, land)] }
        return land
    }
    /// The finer tiles, chosen by the place and the size of the outing alone, so that asking for them tells nobody where the
    /// person went. They go on loading when nobody waits any more, and are there the next time.
    nonisolated private static func close(around c: CLLocationCoordinate2D, span: Double) -> Task<HeightGrid?, Never> {
        let (metres, zoom) = closer(c, span)
        return Task.detached {
            guard var g = try? await Relief.grid(around: c, metres: metres, zoom: zoom, cells: 640), g.high - g.low > 3 else { return nil }
            g.values = soft(g.values, width: g.width, by: max(0.6, span / 55 * 0.34 / g.spacing))
            return g
        }
    }
    nonisolated private static func closer(_ c: CLLocationCoordinate2D, _ span: Double) -> (metres: Double, zoom: Int) {
        (span * 2.2, min(15, max(9, Int(log2(Relief.metresPerPixel(lat: c.latitude, zoom: 0) / (span / 300)).rounded()))))
    }
    /// What a task finds, if it does so soon: the picture does not wait for its details.
    nonisolated private static func soon(_ task: Task<HeightGrid?, Never>, within: Duration) async -> HeightGrid? {
        let (all, on) = AsyncStream<HeightGrid?>.makeStream()
        let found = Task { on.yield(await task.value) }, late = Task { try? await Task.sleep(for: within); on.yield(nil) }
        defer { found.cancel(); late.cancel() }
        for await g in all { return g }
        return nil
    }

    /// How far an outing goes, in steps of about 1.4 times, so the land is fetched again only when it has outgrown it.
    nonisolated static func span(of p: [Point]) -> Double {
        guard p.count > 1 else { return 1_000 }
        let o = p.map { $0.offset(from: p[p.count - 1]) }, x = o.map(\.x), y = o.map(\.y)
        let far = max(x.max()! - x.min()!, y.max()! - y.min()!)
        return 500 * pow(2, min(14, max(0, (2 * log2(far / 500)).rounded(.up))) / 2)
    }

    /// The last two, so a place and an outing there do not each make the same land again.
    private static var kept: [(key: String, land: Land)] = []

    /// Lays photos of the ground over the land, if there are any: once, whoever asks first. Until then, without a signal and
    /// where nobody took any, the land is painted. As with the heights, only the place and the size of the outing are told.
    func photograph() async {
        guard photos == nil, Aerial.covers(place) else { return }
        if coming == nil { coming = Task { await fetch() } }
        await coming?.value
        // Without a signal it is tried again by whoever asks next.
        if photos == nil { coming = nil }
    }
    private func fetch() async {
        func zoom(_ metres: Double, _ pixels: Double) -> Int { min(Aerial.finest, max(8, Int(log2(Relief.metresPerPixel(lat: place.latitude, zoom: 0) * pixels / metres).rounded()))) }
        let far = span * 5.6, near = span * 2.2
        async let a = Aerial.square(around: place, metres: far, zoom: zoom(far, 1_300)), b = Aerial.square(around: place, metres: near, zoom: zoom(near, 2_300))
        guard let wide = await a, let gpu = LandGPU.shared, let w = gpu.texture(wide) else { return }
        // Without the closer one the wide one is drawn everywhere.
        let close = await b, c = close.flatMap(gpu.texture)
        let made = Photos(wide: w, close: c ?? w, reach: [Float(wide.half) / grain, c == nil ? 0 : Float(close!.half) / grain])
        photos = made; Self.seen = Self.seen.filter { $0.key != key }.suffix(1) + [(key, made)]
    }

    init(ground: LandGround, span: Double, place: CLLocationCoordinate2D, route: [Point]) async throws {
        let grain = Float(span / 55)
        let made = await Task.detached { Self.build(ground, grain: grain, span: Float(span), place: place, route: route) }.value
        // A tile without data is all one height; nothing is drawn rather than a made-up plain.
        guard made.high - made.low > 3, let gpu = LandGPU.shared else { throw URLError(.resourceUnavailable) }
        func buffer<T>(_ a: [T]) throws -> MTLBuffer {
            guard let b = gpu.device.makeBuffer(bytes: a, length: a.count * MemoryLayout<T>.stride) else { throw URLError(.resourceUnavailable) }
            return b
        }
        self.ground = ground; self.grain = grain; rise = made.rise; self.place = place; self.span = span; low = made.low; high = max(made.high, made.low + Float(max(40, span * 0.05)))
        let climb = high - low
        interval = [2, 5, 10, 20, 25, 50, 100, 200].min { abs(climb / $0 - 24) < abs(climb / $1 - 24) }!
        vertices = try buffer(made.vertices); indices = try buffer(made.indices); count = made.indices.count; points = made.vertices.count / 2
        let near = ground.fine ?? ground.wide
        heights = [try buffer(ground.wide.values), try buffer(near.values)]
        guard let open = gpu.device.makeBuffer(length: points * 4), let sunlit = gpu.device.makeBuffer(length: points * 4) else { throw URLError(.resourceUnavailable) }
        self.open = open; self.sunlit = sunlit
        size = LandSize(wide: Int32(ground.wide.width), fine: ground.fine == nil ? 0 : Int32(near.width), wideStep: Float(ground.wide.spacing), fineStep: Float(near.spacing), grain: grain, span: Float(span), count: Int32(points))
        photos = Self.seen.first { $0.key == key }?.photos
    }

    /// A Gaussian blur, `by` cells wide; past the edge it is the edge's.
    nonisolated static func soft(_ z: [Float], width w: Int, by sigma: Double) -> [Float] {
        let h = z.count / w, r = Int((sigma * 2.5).rounded(.up)), k = (-r...r).map { Float(exp(-Double($0 * $0) / 2 / sigma / sigma)) }, sum = k.reduce(0, +)
        let part = k.map { $0 / sum }
        // Each line gets its ends repeated; a line of the turned picture is a column.
        func lines(_ z: [Float], _ w: Int, _ h: Int) -> [Float] {
            var out = [Float](repeating: 0, count: w * h)
            for y in 0..<h {
                let row = z[(y * w)..<(y * w + w)], long = [Float](repeating: row.first!, count: r) + row + [Float](repeating: row.last!, count: r)
                out.withUnsafeMutableBufferPointer { vDSP_conv(long, 1, part, 1, $0.baseAddress! + y * w, 1, vDSP_Length(w), vDSP_Length(part.count)) }
            }
            return out
        }
        func turned(_ z: [Float], _ w: Int, _ h: Int) -> [Float] { var t = z; vDSP_mtrans(z, 1, &t, 1, vDSP_Length(w), vDSP_Length(h)); return t }
        return turned(lines(turned(lines(z, w, h), w, h), h, w), h, w)
    }

    /// A vertex is east and south in grains and the height in metres between them; then its slope both ways, how far it lies
    /// below the land around it, in metres, and 1 on the sea.
    nonisolated private static func build(_ g: LandGround, grain: Float, span: Float, place: CLLocationCoordinate2D, route: [Point]) -> (vertices: [SIMD4<Float>], indices: [UInt32], low: Float, high: Float, rise: Float) {
        // Flat land everywhere is a missing tile.
        guard g.wide.high - g.wide.low > 3 else { return ([], [], 0, 0, 1) }
        let here = Point(lat: place.latitude, lon: place.longitude), way = route.map { Self.metres($0, g.wide) } + [Self.metres(here, g.wide)]
        let edge = LandGround.half(g.wide), far = Float(g.wide.spacing) * 1.3
        func axis(_ v: [Float]) -> [Float] {
            guard let f = g.fine else { return LandGround.lines(-span / 2, span / 2, step: Float(g.wide.spacing), wide: far, to: edge) }
            let most = LandGround.half(f), a = max(-most, v.min()! - span * 0.35), b = min(most, v.max()! + span * 0.35)
            return LandGround.lines(a, b, step: max(Float(f.spacing), (b - a) / 400), wide: far, to: edge)
        }
        let xs = axis(way.map(\.x)), zs = axis(way.map(\.y)), w = xs.count, h = zs.count
        let around = HeightGrid(width: g.wide.width, height: g.wide.height, spacing: g.wide.spacing, values: soft(g.wide.values, width: g.wide.width, by: Double(grain) * 3.5 / g.wide.spacing), originX: 0, originY: 0, step: 1, zoom: 0)
        let broad = LandGround(wide: around, fine: nil), near = Float((g.fine ?? g.wide).spacing), coarse = Float(g.wide.spacing)
        var v = [SIMD4<Float>](repeating: .zero, count: w * h * 2)
        v.withUnsafeMutableBufferPointer { v in
            nonisolated(unsafe) let v = v
            DispatchQueue.concurrentPerform(iterations: h) { j in
                for i in 0..<w {
                    let x = xs[i], z = zs[j], y = g.height(x, z), e = coarse + (near - coarse) * g.part(x, z)
                    v[(j * w + i) * 2] = [x / grain, y, z / grain, 0]
                    v[(j * w + i) * 2 + 1] = [(g.height(x + e, z) - g.height(x - e, z)) / (2 * e), (g.height(x, z + e) - g.height(x, z - e)) / (2 * e), broad.height(x, z) - y, g.water(x, z)]
                }
            }
        }
        var i: [UInt32] = []; i.reserveCapacity((w - 1) * (h - 1) * 6)
        for y in 0..<(h - 1) { for x in 0..<(w - 1) { let a = UInt32(y * w + x), b = a + 1, c = a + UInt32(w), d = c + 1; i.append(contentsOf: [a, c, b, b, c, d]) } }
        // From the foot of the outing to its top; without a planned way, the ground nearby.
        let along = way.dropLast().map { g.height($0.x, $0.y) }, top = g.height(way.last!.x, way.last!.y)
        var by: [Float] = []
        for z in stride(from: -span / 2, to: span / 2, by: coarse * 3) { for x in stride(from: -span / 2, to: span / 2, by: coarse * 3) { by.append(g.wide.sample(Double((x + edge) / coarse), Double((z + edge) / coarse))) } }
        by.sort()
        let ends = along.isEmpty ? (min(by[by.count / 6], top), max(by[by.count * 9 / 10], top)) : (min(along.min()!, top), max(along.max()!, top))
        return (v, i, ends.0, max(ends.1, ends.0 + 4), min(2, max(1.2, 1.15 / g.steep(within: span / 2))))
    }
    /// East and south of the place, in metres, as the grid has it.
    nonisolated private static func metres(_ p: Point, _ g: HeightGrid) -> SIMD2<Float> {
        let c = g.cell(p.coordinate), m = Double(g.width - 1) / 2
        return [Float((c.x - m) * g.spacing), Float((c.y - m) * g.spacing)]
    }

    /// The height of the ground at an x and a z of the camera's space; past the edge it is the edge's.
    func height(_ x: Float, _ z: Float) -> Float { ground.height(x * grain, z * grain) * rise / grain }
    /// A place on the ground, in the camera's space. Nil outside the land.
    func point(_ p: Point) -> SIMD3<Float>? {
        let m = Self.metres(p, ground.wide), edge = LandGround.half(ground.wide)
        guard abs(m.x) <= edge, abs(m.y) <= edge else { return nil }
        return [m.x / grain, height(m.x / grain, m.y / grain), m.y / grain]
    }
}

/// The heights a shadow is worked out from. The same bytes as `Size` in the shader.
struct LandSize { var wide: Int32, fine: Int32, wideStep: Float, fineStep: Float, grain: Float, span: Float, count: Int32 }

/// What one picture of the land is drawn with. The same bytes as `Scene` in the shader.
struct LandScene: Equatable {
    var camera: simd_float4x4, sun: SIMD4<Float>, far: SIMD4<Float>, rim: SIMD4<Float>
    /// Away along the ground, and where the haze begins.
    var away: SIMD4<Float>
    /// Lowest, highest, height per metre, 1 when paused.
    var heights: SIMD4<Float>
    /// Metres between contours, how much of the shadows is drawn, how far the day is gone, and how far the camera is.
    var more: SIMD4<Float>
    /// How far the photos of the ground reach, wide and close, in grains, and how much of them is seen.
    var photo: SIMD4<Float>

    /// `part`: the camera's view is this much of the picture, at its top, and the rest is what lies below it.
    @MainActor init(_ land: Land, _ c: LandCamera, _ light: LandLight, aspect: Float, edge: Float, quiet: Bool, part: Float = 1, clear: Float = 1) {
        let m = c.matrix(aspect: aspect / part).transpose
        camera = simd_float4x4(rows: [m[0], m[1] * part + m[3] * (1 - part), m[2], m[3]]); sun = SIMD4(light.sun, light.warm); far = SIMD4(light.far, 0); rim = light.rim
        away = SIMD4(c.away, edge); heights = [land.low, land.high, land.rise / land.grain, quiet ? 1 : 0]
        more = [land.interval, light.shadow, light.dusk, c.distance]
        photo = land.photos.map { [$0.reach.x, $0.reach.y, clear, 0] } ?? .zero
    }
}

/// Metal for the land, made once.
@MainActor final class LandGPU {
    static let shared = LandGPU()
    let device: MTLDevice, queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState, depth: MTLDepthStencilState, trees: MTLTexture, sky: MTLComputePipelineState, sun: MTLComputePipelineState, look: MTLComputePipelineState, film: MTLRenderPipelineState
    static let samples = 4

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: Self.source, options: nil),
              let photo = Bundle.main.url(forResource: "trees", withExtension: "jpg"),
              let trees = try? MTKTextureLoader(device: device).newTexture(URL: photo, options: [.SRGB: false, .generateMipmaps: true]) else { return nil }
        let p = MTLRenderPipelineDescriptor()
        p.vertexFunction = library.makeFunction(name: "land_vertex"); p.fragmentFunction = library.makeFunction(name: "land_fragment")
        p.colorAttachments[0].pixelFormat = .bgra8Unorm; p.depthAttachmentPixelFormat = .depth32Float; p.rasterSampleCount = Self.samples
        let d = MTLDepthStencilDescriptor(); d.depthCompareFunction = .less; d.isDepthWriteEnabled = true
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: p), let depth = device.makeDepthStencilState(descriptor: d),
              let sky = library.makeFunction(name: "land_open").flatMap({ try? device.makeComputePipelineState(function: $0) }),
              let sun = library.makeFunction(name: "land_sunlit").flatMap({ try? device.makeComputePipelineState(function: $0) }) else { return nil }
        let f = MTLRenderPipelineDescriptor()
        f.vertexFunction = library.makeFunction(name: "film_vertex"); f.fragmentFunction = library.makeFunction(name: "film_fragment"); f.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let film = try? device.makeRenderPipelineState(descriptor: f) else { return nil }
        guard let look = library.makeFunction(name: "land_glance").flatMap({ try? device.makeComputePipelineState(function: $0) }) else { return nil }
        self.sky = sky; self.sun = sun; self.film = film; self.look = look
        self.device = device; self.queue = queue; self.trees = trees; self.pipeline = pipeline; self.depth = depth
    }

    /// A photo of the ground, with smaller and smaller copies for the hills far away.
    func texture(_ p: Aerial.Square) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: p.side, height: p.side, mipmapped: true)
        guard let t = device.makeTexture(descriptor: d), let b = queue.makeCommandBuffer(), let e = b.makeBlitCommandEncoder() else { return nil }
        p.bytes.withUnsafeBytes { t.replace(region: MTLRegionMake2D(0, 0, p.side, p.side), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: p.side * 4) }
        e.generateMipmaps(for: t); e.endEncoding(); b.commit()
        return t
    }

    /// The shadows of this sun, only when it has moved since the last picture.
    private func shade(_ land: Land, _ cast: SIMD3<Float>, _ buffer: MTLCommandBuffer) {
        let moved = land.cast.map { simd_distance($0, cast) > 0.0008 } ?? true
        guard moved || !land.opened, let e = buffer.makeComputeCommandEncoder() else { return }
        var size = land.size, cast = SIMD4(cast, 0)
        e.setBuffer(land.vertices, offset: 0, index: 0); e.setBytes(&size, length: MemoryLayout<LandSize>.stride, index: 2)
        e.setBuffer(land.heights[0], offset: 0, index: 3); e.setBuffer(land.heights[1], offset: 0, index: 4); e.setBytes(&cast, length: 16, index: 5)
        func run(_ p: MTLComputePipelineState, _ out: MTLBuffer) {
            e.setComputePipelineState(p); e.setBuffer(out, offset: 0, index: 1)
            let w = p.maxTotalThreadsPerThreadgroup
            e.dispatchThreadgroups(MTLSize(width: (land.points + w - 1) / w, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: w, height: 1, depth: 1))
        }
        if !land.opened { run(sky, land.open); land.opened = true }
        if moved { run(sun, land.sunlit); land.cast = [cast.x, cast.y, cast.z] }
        e.endEncoding()
    }

    /// How light a picture is behind the clock and behind the battery, 0 to 1 as the eye's contrast counts it.
    func glance(_ picture: MTLTexture, _ light: LandLight, scale: Float, _ buffer: MTLCommandBuffer, _ tell: @escaping @MainActor (Double, Double) -> Void) {
        guard let out = device.makeBuffer(length: 8, options: .storageModeShared), let e = buffer.makeComputeCommandEncoder() else { return }
        var sky = SIMD4(light.sky[0].colour, scale)
        e.setComputePipelineState(look); e.setTexture(picture, index: 0); e.setBuffer(out, offset: 0, index: 0); e.setBytes(&sky, length: 16, index: 1)
        e.dispatchThreadgroups(MTLSize(width: 1, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1)); e.endEncoding()
        nonisolated(unsafe) let seen = out
        buffer.addCompletedHandler { _ in
            let v = seen.contents().load(as: SIMD2<Float>.self)
            Task { @MainActor in tell(Double(v.x), Double(v.y)) }
        }
    }

    /// The sky with a drawn land over it, for a film.
    func sky(_ light: LandLight, behind land: MTLTexture, into out: MTLTexture, _ buffer: MTLCommandBuffer) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = out; pass.colorAttachments[0].loadAction = .dontCare; pass.colorAttachments[0].storeAction = .store
        guard let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        var stops = light.sky.map { SIMD4($0.colour, $0.at) }
        e.setRenderPipelineState(film); e.setFragmentBytes(&stops, length: 48, index: 0); e.setFragmentTexture(land, index: 0)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding()
    }

    #if DEBUG
    /// Where on the ground, in metres, and how much sun reaches it.
    func sunlit(_ land: Land, _ light: LandLight) async -> [(SIMD2<Float>, Float)]? {
        guard let b = queue.makeCommandBuffer() else { return nil }
        shade(land, light.cast, b)
        await withCheckedContinuation { done in b.addCompletedHandler { _ in done.resume() }; b.commit() }
        let v = land.vertices.contents().assumingMemoryBound(to: SIMD4<Float>.self), s = land.sunlit.contents().assumingMemoryBound(to: Float.self)
        return (0..<land.points).map { ([v[$0 * 2].x * land.grain, v[$0 * 2].z * land.grain], s[$0]) }
    }
    #endif

    func draw(_ land: Land, _ scene: LandScene, _ light: LandLight, into pass: MTLRenderPassDescriptor, _ buffer: MTLCommandBuffer) {
        shade(land, light.cast, buffer)
        guard let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        var scene = scene
        e.setRenderPipelineState(pipeline); e.setDepthStencilState(depth)
        e.setVertexBuffer(land.vertices, offset: 0, index: 0); e.setVertexBuffer(land.open, offset: 0, index: 2); e.setVertexBuffer(land.sunlit, offset: 0, index: 3)
        e.setVertexBytes(&scene, length: MemoryLayout<LandScene>.stride, index: 1); e.setFragmentBytes(&scene, length: MemoryLayout<LandScene>.stride, index: 1)
        e.setFragmentTexture(trees, index: 0); e.setFragmentTexture(land.photos?.wide ?? trees, index: 1); e.setFragmentTexture(land.photos?.close ?? trees, index: 2)
        e.drawIndexedPrimitives(type: .triangle, indexCount: land.count, indexType: .uint32, indexBuffer: land.indices, indexBufferOffset: 0)
        e.endEncoding()
    }

    /// Compiled on the phone at first use, a few hundredths of a second.
    /// The colours are a19-mountain.js's; there the outing climbs from 614 m to 771 m, here `h` is 0 at the outing's foot
    /// and 1 at its top, and a light and dark of the picture's trees moves the lines between pine, stone and mist.
    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct Scene { float4x4 camera; float4 sun, far, rim, away, heights, more, photo; };
    struct Size { int wide, fine; float wideStep, fineStep, grain, span; int count; };

    // The ground in metres, the same as `LandGround.height`.
    static float sample(const device float *z, int n, float step, float2 p) {
        float2 c = clamp(p / step + (n - 1) * .5, 0., n - 1.001);
        int2 i = int2(c); float2 f = c - float2(i);
        const device float *a = z + i.y * n + i.x;
        return mix(mix(a[0], a[1], f.x), mix(a[n], a[n + 1], f.x), f.y);
    }
    static float ground(constant Size &s, const device float *wide, const device float *fine, float2 p) {
        float k = 0;
        if (s.fine > 0) { float h = (s.fine - 1) * .5 * s.fineStep; k = smoothstep(0., 1., (h - max(abs(p.x), abs(p.y))) / (h * .25)); }
        float a = k < 1 ? sample(wide, s.wide, s.wideStep, p) : 0;
        return k > 0 ? mix(a, sample(fine, s.fine, s.fineStep, p), k) : a;
    }
    // How much sky a place sees, from the real heights in twelve directions: a gully is darker than a ridge.
    kernel void land_open(uint i [[thread_position_in_grid]], const device float4 *v [[buffer(0)]], device float *out [[buffer(1)]], constant Size &s [[buffer(2)]], const device float *wide [[buffer(3)]], const device float *fine [[buffer(4)]]) {
        if (int(i) >= s.count) return;
        float4 o = v[i * 2]; float2 p = o.xz * s.grain; float all = 0;
        for (int k = 0; k < 12; k++) {
            float a = k * M_PI_F / 6 + .2; float2 d = float2(cos(a), sin(a)); float high = 0, r = s.fineStep * 1.5;
            for (int j = 0; j < 12; j++) { high = max(high, (ground(s, wide, fine, p + d * r) - o.y) / r); r *= 1.38; }
            high *= 2; all += 1 - high / sqrt(1 + high * high);
        }
        out[i] = all / 12;
    }
    // Whether the sun reaches a place: the steepest ground toward it, in real metres, against the sun's real height.
    kernel void land_sunlit(uint i [[thread_position_in_grid]], const device float4 *v [[buffer(0)]], device float *out [[buffer(1)]], constant Size &s [[buffer(2)]], const device float *wide [[buffer(3)]], const device float *fine [[buffer(4)]], constant float4 &sun [[buffer(5)]]) {
        if (int(i) >= s.count) return;
        float4 o = v[i * 2]; float2 p = o.xz * s.grain, d = sun.xz; float high = -1, r = s.fineStep * 1.6;
        const float grow = pow(s.span * 2.8 / r, 1. / 63);
        for (int j = 0; j < 64; j++) { high = max(high, (ground(s, wide, fine, p + d * r) - o.y) / r); r *= grow; }
        // The edge is drawn a little softer than the half degree of the real sun.
        out[i] = smoothstep(high - .014, high + .014, sun.y);
    }

    struct Ground { float4 position [[position]]; float3 land; float4 slope; float open, sunlit, depth; };
    vertex Ground land_vertex(uint i [[vertex_id]], const device float4 *v [[buffer(0)]], constant Scene &s [[buffer(1)]], const device float *open [[buffer(2)]], const device float *sunlit [[buffer(3)]]) {
        float3 p = v[i * 2].xyz;
        Ground o; o.land = p; o.slope = v[i * 2 + 1]; o.open = open[i]; o.sunlit = sunlit[i];
        o.position = s.camera * float4(p.x, p.y * s.heights.z, p.z, 1); o.depth = o.position.w;
        return o;
    }
    // Even noise, 0 to 1.
    static float dice(int3 i) { uint n = uint(i.x) * 73856093u ^ uint(i.y) * 19349663u ^ uint(i.z) * 83492791u; n = (n ^ (n >> 13)) * 1274126177u; return float((n ^ (n >> 16)) & 0xffffu) / 65535.; }
    static float grain(float3 p) {
        int3 i = int3(floor(p)); float3 f = p - floor(p); f = f * f * (3 - 2 * f);
        float4 v;
        for (int k = 0; k < 4; k++) { int3 j = i + int3(0, k & 1, k >> 1); v[k] = mix(dice(j), dice(j + int3(1, 0, 0)), f.x); }
        return mix(mix(v.x, v.y, f.y), mix(v.z, v.w, f.y), f.z);
    }
    // The same noise, gone where it would be finer than the picture.
    static float even(float3 p) { float3 w = fwidth(p); return mix(grain(p), .5, smoothstep(.3, .9, max(w.x, max(w.y, w.z)))); }
    // A contour line about `wide` pixels across, gone where the lines would run together.
    static float contour(float m, float wide) {
        float w = max(fwidth(m), 1e-4), d = abs(fract(m + .5) - .5) / w;
        return (1 - smoothstep(wide * .5 - .4, wide * .5 + .6, d)) * (1 - smoothstep(.1, .28, w));
    }
    // The forest in the photo, without the sky above it, which would lie on flat ground as stripes: its lower half,
    // there and back again, as light on the whole as the photo.
    static float forest(texture2d<float> trees, float2 p) {
        constexpr sampler photo(filter::linear, mip_filter::linear, address::mirrored_repeat, max_anisotropy(4));
        float2 at = float2(p.x, .46 + .53 * abs(fract(p.y / 1.06) * 2 - 1));
        float2 dx = dfdx(p), dy = dfdy(p);
        return dot(trees.sample(photo, at, gradient2d(dx, dy)).rgb, float3(.24, .68, .08)) * 1.25 + .039;
    }
    fragment float4 land_fragment(Ground in [[stage_in]], constant Scene &s [[buffer(1)]], texture2d<float> trees [[texture(0)]], texture2d<float> wide [[texture(1)]], texture2d<float> close [[texture(2)]]) {
        float2 p = in.land.xz; float y = in.land.y * s.heights.z;
        float3 normal = normalize(float3(-in.slope.x * 1.5, 1, -in.slope.y * 1.5));
        float a = forest(trees, p * .023);
        float b = forest(trees, float2x2(.8, .6, -.6, .8) * p * .081);
        float c = forest(trees, p * .236);
        // The finest grain is in the ground itself, not laid over it from above: on a steep slope it is not pulled long.
        float3 q = float3(p.x, y, p.y) * 3.1; float near = 1 - smoothstep(.25, .8, max(fwidth(q.x), max(fwidth(q.y), fwidth(q.z))));
        float d = near > 0 ? (grain(q) * .65 + grain(q * 2.3 + 7) * .35 - .5) * near : 0;
        float fleck = (a - .4) * .38 + (b - .38) * .49 + (c - .42) * .52 + d * .2;
        float h = (in.land.y - s.heights.x) / (s.heights.y - s.heights.x);

        float sea = smoothstep(.4, .7, in.slope.w);

        // In shadow the slope is lit by the sky alone, a little from the north west, as maps are. Water has hardly any.
        float lit = mix(1., in.sunlit, s.more.y * (1 - .8 * sea));
        float full = dot(normal, s.sun.xyz), sky = dot(normal, float3(-.42, .78, -.46)) - .74;
        float side = mix(-.02 + sky * .75, full, lit);
        float rim = smoothstep(.23, .94, full + fleck * .28) * smoothstep(.29, 1.04, h + .11 * fleck) * lit;
        float rock = smoothstep(.46, 1.15, h + fleck * .42 + .076 * side);
        float3 pine = mix(float3(.06, .145, .16), float3(.32, .435, .29), clamp(.38 + .61 * side + fleck * .68, 0., 1.));
        float3 stone = mix(float3(.24, .30, .356), float3(.68, .60, .51), clamp(.36 + .57 * side + fleck * .8, 0., 1.));
        float3 base = mix(pine, stone, rock) * (.94 + .54 * fleck);
        base = mix(base, float3(.18, .285, .37), .19 + .16 * (1 - lit));
        base = mix(base, s.rim.rgb + fleck * .24, rim * s.rim.a);
        base *= mix(.56, 1.1, smoothstep(.3, 1., in.open));
        base *= 1 - .12 * contour(in.land.y / s.more.x, 1.2) - .1 * contour(in.land.y / s.more.x / 5, 1.6);
        // The sea, by the light of the sky.
        float3 water = (mix(float3(.17, .35, .43), float3(.29, .39, .47), s.sun.w) + (c - .42) * .10 + d * .05) * mix(1., .86, s.more.z);
        base = mix(base, water, sea);
        // Where there are photos of the ground, they are the ground: the same sun, shadows and mist lie on them.
        if (s.photo.z > 0) {
            constexpr sampler flat(filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(8));
            float2 on = p / (2 * s.photo.x) + .5;
            float4 g = wide.sample(flat, on), round = wide.sample(flat, on, level(3.5));
            // Where a piece is missing, the painted ground takes the colour of the country around it.
            float4 land = wide.sample(flat, float2(.5), level(9)); const float3 light = float3(.213, .715, .072);
            base = mix(base, land.rgb / max(land.a, .01) * dot(base, light) / max(dot(land.rgb / max(land.a, .01), light), .05), .85 * (1 - sea) * s.photo.z);
            float at = s.photo.y > 0 ? max(abs(p.x), abs(p.y)) / s.photo.y : 1;
            if (at < 1) g = mix(g, close.sample(flat, p / (2 * s.photo.y) + .5), 1 - smoothstep(.86, .99, at));
            float3 seen = g.rgb / max(g.a, .01); round.rgb /= max(round.a, .01);
            // Open water was photographed on many different days: of its colour only a reef's is kept, of the rest the surf.
            float most = max3(seen.r, seen.g, seen.b), reef = smoothstep(.32, .6, (most - min3(seen.r, seen.g, seen.b)) / max(most, .05)) * step(seen.r, seen.b);
            float3 surf = water + clamp(seen - round.rgb, -.06, .5) * .8;
            g.a *= mix(1., max(reef * .9, smoothstep(.1, 1.5, in.slope.z)), sea);
            // A wall is not seen from above: it takes the colour around it, and cracks and layers of its own.
            float steep = smoothstep(.95, 2.1, length(in.slope.xy));
            if (steep > 0) {
                float rough = 1 + (even(float3(p.x * 2.6, y * .55, p.y * 2.6)) - .5) * .75 + (even(float3(p.x * .4, y * 3.4, p.y * .4)) - .5) * .5 + (even(float3(p.x, y, p.y) * 6) - .5) * .35;
                seen = mix(seen, round.rgb * rough, steep * .85);
            }
            float3 earth = pow(max(seen, 0.), 2.2);
            // Leafless woods come out violet from the air, and summer's green is too loud for a morning.
            earth.g = max(earth.g, (earth.r + earth.b) * .48);
            earth.g -= max(0., earth.g - max(earth.r, earth.b)) * mix(.42, .5, s.sun.w);
            earth *= mix(float3(1.04, 1., 1.), float3(1., .98, 1.06), s.sun.w);
            // Closer than the photo is sharp, the forest's own grain goes on.
            earth *= max(.35, 1 + ((b - .38) * .5 + (c - .42) * .8 + d * .5) * (1 - .8 * sea));
            float3 sunlight = mix(float3(1.06, 1., .9) * 2.3, float3(1.42, .82, .46) * 3., s.sun.w), skylight = mix(float3(.74, .84, .96) * .92, float3(.54, .67, .90) * .74, s.sun.w);
            float3 v = earth * (skylight * max(.34, .87 + .9 * sky) * mix(.45, 1.12, smoothstep(.3, 1., in.open)) + sunlight * max(0., full + .1) * lit) * 1.95;
            v = pow(v / (1 + v * .5), 1 / 2.2);
            base = mix(base, mix(v, surf, sea * (1 - reef)), g.a * s.photo.z);
        }
        base = mix(base, base * float3(.62, .70, .80) + float3(.015, .025, .04), s.more.z * .85);

        // Haze lies in the low ground, and there is more of it the farther one looks through it.
        float through = in.depth / s.more.w - .72, hollow = smoothstep(0., 1., in.slope.z * s.heights.z / 7);
        float low = 1 - smoothstep(-1.1, .3, h + .064 * fleck);
        float fog = 1 - (1 - low * .46) * (1 - hollow * (1 - smoothstep(-.1, .8, h)) * .34) * exp(-max(0., through) * (low * .9 + hollow * .7));
        float behind = dot(in.land.xz, s.away.xz) - s.away.w;
        float dist = smoothstep(-4., 60., behind) * .92;
        float3 mist = mix(float3(.76, .82, .84), s.far.rgb, .25 * s.sun.w + .6 * s.more.z);
        base = mix(base, mist, min(fog, .8) * (1 - .45 * sea));
        base = mix(base, s.far.rgb, dist);
        if (s.heights.w > .5) base = min(mix(float3(dot(base, float3(.213, .715, .072))), base, .22) * 1.14, 1.);
        // The last hills let the sky through, so the land has no edge.
        return float4(base, 1) * (1 - smoothstep(44., 80., behind));
    }

    // The two places iOS draws on: the clock on the left, the battery on the right.
    kernel void land_glance(texture2d<float, access::read> picture [[texture(0)]], device float2 &out [[buffer(0)]], constant float4 &sky [[buffer(1)]]) {
        float wide = picture.get_width() / sky.w; float2 sum = 0;
        for (int side = 0; side < 2; side++) for (int j = 0; j < 5; j++) for (int i = 0; i < 16; i++) {
            float2 p = float2(wide * (side ? .70 : .12) + wide * .18 * (i + .5) / 16, 20 + 24 * (j + .5) / 5) * sky.w;
            float4 l = picture.read(uint2(p)); float3 c = saturate(l.rgb + sky.rgb * (1 - l.a));
            sum[side] += dot(select(pow((c + .055) / 1.055, 2.4), c / 12.92, c <= .04045), float3(.2126, .7152, .0722)) / 80;
        }
        out = sum;
    }
    vertex float4 film_vertex(uint i [[vertex_id]]) { return float4(i == 1 ? 3 : -1, i == 2 ? 3 : -1, 0, 1); }
    fragment float4 film_fragment(float4 at [[position]], constant float4 *sky [[buffer(0)]], texture2d<float> land [[texture(0)]]) {
        float y = at.y / land.get_height();
        float3 c = mix(sky[0].rgb, sky[1].rgb, saturate((y - sky[0].w) / (sky[1].w - sky[0].w)));
        c = mix(c, sky[2].rgb, saturate((y - sky[1].w) / (sky[2].w - sky[1].w)));
        // A trace of noise, so a video shows no bands in the sky.
        c += (dice(int3(int2(at.xy), 3)) - .5) / 128;
        float4 l = land.read(uint2(at.xy));
        return float4(l.rgb + c * (1 - l.a), 1);
    }
    """
}

/// The land in a page. Drawn only when something about it changes, never by itself: an outing lasts for hours.
struct LandSurface: UIViewRepresentable {
    var land: Land, camera: LandCamera, light: LandLight, edge: Float, quiet: Bool
    /// Drawn in the same moment as what lies over it: a line on land that moves must not swim.
    var together = false
    /// The camera's view as a part of this one, from the top.
    var part: Float = 1
    /// Told how light the picture is behind the clock and behind the battery, each time it is drawn.
    var glance: (@MainActor (Double, Double) -> Void)?

    func makeUIView(context: Context) -> MTKView {
        let v = MTKView(frame: .zero, device: LandGPU.shared?.device)
        v.isPaused = true; v.enableSetNeedsDisplay = true; v.delegate = context.coordinator
        v.colorPixelFormat = .bgra8Unorm; v.depthStencilPixelFormat = .depth32Float; v.sampleCount = LandGPU.samples
        v.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0); v.isOpaque = false
        (v.layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        v.isUserInteractionEnabled = false; v.presentsWithTransaction = together
        v.framebufferOnly = glance == nil
        return v
    }
    func updateUIView(_ v: MTKView, context: Context) {
        let new = Coordinator.Shown(land: ObjectIdentifier(land), camera: camera, light: light, edge: edge, quiet: quiet, part: part)
        guard new != context.coordinator.shown else { return }
        context.coordinator.shown = new; context.coordinator.surface = self
        context.coordinator.photograph(land, in: v)
        v.setNeedsDisplay()
    }
    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor final class Coordinator: NSObject, MTKViewDelegate {
        struct Shown: Equatable { var land: ObjectIdentifier, camera: LandCamera, light: LandLight, edge: Float, quiet: Bool, part: Float }
        var shown: Shown?, surface: LandSurface?
        /// How much of the photos is seen, and since when they come up over the painted land.
        private var clear: Float = 1, since: CFTimeInterval?, asked: ObjectIdentifier?

        func photograph(_ land: Land, in view: MTKView) {
            guard asked != ObjectIdentifier(land) else { return }
            asked = ObjectIdentifier(land); since = nil; clear = land.photos == nil ? 0 : 1
            // The land before it may have been in the middle of its photos coming up: nobody else would stop that.
            view.isPaused = true; view.enableSetNeedsDisplay = true
            guard land.photos == nil else { return }
            Task { [weak self, weak view] in
                await land.photograph()
                guard let self, let view, self.asked == ObjectIdentifier(land), land.photos != nil else { return }
                self.since = CACurrentMediaTime(); view.enableSetNeedsDisplay = false; view.isPaused = false
            }
        }
        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { view.setNeedsDisplay() }
        func draw(in view: MTKView) {
            if let since {
                clear = min(1, Float((CACurrentMediaTime() - since) / 0.7))
                if clear == 1 { self.since = nil; view.isPaused = true; view.enableSetNeedsDisplay = true }
            }
            guard let s = surface, let gpu = LandGPU.shared, view.drawableSize.height > 0, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable, let buffer = gpu.queue.makeCommandBuffer() else { return }
            gpu.draw(s.land, LandScene(s.land, s.camera, s.light, aspect: Float(view.drawableSize.width / view.drawableSize.height), edge: s.edge, quiet: s.quiet, part: s.part, clear: clear), s.light, into: pass, buffer)
            if let glance = s.glance { gpu.glance(drawable.texture, s.light, scale: Float(view.contentScaleFactor), buffer, glance) }
            #if DEBUG
            if s.together { buffer.addCompletedHandler { b in let t = b.gpuEndTime - b.gpuStartTime; Pace.gpu.withLock { $0.append(t) } } }
            #endif
            if s.together { buffer.commit(); buffer.waitUntilScheduled(); drawable.present() } else { buffer.present(drawable); buffer.commit() }
        }
    }
}
