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

    init(at date: Date, lat: Double, lon: Double) {
        let s = Sun.position(at: date, lat: lat, lon: lon)
        // Never lower than 14 degrees, as in the approved picture, so the slopes can be read before dawn too; and never
        // higher than 40, where every slope would look the same.
        let alt = Float(min(40, max(14, s.altitude)) * .pi / 180), az = Float(s.azimuth * .pi / 180)
        sun = [cos(alt) * sin(az), sin(alt), -cos(alt) * cos(az)]
        let t = Float(min(1, max(0, (s.altitude - 5) / 15)))
        warm = 1 - t * t * (3 - 2 * t)
    }

    /// The sky from the top of the view down, light enough for ink at 7:1 at any hour (a19-mountain.js; the day is the
    /// same blue without the peach). Far hills dissolve into `far`.
    var sky: [(at: Float, colour: SIMD3<Float>)] {
        func mix(_ day: SIMD3<Float>, _ dawn: SIMD3<Float>) -> SIMD3<Float> { simd_mix(day, dawn, [warm, warm, warm]) }
        return [(0, [0.80, 0.875, 0.925]), (0.24, mix([0.87, 0.925, 0.95], [1, 0.88, 0.82])), (0.45, mix([0.9, 0.94, 0.95], [1, 0.82, 0.68]))]
    }
    var far: SIMD3<Float> { simd_mix([0.80, 0.875, 0.915], [0.99, 0.78, 0.62], [warm, warm, warm]) }
    /// What a lit ridge turns to.
    var rim: SIMD4<Float> { simd_mix(SIMD4(0.90, 0.88, 0.74, 0.34), SIMD4(0.98, 0.61, 0.32, 0.59), SIMD4(repeating: warm)) }
    /// A paused outing: a fifth of the colour, a little brighter.
    static func quiet(_ c: SIMD3<Float>) -> SIMD3<Float> { let g = simd_dot(c, [0.213, 0.715, 0.072]); return simd_min(simd_mix([g, g, g], c, [0.22, 0.22, 0.22]) * 1.14, [1, 1, 1]) }
}

/// The land around one place: measured elevation as a mesh, drawn by the approved picture's shader
/// (prototypes/gems/a19-mountain.js) in Metal. Its sizes are all in grains, a 55th of the outing, so a short walk and a
/// long ride look alike. The tree grain is a drawing style, not a map of trees.
@MainActor final class Land {
    /// The height is drawn twice the width.
    nonisolated static let rise: Float = 2
    let grid: HeightGrid
    /// Metres in one grain.
    let grain: Float
    /// The heights between which the slopes turn from pine to stone.
    let low: Float, high: Float
    fileprivate let vertices: MTLBuffer, indices: MTLBuffer, count: Int

    /// `around` is the place of the plan, never where the person is: the elevation comes over the network, tile by tile.
    /// `span` is how far the outing goes, in metres.
    static func load(around c: CLLocationCoordinate2D, span: Double, route: [Point]) async throws -> Land {
        let key = "\(c.latitude) \(c.longitude) \(span) \(route.count)"
        if let i = kept.firstIndex(where: { $0.key == key }) { return kept[i].land }
        // The hills behind and before the route, as wide as they are seen.
        let metres = span * 5.6, cell = metres / 420
        let zoom = min(15, max(9, Int(log2(Relief.metresPerPixel(lat: c.latitude, zoom: 0) / cell).rounded())))
        var grid = try await Relief.grid(around: c, metres: metres, zoom: zoom, cells: 420)
        // Bumps smaller than a grain are left out, as on any map at this scale: the hills keep their shape and height.
        grid.values = soft(grid.values, width: grid.width, by: span / 55 / grid.spacing)
        let land = try await Land(grid: grid, span: span, place: c, route: route)
        kept = kept.suffix(2) + [(key, land)]
        return land
    }

    /// How far an outing goes, in steps of about 1.4 times, so the land is fetched again only when it has outgrown it.
    nonisolated static func span(of p: [Point]) -> Double {
        guard p.count > 1 else { return 1_000 }
        let o = p.map { $0.offset(from: p[p.count - 1]) }, x = o.map(\.x), y = o.map(\.y)
        let far = max(x.max()! - x.min()!, y.max()! - y.min()!)
        return 500 * pow(2, min(14, max(0, (2 * log2(far / 500)).rounded(.up))) / 2)
    }

    /// The last three, so the You tab, History and an outing do not each make the same land again.
    private static var kept: [(key: String, land: Land)] = []

    init(grid: HeightGrid, span: Double, place: CLLocationCoordinate2D, route: [Point]) async throws {
        let grain = Float(span / 55)
        let made = await Task.detached { Self.build(grid, grain: grain, span: span, place: place, route: route) }.value
        // A tile without data is all one height; nothing is drawn rather than a made-up plain.
        guard made.high - made.low > 3, let gpu = LandGPU.shared,
              let v = gpu.device.makeBuffer(bytes: made.vertices, length: made.vertices.count * MemoryLayout<SIMD4<Float>>.stride),
              let i = gpu.device.makeBuffer(bytes: made.indices, length: made.indices.count * 4) else { throw URLError(.resourceUnavailable) }
        self.grid = grid; self.grain = grain; low = made.low; high = max(made.high, made.low + Float(max(40, span * 0.05)))
        vertices = v; indices = i; count = made.indices.count
    }

    /// A Gaussian blur, `by` cells wide.
    nonisolated static func soft(_ z: [Float], width w: Int, by sigma: Double) -> [Float] {
        let h = z.count / w, r = Int((sigma * 2.5).rounded(.up)), k = (-r...r).map { Float(exp(-Double($0 * $0) / 2 / sigma / sigma)) }, sum = k.reduce(0, +)
        var a = z, b = z
        for (dx, dy) in [(1, 0), (0, 1)] {
            a.withUnsafeBufferPointer { a in b.withUnsafeMutableBufferPointer { b in
                DispatchQueue.concurrentPerform(iterations: h) { [k] y in
                    for x in 0..<w {
                        var v: Float = 0
                        for n in -r...r { v += k[n + r] * a[min(h - 1, max(0, y + n * dy)) * w + min(w - 1, max(0, x + n * dx))] }
                        b[y * w + x] = v / sum
                    }
                }
            } }
            a = b
        }
        return a
    }

    /// A vertex is east, height in metres, south, and the slope packed beside the next: two vectors each.
    nonisolated private static func build(_ g: HeightGrid, grain: Float, span: Double, place: CLLocationCoordinate2D, route: [Point]) -> (vertices: [SIMD4<Float>], indices: [UInt32], low: Float, high: Float) {
        let w = g.width, h = g.height, sp = Float(g.spacing)
        var v: [SIMD4<Float>] = []; v.reserveCapacity(w * h * 2)
        g.values.withUnsafeBufferPointer { z in
            func at(_ x: Int, _ y: Int) -> Float { z[min(h - 1, max(0, y)) * w + min(w - 1, max(0, x))] }
            for y in 0..<h {
                for x in 0..<w {
                    v.append([(Float(x) - Float(w - 1) / 2) * sp / grain, at(x, y), (Float(y) - Float(h - 1) / 2) * sp / grain, 0])
                    // Sobel: the slope over three cells, so one odd pixel does not glint.
                    let dx = (at(x + 1, y - 1) + 2 * at(x + 1, y) + at(x + 1, y + 1) - at(x - 1, y - 1) - 2 * at(x - 1, y) - at(x - 1, y + 1)) / (8 * sp)
                    let dy = (at(x - 1, y + 1) + 2 * at(x, y + 1) + at(x + 1, y + 1) - at(x - 1, y - 1) - 2 * at(x, y - 1) - at(x + 1, y - 1)) / (8 * sp)
                    v.append([dx, dy, 0, 0])
                }
            }
        }
        var i: [UInt32] = []; i.reserveCapacity((w - 1) * (h - 1) * 6)
        for y in 0..<(h - 1) { for x in 0..<(w - 1) { let a = UInt32(y * w + x), b = a + 1, c = a + UInt32(w), d = c + 1; i += [a, c, b, b, c, d] } }
        // From the foot of the outing to its top; without a planned way, the ground nearby.
        let along = route.map { let c = g.cell($0.coordinate); return g.sample(c.x, c.y) }, c = g.cell(place), top = g.sample(c.x, c.y)
        let half = span / 2 / g.spacing
        var near: [Float] = []
        for y in stride(from: max(0, c.y - half), to: min(Double(h), c.y + half), by: 3) { for x in stride(from: max(0, c.x - half), to: min(Double(w), c.x + half), by: 3) { near.append(g.at(Int(x), Int(y))) } }
        near.sort()
        let foot = near.isEmpty ? g.low : near[near.count / 6], head = near.isEmpty ? g.high : near[near.count * 9 / 10]
        let ends = along.isEmpty ? (min(foot, top), max(head, top)) : (min(along.min()!, top), max(along.max()!, top))
        // Flat land everywhere is a missing tile.
        guard g.high - g.low > 3 else { return ([], [], 0, 0) }
        return (v, i, ends.0, max(ends.1, ends.0 + 4))
    }

    /// The height of the ground at an x and a z of the camera's space; past the edge it is the edge's.
    func ground(_ x: Float, _ z: Float) -> Float {
        let s = grain / Float(grid.spacing), half = Float(grid.width - 1) / 2
        return grid.sample(Double(min(max(x * s + half, 0), 2 * half)), Double(min(max(z * s + half, 0), 2 * half))) * Self.rise / grain
    }
    /// A place on the ground, in the camera's space. Nil outside the land.
    func point(_ p: Point) -> SIMD3<Float>? {
        let c = grid.cell(p.coordinate)
        guard c.x >= 0, c.y >= 0, c.x <= Double(grid.width - 1), c.y <= Double(grid.height - 1) else { return nil }
        let s = Float(grid.spacing) / grain
        return [(Float(c.x) - Float(grid.width - 1) / 2) * s, grid.sample(c.x, c.y) * Self.rise / grain, (Float(c.y) - Float(grid.height - 1) / 2) * s]
    }
}

/// What one picture of the land is drawn with. The same bytes as `Scene` in the shader.
struct LandScene: Equatable {
    var camera: simd_float4x4, sun: SIMD4<Float>, far: SIMD4<Float>, rim: SIMD4<Float>
    /// Away along the ground, and where the haze begins.
    var away: SIMD4<Float>
    /// Lowest, highest, height per metre, 1 when paused.
    var heights: SIMD4<Float>

    @MainActor init(_ land: Land, _ c: LandCamera, _ light: LandLight, aspect: Float, edge: Float, quiet: Bool) {
        camera = c.matrix(aspect: aspect); sun = SIMD4(light.sun, light.warm); far = SIMD4(light.far, 0); rim = light.rim
        away = SIMD4(c.away, edge); heights = [land.low, land.high, Land.rise / land.grain, quiet ? 1 : 0]
    }
}

/// Metal for the land, made once.
@MainActor final class LandGPU {
    static let shared = LandGPU()
    let device: MTLDevice, queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState, depth: MTLDepthStencilState, trees: MTLTexture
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
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: p), let depth = device.makeDepthStencilState(descriptor: d) else { return nil }
        self.device = device; self.queue = queue; self.trees = trees; self.pipeline = pipeline; self.depth = depth
    }

    func draw(_ land: Land, _ scene: LandScene, into pass: MTLRenderPassDescriptor, _ buffer: MTLCommandBuffer) {
        guard let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        var scene = scene
        e.setRenderPipelineState(pipeline); e.setDepthStencilState(depth)
        e.setVertexBuffer(land.vertices, offset: 0, index: 0)
        e.setVertexBytes(&scene, length: MemoryLayout<LandScene>.stride, index: 1); e.setFragmentBytes(&scene, length: MemoryLayout<LandScene>.stride, index: 1)
        e.setFragmentTexture(trees, index: 0)
        e.drawIndexedPrimitives(type: .triangle, indexCount: land.count, indexType: .uint32, indexBuffer: land.indices, indexBufferOffset: 0)
        e.endEncoding()
    }

    /// Compiled on the phone at first use, a few hundredths of a second.
    /// The numbers are a19-mountain.js's; there the outing climbs from 614 m to 771 m, here `h` is 0 at the outing's foot
    /// and 1 at its top, and a light and dark of the picture's trees moves the lines between pine, stone and mist.
    private static let source = """
    #include <metal_stdlib>
    using namespace metal;
    struct Scene { float4x4 camera; float4 sun, far, rim, away, heights; };
    struct Ground { float4 position [[position]]; float3 land; float2 slope; };
    vertex Ground land_vertex(uint i [[vertex_id]], const device float4 *v [[buffer(0)]], constant Scene &s [[buffer(1)]]) {
        float3 p = v[i * 2].xyz;
        Ground o; o.land = p; o.slope = v[i * 2 + 1].xy;
        o.position = s.camera * float4(p.x, p.y * s.heights.z, p.z, 1);
        return o;
    }
    fragment float4 land_fragment(Ground in [[stage_in]], constant Scene &s [[buffer(1)]], texture2d<float> trees [[texture(0)]]) {
        constexpr sampler photo(filter::linear, mip_filter::linear, address::mirrored_repeat, max_anisotropy(4));
        const float3 light = float3(.24, .68, .08);
        float2 p = in.land.xz;
        float a = dot(trees.sample(photo, p * .023).rgb, light);
        float b = dot(trees.sample(photo, float2x2(.8, .6, -.6, .8) * p * .081).rgb, light);
        float c = dot(trees.sample(photo, p * .236).rgb, light);
        float fleck = (a - .4) * .38 + (b - .38) * .49 + (c - .42) * .52;
        float h = (in.land.y - s.heights.x) / (s.heights.y - s.heights.x);
        float3 normal = normalize(float3(-in.slope.x * 1.5, 1, -in.slope.y * 1.5));
        float side = dot(normal, s.sun.xyz);
        float rim = smoothstep(.23, .94, side + fleck * .28) * smoothstep(.29, 1.04, h + .11 * fleck);
        float rock = smoothstep(.46, 1.15, h + fleck * .42 + .076 * side);
        float3 pine = mix(float3(.06, .145, .16), float3(.32, .435, .29), clamp(.38 + .61 * side + fleck * .68, 0., 1.));
        float3 stone = mix(float3(.24, .30, .356), float3(.68, .60, .51), clamp(.36 + .57 * side + fleck * .8, 0., 1.));
        float3 base = mix(pine, stone, rock) * (.94 + .54 * fleck);
        base = mix(base, float3(.18, .285, .37), .19);
        base = mix(base, s.rim.rgb + fleck * .24, rim * s.rim.a);
        float line = h * 9;
        float contour = abs(fract(line + .5) - .5) / max(fwidth(line), .001);
        base *= 1 - .15 * (1 - smoothstep(.28, 1.25, contour));
        float fog = (1 - smoothstep(-1.1, .3, h + .064 * fleck)) * .48;
        float behind = dot(in.land.xz, s.away.xz) - s.away.w;
        float dist = smoothstep(-4., 60., behind) * .92;
        base = mix(base, float3(.76, .82, .84), fog);
        base = mix(base, s.far.rgb, dist);
        if (s.heights.w > .5) base = min(mix(float3(dot(base, float3(.213, .715, .072))), base, .22) * 1.14, 1.);
        // The last hills let the sky through, so the land has no edge.
        return float4(base, 1) * (1 - smoothstep(44., 80., behind));
    }
    """
}

/// The land in a page. Drawn only when something about it changes, never by itself: an outing lasts for hours.
struct LandSurface: UIViewRepresentable {
    var land: Land, camera: LandCamera, light: LandLight, edge: Float, quiet: Bool
    /// Drawn in the same moment as what lies over it: a line on land that moves must not swim.
    var together = false

    func makeUIView(context: Context) -> MTKView {
        let v = MTKView(frame: .zero, device: LandGPU.shared?.device)
        v.isPaused = true; v.enableSetNeedsDisplay = true; v.delegate = context.coordinator
        v.colorPixelFormat = .bgra8Unorm; v.depthStencilPixelFormat = .depth32Float; v.sampleCount = LandGPU.samples
        v.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0); v.isOpaque = false
        (v.layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        v.isUserInteractionEnabled = false; v.presentsWithTransaction = together
        return v
    }
    func updateUIView(_ v: MTKView, context: Context) {
        let new = Coordinator.Shown(land: ObjectIdentifier(land), camera: camera, light: light, edge: edge, quiet: quiet)
        guard new != context.coordinator.shown else { return }
        context.coordinator.shown = new; context.coordinator.surface = self
        v.setNeedsDisplay()
    }
    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor final class Coordinator: NSObject, MTKViewDelegate {
        struct Shown: Equatable { var land: ObjectIdentifier, camera: LandCamera, light: LandLight, edge: Float, quiet: Bool }
        var shown: Shown?, surface: LandSurface?
        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { view.setNeedsDisplay() }
        func draw(in view: MTKView) {
            guard let s = surface, let gpu = LandGPU.shared, view.drawableSize.height > 0, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable, let buffer = gpu.queue.makeCommandBuffer() else { return }
            gpu.draw(s.land, LandScene(s.land, s.camera, s.light, aspect: Float(view.drawableSize.width / view.drawableSize.height), edge: s.edge, quiet: s.quiet), into: pass, buffer)
            if s.together { buffer.commit(); buffer.waitUntilScheduled(); drawable.present() } else { buffer.present(drawable); buffer.commit() }
        }
    }
}
