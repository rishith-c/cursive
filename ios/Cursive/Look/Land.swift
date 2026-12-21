import CoreLocation
import RealityKit
import SwiftUI

/// Where the land is looked at from, and where a point of it falls on the screen. The route, its marker and the photos are
/// drawn over the land with this, so one set of points draws the line, takes the finger and holds the pins.
struct LandCamera: Equatable {
    /// The part of the view the route is kept in, 0 to 1 both ways.
    struct Room: Equatable { var x: ClosedRange<Float> = 0.1...0.88, y: ClosedRange<Float> = 0.3...0.62 }
    static let view: Float = 34 * .pi / 180            // up and down
    static let pitch: Float = 0.36

    var target = SIMD3<Float>(0, 0, 0), distance: Float = 10, yaw: Float = 0

    var forward: SIMD3<Float> { [-sin(yaw) * cos(Self.pitch), -sin(Self.pitch), -cos(yaw) * cos(Self.pitch)] }
    var right: SIMD3<Float> { [cos(yaw), 0, -sin(yaw)] }
    var up: SIMD3<Float> { simd_cross(right, forward) }
    var position: SIMD3<Float> { target - forward * distance }

    /// 0 to 1 across and down; nil behind the camera.
    func project(_ p: SIMD3<Float>, aspect: Float) -> SIMD2<Float>? {
        let v = p - position, depth = simd_dot(v, forward)
        guard depth > 0.01 else { return nil }
        let half = tan(Self.view / 2) * depth
        return [0.5 + simd_dot(v, right) / (2 * half * aspect), 0.5 - simd_dot(v, up) / (2 * half)]
    }

    /// The view from `yaw` that keeps every point inside `room`, as close as possible but not closer than `nearest`.
    static func fit(_ points: [SIMD3<Float>], yaw: Float, aspect: Float, room: Room, nearest: Float) -> LandCamera {
        var c = LandCamera(yaw: yaw)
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

/// The ground of an outing: dark woods on the low slopes, stone toward the tops, fine contours, and haze toward its edge so
/// it ends in the sky. The shape is the measured elevation; the woods and stone are a drawing style, not a map of trees.
enum LandGround {
    nonisolated static func texture(_ g: HeightGrid, haze: SIMD3<Float>, quiet: Bool, perCell k: Int = 4) -> (land: CGImage, haze: CGImage) {
        let W = (g.width - 1) * k + 1, H = (g.height - 1) * k + 1
        let low = g.low, span = max(60, g.high - g.low), metres = Float(g.spacing) / Float(k)
        var land = [UInt8](repeating: 255, count: W * H * 4), far = land
        // Smooth noise from a hash, the same every time.
        func hash(_ x: Int, _ y: Int) -> Float { var h = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263); h = (h ^ (h >> 13)) &* 1_274_126_177; return Float((h ^ (h >> 16)) & 0xffff) / 65535 }
        func noise(_ x: Float, _ y: Float) -> Float {
            let i = Int(x.rounded(.down)), j = Int(y.rounded(.down)), u = x - Float(i), v = y - Float(j), a = u * u * (3 - 2 * u), b = v * v * (3 - 2 * v)
            return (hash(i, j) * (1 - a) + hash(i + 1, j) * a) * (1 - b) + (hash(i, j + 1) * (1 - a) + hash(i + 1, j + 1) * a) * b
        }
        func ease(_ a: Float, _ b: Float, _ x: Float) -> Float { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
        let across = Int((40 / g.spacing).rounded(.up))
        land.withUnsafeMutableBufferPointer { land in far.withUnsafeMutableBufferPointer { far in
            for j in 0..<H {
                for i in 0..<W {
                    let fx = Double(i) / Double(k), fy = Double(j) / Double(k)
                    let z = g.sample(fx, fy), x = Float(i) * metres, y = Float(j) * metres
                    let sx = (g.sample(fx + Double(across), fy) - g.sample(fx - Double(across), fy)) / Float(2 * Double(across) * g.spacing)
                    let sy = (g.sample(fx, fy + Double(across)) - g.sample(fx, fy - Double(across))) / Float(2 * Double(across) * g.spacing)
                    let slope = (sx * sx + sy * sy).squareRoot()
                    let fleck = (noise(x / 90, y / 90) - 0.5) * 0.5 + (noise(x / 28, y / 28) - 0.5) * 0.45 + (noise(x / 11, y / 11) - 0.5) * 0.35
                    let rock = ease(0.55, 1, (z - low) / span + fleck * 0.35 + slope * 0.2)
                    let pine = simd_mix(SIMD3<Float>(0.10, 0.20, 0.20), SIMD3<Float>(0.34, 0.45, 0.33), SIMD3<Float>(repeating: min(1, max(0, 0.45 + fleck))))
                    let stone = simd_mix(SIMD3<Float>(0.36, 0.40, 0.42), SIMD3<Float>(0.72, 0.67, 0.58), SIMD3<Float>(repeating: min(1, max(0, 0.5 + fleck))))
                    var c = simd_mix(pine, stone, SIMD3<Float>(repeating: rock * 0.75))
                    // Contours every 200 ft, a hairline whatever the slope.
                    let f = z / 60.96, near = abs(f - f.rounded()) * 60.96 / max(0.02, slope) / metres
                    c *= 1 - 0.16 * (1 - ease(0.4, 1.4, near)) * ease(0.02, 0.08, slope)
                    if quiet { let grey = simd_dot(c, [0.3, 0.6, 0.1]); c = simd_mix(SIMD3(repeating: grey * 1.1 + 0.08), c, SIMD3(repeating: 0.22)) }
                    let rx = Float(i) / Float(W - 1) * 2 - 1, ry = Float(j) / Float(H - 1) * 2 - 1
                    let fog = ease(0.45, 0.97, (rx * rx + ry * ry).squareRoot())
                    c *= 1 - fog
                    let o = (j * W + i) * 4, h = haze * fog
                    for n in 0..<3 { land[o + n] = UInt8(min(255, max(0, c[n] * 255))); far[o + n] = UInt8(min(255, max(0, h[n] * 255))) }
                }
            }
        } }
        func image(_ bytes: inout [UInt8]) -> CGImage {
            CGContext(data: &bytes, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.makeImage()!
        }
        return (image(&land), image(&far))
    }
}

/// The land around one place, ready to draw: the shared terrain model with the outing's ground on it.
@MainActor final class Land {
    /// The height is drawn 2.4 times the width, so a hill reads as one on a phone.
    static let rise: Float = 2.4 / TerrainModel.exaggeration
    let model: TerrainModel
    /// The lowest ground. Kept, since the grid looks through every cell to answer.
    private let low: Float
    private let live: PhysicallyBasedMaterial, paused: PhysicallyBasedMaterial

    /// `around` is the place of the plan, never where the person is: the elevation comes over the network, tile by tile.
    init(around c: CLLocationCoordinate2D, metres: Double, light: SkyMoment) async throws {
        let grid = try await Relief.grid(around: c, metres: metres, cells: 300)
        // A tile without data is all one height; nothing is drawn rather than a made-up plain.
        guard grid.high - grid.low > 3 else { throw URLError(.resourceUnavailable) }
        low = grid.low
        model = try await TerrainModel(grid: grid, summit: c, skin: .navy, marker: false)
        func ground(_ quiet: Bool) async throws -> PhysicallyBasedMaterial {
            let haze = quiet ? SIMD3<Float>(repeating: 0.9) : Land.sky(light).bottom
            let t = await Task.detached { LandGround.texture(grid, haze: haze, quiet: quiet) }.value
            var m = PhysicallyBasedMaterial()
            m.baseColor = .init(texture: .init(try await TextureResource(image: t.land, options: .init(semantic: .color))))
            m.emissiveColor = .init(texture: .init(try await TextureResource(image: t.haze, options: .init(semantic: .color))))
            m.emissiveIntensity = 1; m.roughness = .init(floatLiteral: 1); m.metallic = .init(floatLiteral: 0); m.specular = .init(floatLiteral: 0)
            return m
        }
        live = try await ground(false); paused = try await ground(true)
        model.land.scale.y = Self.rise
        model.apply(light, animated: false, paperSky: true)
        quiet = false
        model.land.model?.materials = [live]
    }
    var quiet: Bool { didSet { if quiet != oldValue { model.land.model?.materials = [quiet ? paused : live] } } }

    /// A place on the ground, in the model's space. Nil outside the land.
    func point(_ p: Point) -> SIMD3<Float>? {
        let g = model.grid, c = g.cell(p.coordinate)
        guard c.x >= 0, c.y >= 0, c.x <= Double(g.width - 1), c.y <= Double(g.height - 1) else { return nil }
        let s = TerrainModel.scale, sp = Float(g.spacing) * s
        return [Float(c.x) * sp - Float(g.width - 1) * sp / 2, (g.sample(c.x, c.y) - low) * TerrainModel.exaggeration * Self.rise * s, Float(c.y) * sp - Float(g.height - 1) * sp / 2]
    }
    func look(_ c: LandCamera) {
        model.pivot.transform = .identity
        model.camera.look(at: c.target, from: c.position, relativeTo: model.root)
    }

    /// The hour the plan is for, but never darker than a low sun: the land has to be read, also before dawn.
    static func light(_ plan: Plan) -> SkyMoment {
        var m = SkyMoment.at(plan.moment, lat: plan.lat, lon: plan.lon, hours: [], relief: nil)
        guard m.sunAltitude < 5 else { return m }
        let az = Float(m.sunAzimuth * .pi / 180), alt = Float(9.0 * .pi / 180), c = SkyMoment.skyColours(altitude: 5)
        m.light = -SIMD3<Float>(cos(alt) * sin(az), sin(alt), -cos(alt) * cos(az))
        m.lightStrength = 0.7; m.lightColour = [1, 0.74, 0.52]; m.skyTop = c.top; m.skyBottom = c.bottom
        return m
    }
    /// The sky behind the land, light enough for ink at 7:1 whatever the hour.
    nonisolated static func sky(_ m: SkyMoment) -> (top: SIMD3<Float>, bottom: SIMD3<Float>) {
        (simd_mix(m.skyTop, [1, 1, 1], [0.35, 0.35, 0.35]), simd_mix(m.skyBottom, [1, 1, 1], [0.3, 0.3, 0.3]))
    }
}

/// An outing's route on its land, or on plain paper where the land is not known. Drag the line to look back along it, drag
/// the land to turn it.
struct LandView: View {
    struct Pin: Identifiable { var id: Int { index }; var index: Int, image: UIImage? }
    var place: Point
    var light: SkyMoment
    /// The way planned, drawn dashed, and the way recorded.
    var planned: [Point] = []
    var walked: [Point] = []
    /// A place on `walked` the person is looking back at. Nil is the end of it.
    @Binding var picked: Int?
    var pins: [Pin] = []
    /// The part of `walked` in orange; the rest is dotted. Nil is all of it.
    var part: ClosedRange<Int>?
    var quiet = false
    var room = LandCamera.Room()
    /// Metres of land from side to side.
    var metres = 6_000.0
    var touch = true
    /// For VoiceOver: what is at the picked place.
    var words = ""
    /// How far below the top the sky covers the land, for the words up there.
    var veil: CGFloat = 0
    @State private var land: Land?
    @State private var turned: Float = 0
    @State private var drag: Drag?
    @Environment(\.accessibilityReduceMotion) private var still
    private enum Drag { case turn(from: Float), slide }

    /// The view's points for this size: from the land, or north up on paper.
    private struct Shown { var camera: LandCamera?, planned: [CGPoint], walked: [CGPoint], place: CGPoint }
    private func shown(_ size: CGSize) -> Shown {
        let aspect = Float(size.width / max(1, size.height))
        if let land, let top = land.point(place) {
            let plan = planned.compactMap(land.point), way = walked.compactMap(land.point)
            if plan.count == planned.count, way.count == walked.count {
                let all = plan + way + [top], from = (way.first ?? plan.first) ?? top
                let far = all.max { simd_distance($0, from) < simd_distance($1, from) } ?? top
                let c = LandCamera.fit(all, yaw: LandCamera.yaw(from: from, to: far) + turned, aspect: aspect, room: room, nearest: land.model.radius * 0.5)
                func on(_ p: SIMD3<Float>) -> CGPoint { let q = c.project(p, aspect: aspect) ?? [0, 0]; return CGPoint(x: CGFloat(q.x) * size.width, y: CGFloat(q.y) * size.height) }
                return Shown(camera: c, planned: plan.map(on), walked: way.map(on), place: on(top))
            }
        }
        let all = (planned + walked + [place]).map { let o = $0.offset(from: place); return CGPoint(x: o.x, y: -o.y) }
        let x = all.map(\.x), y = all.map(\.y), w = max(60, x.max()! - x.min()!), h = max(60, y.max()! - y.min()!)
        let box = CGRect(x: CGFloat(room.x.lowerBound) * size.width, y: CGFloat(room.y.lowerBound) * size.height,
                         width: CGFloat(room.x.upperBound - room.x.lowerBound) * size.width, height: CGFloat(room.y.upperBound - room.y.lowerBound) * size.height)
        let k = min(box.width / w, box.height / h), cx = (x.max()! + x.min()!) / 2, cy = (y.max()! + y.min()!) / 2
        let on = all.map { CGPoint(x: box.midX + ($0.x - cx) * k, y: box.midY + ($0.y - cy) * k) }
        return Shown(camera: nil, planned: Array(on.prefix(planned.count)), walked: Array(on.dropFirst(planned.count).prefix(walked.count)), place: on.last!)
    }

    var body: some View {
        GeometryReader { g in
            let s = shown(g.size)
            ZStack {
                if let land, let camera = s.camera {
                    let sky = quiet ? (top: SIMD3<Float>(0.86, 0.89, 0.92), bottom: SIMD3<Float>(0.9, 0.9, 0.9)) : Land.sky(light)
                    LinearGradient(colors: [Color(sky.top), Color(sky.bottom)], startPoint: .top, endPoint: .center)
                    Ground(land: land, camera: camera, quiet: quiet)
                    if veil > 0 {
                        LinearGradient(stops: [.init(color: Color(sky.top), location: 0), .init(color: Color(sky.top).opacity(0.85), location: 0.6), .init(color: Color(sky.top).opacity(0), location: 1)],
                                       startPoint: .top, endPoint: .bottom).frame(height: veil).frame(maxHeight: .infinity, alignment: .top)
                    }
                } else { Kit.paper }
                line(s)
                ForEach(pins) { pin in if s.walked.indices.contains(pin.index) { photo(pin, at: s.walked[pin.index], size: g.size) } }
                marker(s)
            }
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 2).onChanged { move($0, s) }.onEnded { _ in drag = nil }, isEnabled: touch)
        }
        .clipped()
        .task(id: "\(place) \(metres)") {
            do {
                let made = try await Land(around: place.coordinate, metres: metres, light: light)
                withAnimation(still ? nil : .easeOut(duration: 0.35)) { land = made }
            } catch { land = nil }
        }
        .accessibilityElement()
        .accessibilityLabel(land == nil ? "Your route" : "Your route on the land")
        .accessibilityValue(words)
        .accessibilityAdjustableAction { direction in
            guard touch, walked.count > 1 else { return }
            let step = max(1, walked.count / 20), now = picked ?? walked.count - 1
            pick(direction == .increment ? now + step : now - step)
        }
        .accessibilityIdentifier("land")
    }

    private func pick(_ i: Int) {
        let i = min(max(i, 0), walked.count - 1)
        picked = i == walked.count - 1 ? nil : i
    }
    private func move(_ v: DragGesture.Value, _ s: Shown) {
        func gap(_ p: CGPoint, _ q: CGPoint) -> CGFloat { hypot(p.x - q.x, p.y - q.y) }
        if drag == nil {
            let near = s.walked.count > 1 && s.walked.contains { gap($0, v.startLocation) < 36 }
            drag = near || s.camera == nil ? .slide : .turn(from: turned)
        }
        switch drag! {
        case .turn(let from): turned = from - Float(v.translation.width) * 0.006
        case .slide:
            guard s.walked.count > 1 else { return }
            // On the way back along the same line, stay on the leg the finger is on: the nearest place by position, then by time.
            let now = picked ?? s.walked.count - 1
            let best = s.walked.indices.min { gap(s.walked[$0], v.location) + CGFloat(abs($0 - now)) * 0.05 < gap(s.walked[$1], v.location) + CGFloat(abs($1 - now)) * 0.05 }!
            pick(best)
        }
    }

    // MARK: Drawn over the land

    private func line(_ s: Shown) -> some View {
        Canvas { ctx, _ in
            func path(_ p: [CGPoint]) -> Path { Path { $0.addLines(p) } }
            let round = { (w: CGFloat, dash: [CGFloat]) in StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round, dash: dash) }
            if s.planned.count > 1 {
                ctx.stroke(path(s.planned), with: .color(Kit.accent), style: round(6, []))
                ctx.stroke(path(s.planned), with: .color(.white), style: round(3, [1, 7]))
            }
            if s.walked.count > 1 {
                ctx.stroke(path(s.walked), with: .color(Kit.accent), style: round(6, []))
                if let part {
                    ctx.stroke(path(s.walked), with: .color(.white), style: round(3, [1, 7]))
                    let p = Array(s.walked[part.clamped(to: 0...(s.walked.count - 1))])
                    ctx.stroke(path(p), with: .color(Kit.accent), style: round(6, [])); ctx.stroke(path(p), with: .color(Self.route), style: round(3.5, []))
                } else { ctx.stroke(path(s.walked), with: .color(Self.route), style: round(3.5, [])) }
            }
            var flag = Path()
            flag.move(to: s.place); flag.addLine(to: CGPoint(x: s.place.x, y: s.place.y - 22))
            flag.addLine(to: CGPoint(x: s.place.x + 15, y: s.place.y - 16)); flag.addLine(to: CGPoint(x: s.place.x, y: s.place.y - 10))
            ctx.fill(flag, with: .color(.white)); ctx.stroke(flag, with: .color(Kit.accent), style: round(2, []))
        }
        .allowsHitTesting(false)
    }
    /// The orange of every route on the land (TOKENS.md).
    static let route = Color(hex: "#FF8F4D")

    @ViewBuilder private func marker(_ s: Shown) -> some View {
        if let last = s.walked.last {
            if let picked, s.walked.indices.contains(picked) {
                Circle().fill(Kit.accent).stroke(.white, lineWidth: 2).frame(width: 10, height: 10).position(last)
                let p = s.walked[picked]
                Circle().fill(.white.opacity(0.4)).stroke(.white, lineWidth: 1.5).frame(width: 38, height: 38).position(x: p.x, y: p.y + 10)
                Rectangle().fill(.white).frame(width: 2, height: 26).position(x: p.x, y: p.y - 13)
                dot.position(x: p.x, y: p.y - 26)
            } else { dot.position(last) }
        }
    }
    private var dot: some View { Circle().fill(.white).stroke(Kit.accent, lineWidth: 2).frame(width: 20, height: 20).overlay { Circle().fill(Kit.accent).frame(width: 12, height: 12) } }

    private func photo(_ pin: Pin, at p: CGPoint, size: CGSize) -> some View {
        ZStack {
            Circle().fill(.white).stroke(Kit.accent, lineWidth: 2).frame(width: 10, height: 10).position(p)
            if let image = pin.image {
                Image(uiImage: image).resizable().scaledToFill().frame(width: 28, height: 28).clipShape(.rect(cornerRadius: 8))
                    .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.white, lineWidth: 2) }
                    .position(x: min(max(p.x, 18), size.width - 18), y: p.y - 24)
            }
        }
        .allowsHitTesting(false)
    }

    /// The 3D ground alone, so the numbers changing every second never touch it.
    private struct Ground: View {
        var land: Land
        var camera: LandCamera
        var quiet: Bool
        var body: some View {
            RealityView { content in
                content.camera = .virtual
                content.add(land.model.root)
                if let env = try? await EnvironmentResource(equirectangular: TerrainModel.gradient(land.model.skin.skyTones, size: CGSize(width: 64, height: 32))!.cgImage!) {
                    land.model.root.components.set(ImageBasedLightComponent(source: .single(env), intensityExponent: 0.2))
                    land.model.root.components.set(ImageBasedLightReceiverComponent(imageBasedLight: land.model.root))
                }
            } update: { _ in
                land.look(camera); land.quiet = quiet
            }
            .realityViewCameraControls(.none)
            .allowsHitTesting(false)
        }
    }
}

extension Color { init(_ c: SIMD3<Float>) { self.init(red: Double(c.x), green: Double(c.y), blue: Double(c.z)) } }
