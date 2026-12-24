import CoreLocation
import Metal
import RealityKit
import SwiftUI

/// Cursive's own 3D relief of a real place, in RealityKit: a matte model coloured by height (the skin's colours), fine
/// contours every 100 ft, one sun whose direction, colour and strength come from the hour (SkyMoment), soft shadows,
/// the route as one warm line, friends as faces, and a cloud sea at the forecast height. No satellite imagery.
@MainActor final class TerrainModel {
    static let exaggeration: Float = 1.6
    /// Model units per metre.
    static let scale: Float = 0.01

    let root = Entity()
    let pivot = Entity()
    let camera = PerspectiveCamera()
    let sun = DirectionalLight()
    let sea = ModelEntity()
    let sky = ModelEntity()
    /// The ground alone: what the explorer's camera frames and turns round. Not the root: that holds the sky sphere,
    /// eight times wider, which framed the land as a postage stamp with the sphere's round edge in the corners.
    let land: ModelEntity
    let grid: HeightGrid
    let skin: Skin
    /// The summit in model space, and its height in metres.
    let top: SIMD3<Float>
    let summitMetres: Double
    let radius: Float
    private var seaHeight: Float = 0
    /// When the flight now playing began.
    var began = Date.now

    init(grid: HeightGrid, summit: CLLocationCoordinate2D, route: [CLLocationCoordinate2D] = [], faces: [String] = [], skin: Skin = .sage) async throws {
        self.grid = grid; self.skin = skin
        let s = Self.scale, sp = Float(grid.spacing) * s
        let w = Float(grid.width - 1) * sp, d = Float(grid.height - 1) * sp
        radius = max(w, d) / 2
        func point(_ fx: Double, _ fy: Double, lift: Float = 0) -> SIMD3<Float> {
            [Float(fx) * sp - w / 2, (grid.sample(fx, fy) - grid.low) * Self.exaggeration * s + lift, Float(fy) * sp - d / 2]
        }
        let sc = grid.cell(summit)
        top = point(sc.x, sc.y)
        summitMetres = Double(grid.sample(sc.x, sc.y))

        // The ground: one mesh, its colour and contours baked into a texture off the main thread.
        let image = await Task.detached { [grid, skin] in Self.texture(grid, skin: skin) }.value
        let texture = try await TextureResource(image: image, options: .init(semantic: .color))
        var ground = PhysicallyBasedMaterial()
        ground.baseColor = .init(texture: .init(texture)); ground.roughness = .init(floatLiteral: 1); ground.metallic = .init(floatLiteral: 0)
        land = ModelEntity(mesh: try Self.mesh(grid), materials: [ground])
        land.components.set(GroundingShadowComponent(castsShadow: true, receivesShadow: true))
        root.addChild(land)

        // The sky: a large inside-out sphere, its gradient set by the hour.
        sky.model = ModelComponent(mesh: .generateSphere(radius: radius * 8), materials: [UnlitMaterial(color: .white)])
        sky.scale = [-1, 1, 1]
        root.addChild(sky)

        // The sun: one directional light with soft shadows.
        sun.light.intensity = 3_000
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: radius * 4, depthBias: 2)
        root.addChild(sun)

        // The route: one warm line lifted just above the ground.
        // One connected line: only the last run of the route that stays on the model (the road can leave the tile and
        // come back), drawn in short pieces that follow the ground instead of cutting under it.
        let all = route.map { grid.cell($0) }
        let inside = { (c: (x: Double, y: Double)) in c.x >= 0 && c.y >= 0 && c.x < Double(grid.width - 1) && c.y < Double(grid.height - 1) }
        var cells: [(x: Double, y: Double)] = []
        for c in all.reversed() { if inside(c) { cells.insert(c, at: 0) } else if !cells.isEmpty { break } }
        var pts: [SIMD3<Float>] = []
        for (a, b) in zip(cells, cells.dropFirst()) {
            let n = max(1, Int((hypot(b.x - a.x, b.y - a.y) / 0.5).rounded(.up)))
            for k in 0..<n { let t = Double(k) / Double(n); pts.append(point(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, lift: 0.12)) }
        }
        if let last = cells.last { pts.append(point(last.x, last.y, lift: 0.12)) }
        if pts.count > 600 { let step = (pts.count + 599) / 600; pts = stride(from: 0, to: pts.count, by: step).map { pts[$0] } + [pts.last!] }
        let warm = UnlitMaterial(color: UIColor(red: 1, green: 0.561, blue: 0.302, alpha: 1)) // sunrise orange #FF8F4D
        for (a, b) in zip(pts, pts.dropFirst()) {
            let v = b - a, len = simd_length(v)
            guard len > 0.001 else { continue }
            let piece = ModelEntity(mesh: .generateCylinder(height: len, radius: 0.07), materials: [warm])
            piece.position = (a + b) / 2
            piece.orientation = simd_quatf(from: [0, 1, 0], to: v / len)
            root.addChild(piece)
        }
        // Friends: faces standing on the route, always turned to the camera.
        for (i, name) in faces.enumerated() where !pts.isEmpty {
            let p = pts[min(pts.count - 1, (i + 1) * pts.count / (faces.count + 1))]
            var m = UnlitMaterial(); m.color = .init(texture: .init(try await TextureResource(image: Self.face(name).cgImage!, options: .init(semantic: .color))))
            m.blending = .transparent(opacity: .init(floatLiteral: 1))
            let disc = ModelEntity(mesh: .generatePlane(width: 1.3, height: 1.3), materials: [m])
            disc.position = p + [0, 0.9, 0]
            disc.components.set(BillboardComponent())
            root.addChild(disc)
        }
        // The summit marker.
        let dot = ModelEntity(mesh: .generateSphere(radius: 0.18), materials: [UnlitMaterial(color: .white)])
        dot.position = top + [0, 0.2, 0]
        root.addChild(dot)

        // The cloud sea: soft translucent noise, a little larger than the ground.
        var cm = UnlitMaterial(applyPostProcessToneMap: false)
        cm.color = .init(texture: .init(try await TextureResource(image: Self.cloud.cgImage!, options: .init(semantic: .color))))
        cm.blending = .transparent(opacity: 0.92)
        sea.model = ModelComponent(mesh: .generatePlane(width: w * 1.6, depth: d * 1.6), materials: [cm])
        sea.isEnabled = false
        root.addChild(sea)

        // Camera on a pivot over the summit, looking down at about 27 degrees.
        camera.camera.fieldOfViewInDegrees = 34
        let r = radius * 1.9
        camera.position = [0, r * 0.5, r]
        camera.look(at: [0, top.y * 0.2, -r * 0.08], from: camera.position, relativeTo: pivot)
        pivot.position = [top.x, 0, top.z]
        pivot.addChild(camera)
        root.addChild(pivot)
        apply(nil, animated: false)
    }

    /// The hour: the sun's direction, colour and strength, the sky, and the cloud sea's height. Nil is a calm default:
    /// a soft sun from the upper left and no cloud sea. With `paperSky` there is no sky: the page's paper shows behind
    /// the land, so a card has no band of the hour's colour over it.
    func apply(_ m: SkyMoment?, animated: Bool, paperSky: Bool = false) {
        let light = m?.light ?? simd_normalize(SIMD3<Float>(0.55, -0.62, 0.55))
        let strength = m?.lightStrength ?? 1
        let colour = m?.lightColour ?? [1, 0.96, 0.9]
        sun.look(at: top + light * 10, from: top, relativeTo: root)
        sun.light.intensity = 600 + 3_400 * strength
        sun.light.color = UIColor(red: CGFloat(colour.x), green: CGFloat(colour.y), blue: CGFloat(colour.z), alpha: 1)
        let tones: (SIMD3<Float>, SIMD3<Float>) = m.map { (skin.ownSky ? skin.skyTones.0 : $0.skyTop, skin.ownSky ? skin.skyTones.1 : $0.skyBottom) } ?? skin.skyTones
        sky.isEnabled = !paperSky
        sky.model?.materials = [UnlitMaterial(texture: Self.gradient(tones, haze: true))].compactMap { $0 }
        if let metres = m?.cloudTop(ground: Double(grid.low), summit: summitMetres) {
            let y = (Float(metres) - grid.low) * Self.exaggeration * Self.scale
            sea.isEnabled = true
            if animated {
                var t = sea.transform; t.translation = [top.x, y, top.z]
                sea.move(to: t, relativeTo: root, duration: 0.35, timingFunction: .easeOut)
            } else { sea.position = [top.x, y, top.z] }
        } else { sea.isEnabled = false }
    }

    /// One frame of the slow orbit: a full turn in two minutes.
    func orbit(_ dt: Double) { pivot.orientation = simd_quatf(angle: Float(dt) * 2 * .pi / 120, axis: [0, 1, 0]) * pivot.orientation }

    /// The route flight: the camera turns and comes a little closer over six seconds, easing out, and always keeps the
    /// whole block of land in the card, centred, so no edge is cut and no sky is left over (coordinator, a97094c).
    func fly(at t: Double, from start: Transform) {
        let u = Float(min(1, t / 6)), e = 1 - pow(1 - u, 3)
        pivot.orientation = simd_quatf(angle: -0.9 + 1.25 * e, axis: [0, 1, 0])
        var c = start; c.translation = simd_normalize(SIMD3<Float>(0, 0.75, 1)) * radius * (4.5 - 0.3 * e)
        camera.transform = c
        camera.look(at: [0, top.y * 0.25, 0], from: c.translation, relativeTo: pivot)
    }

    /// A still of the model, for the place page when there is no great photo, cards and the film.
    /// Frame the ground for a card: steeply down from the south so the land fills the picture, with no sky in it.
    /// A card's still: the whole block of land at an angle, lit from the north-west, on the page's paper, as the ticket
    /// draws it (coordinator, 2026-12-21: Dallas's land was a grey flat map seen from above).
    func frameForCard() {
        pivot.orientation = simd_quatf(angle: 0.35, axis: [0, 1, 0])
        camera.position = simd_normalize(SIMD3<Float>(0, 0.75, 1)) * radius * 3.6
        camera.look(at: [0, top.y * 0.25, 0], from: camera.position, relativeTo: pivot)
        sun.look(at: .zero, from: SIMD3<Float>(-1, 1.3, -0.7) * radius, relativeTo: nil)
        sky.isEnabled = false
        onPaper = true
    }
    /// The still's background: the paper, not the low ground's colour.
    private var onPaper = false

    func image(size: CGSize) async throws -> UIImage {
        let renderer = try RealityRenderer()
        renderer.entities.append(root)
        renderer.activeCamera = camera
        renderer.lighting.resource = try? await EnvironmentResource(equirectangular: Self.gradient(skin.skyTones, size: CGSize(width: 64, height: 32))!.cgImage!)
        let edge = skin.ramp.first?.1 ?? [0.5, 0.5, 0.5]
        renderer.cameraSettings.colorBackground = .color(onPaper ? UIColor(red: 1, green: 0.996, blue: 0.98, alpha: 1).cgColor
                                                         : UIColor(red: CGFloat(edge.x), green: CGFloat(edge.y), blue: CGFloat(edge.z), alpha: 1).cgColor)
        renderer.cameraSettings.antialiasing = .multisample4X
        let device = MTLCreateSystemDefaultDevice()!
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: Int(size.width), height: Int(size.height), mipmapped: false)
        desc.usage = [.renderTarget, .shaderRead]; desc.storageMode = .shared
        let target = device.makeTexture(descriptor: desc)!
        try renderer.update(0)
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            do {
                try renderer.updateAndRender(deltaTime: 0, cameraOutput: .init(.singleProjection(colorTexture: target)), onComplete: { _ in done.resume() })
            } catch { done.resume() }
        }
        renderer.entities.removeAll()
        var bytes = [UInt8](repeating: 0, count: Int(size.width * size.height) * 4)
        target.getBytes(&bytes, bytesPerRow: Int(size.width) * 4, from: MTLRegionMake2D(0, 0, Int(size.width), Int(size.height)), mipmapLevel: 0)
        let ctx = CGContext(data: &bytes, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: Int(size.width) * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        return UIImage(cgImage: ctx.makeImage()!)
    }

    // MARK: Building

    /// One vertex of the ground: position, normal, texture coordinate.
    private struct Vertex { var position: SIMD3<Float>; var normal: SIMD3<Float>; var uv: SIMD2<Float> }

    /// The ground as a LowLevelMesh, filled straight into its buffers (MeshDescriptor took 30 s for this grid).
    private static func mesh(_ g: HeightGrid) throws -> MeshResource {
        let s = scale, sp = Float(g.spacing) * s
        let w = Float(g.width - 1) * sp, d = Float(g.height - 1) * sp
        let vertices = g.width * g.height, indices = (g.width - 1) * (g.height - 1) * 6
        let desc = LowLevelMesh.Descriptor(
            vertexCapacity: vertices,
            vertexAttributes: [
                .init(semantic: .position, format: .float3, offset: MemoryLayout<Vertex>.offset(of: \.position)!),
                .init(semantic: .normal, format: .float3, offset: MemoryLayout<Vertex>.offset(of: \.normal)!),
                .init(semantic: .uv0, format: .float2, offset: MemoryLayout<Vertex>.offset(of: \.uv)!),
            ],
            vertexLayouts: [.init(bufferIndex: 0, bufferStride: MemoryLayout<Vertex>.stride)],
            indexCapacity: indices, indexType: .uint32)
        let mesh = try LowLevelMesh(descriptor: desc)
        var top: Float = 0
        let low = g.low // computed: read it once, not per vertex
        mesh.withUnsafeMutableBytes(bufferIndex: 0) { raw in
            let v = raw.bindMemory(to: Vertex.self)
            for y in 0..<g.height {
                for x in 0..<g.width {
                    let h = (g.at(x, y) - low) * exaggeration * s
                    top = max(top, h)
                    let dx = (g.at(x + 1, y) - g.at(x - 1, y)) * exaggeration * s, dz = (g.at(x, y + 1) - g.at(x, y - 1)) * exaggeration * s
                    v[y * g.width + x] = Vertex(position: [Float(x) * sp - w / 2, h, Float(y) * sp - d / 2],
                                                normal: simd_normalize(SIMD3<Float>(-dx, 2 * sp, -dz)),
                                                uv: [Float(x) / Float(g.width - 1), 1 - Float(y) / Float(g.height - 1)])
                }
            }
        }
        mesh.withUnsafeMutableIndices { raw in
            let idx = raw.bindMemory(to: UInt32.self)
            var n = 0
            for y in 0..<(g.height - 1) {
                for x in 0..<(g.width - 1) {
                    let a = UInt32(y * g.width + x), b = a + 1, c = a + UInt32(g.width), e = c + 1
                    for i in [a, c, b, b, c, e] { idx[n] = i; n += 1 }
                }
            }
        }
        mesh.parts.replaceAll([LowLevelMesh.Part(indexCount: indices, topology: .triangle,
                                                 bounds: BoundingBox(min: [-w / 2, 0, -d / 2], max: [w / 2, top, d / 2]))])
        return try MeshResource(from: mesh)
    }

    /// The ground's colour: the skin's ramp by height, steep faces a touch darker so the shape reads, and contour lines
    /// every 100 ft (every fifth a little stronger), drawn anti-aliased from the height's slope so they stay one hairline.
    nonisolated static func texture(_ g: HeightGrid, skin: Skin, perCell k: Int = 3) -> CGImage {
        let W = (g.width - 1) * k + 1, H = (g.height - 1) * k + 1
        var h = [Float](repeating: 0, count: W * H)
        var px = [UInt8](repeating: 255, count: W * H * 4)
        let lo = g.low, span = max(1, g.high - g.low), contour: Float = 30.48, stops = skin.ramp, strength = skin.contour
        let ink = skin.lineInk, shade = skin.hillshade, sun = simd_normalize(SIMD3<Float>(-0.5, -0.5, 0.7))
        let metresPerPixel = Float(g.spacing) / Float(k), inv = 1 / Float(k)
        g.values.withUnsafeBufferPointer { v in
            h.withUnsafeMutableBufferPointer { h in
                // The height, upsampled once (bilinear).
                for j in 0..<H {
                    let fy = Float(j) * inv, y0 = min(g.height - 2, Int(fy)), ty = fy - Float(y0)
                    for i in 0..<W {
                        let fx = Float(i) * inv, x0 = min(g.width - 2, Int(fx)), tx = fx - Float(x0)
                        let o = y0 * g.width + x0
                        let a = v[o] + (v[o + 1] - v[o]) * tx, b = v[o + g.width] + (v[o + g.width + 1] - v[o + g.width]) * tx
                        h[j * W + i] = a + (b - a) * ty
                    }
                }
                px.withUnsafeMutableBufferPointer { px in
                    for j in 0..<H {
                        let up = max(0, j - 1) * W, down = min(H - 1, j + 1) * W, row = j * W
                        for i in 0..<W {
                            let z = h[row + i]
                            var c = ramp((z - lo) / span, stops)
                            let gx = (h[row + min(W - 1, i + 1)] - h[row + max(0, i - 1)]) * 0.5
                            let gy = (h[down + i] - h[up + i]) * 0.5
                            let slope = max(0.0001, (gx * gx + gy * gy).squareRoot())
                            // Steeper is a little darker: up to 14% at 45 degrees and beyond.
                            c *= 1 - min(0.14, slope / metresPerPixel * 0.14)
                            if shade > 0 {
                                // Lambert light from the north-west on the slope, twice exaggerated; flat ground is 1.
                                // The slope across a whole grid cell either side, so the light follows the land, not the cells.
                                let cx = (h[row + min(W - 1, i + k)] - h[row + max(0, i - k)]) / (2 * Float(k) * metresPerPixel)
                                let cy = (h[min(H - 1, j + k) * W + i] - h[max(0, j - k) * W + i]) / (2 * Float(k) * metresPerPixel)
                                let n = simd_normalize(SIMD3<Float>(-cx * 2, -cy * 2, 1))
                                let lit = max(0, simd_dot(n, sun)) / sun.z
                                c = simd_clamp(c * (1 + shade * (lit - 1)), SIMD3<Float>(repeating: 0), SIMD3<Float>(repeating: 1))
                            }
                            let f = z / contour, frac = f - f.rounded(.down), dist = min(frac, 1 - frac) * contour / slope
                            let line = max(0, 1 - dist / 0.6)
                            let kx = line * strength * (Int(f.rounded()) % 5 == 0 ? 1.8 : 1)
                            c = kx >= 0 ? c + (ink - c) * min(1, kx) : c + (SIMD3<Float>(0.92, 0.95, 1) - c) * min(1, -kx)
                            let o = (row + i) * 4
                            px[o] = UInt8(min(255, max(0, c.x * 255))); px[o + 1] = UInt8(min(255, max(0, c.y * 255))); px[o + 2] = UInt8(min(255, max(0, c.z * 255)))
                        }
                    }
                }
            }
        }
        let ctx = CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        return ctx.makeImage()!
    }

    nonisolated static func ramp(_ t: Float, _ stops: [(Float, SIMD3<Float>)]) -> SIMD3<Float> {
        for n in 1..<stops.count where t <= stops[n].0 {
            let a = stops[n - 1], b = stops[n], u = (t - a.0) / max(0.0001, b.0 - a.0)
            return a.1 + (b.1 - a.1) * u
        }
        return stops[stops.count - 1].1
    }

    /// A vertical gradient, top colour to bottom, for the sky sphere and the light around the model.
    /// With `haze`, the half below the horizon (what the camera sees behind the model) is a pale mist of the low sky.
    static func gradient(_ c: (SIMD3<Float>, SIMD3<Float>), haze: Bool = false, size: CGSize = CGSize(width: 4, height: 256)) -> UIImage? {
        UIGraphicsImageRenderer(size: size, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { ctx in
            let a = UIColor(red: CGFloat(c.0.x), green: CGFloat(c.0.y), blue: CGFloat(c.0.z), alpha: 1)
            let b = UIColor(red: CGFloat(c.1.x), green: CGFloat(c.1.y), blue: CGFloat(c.1.z), alpha: 1)
            let m = c.1 + (SIMD3<Float>(1, 1, 1) - c.1) * 0.65
            let mist = UIColor(red: CGFloat(m.x), green: CGFloat(m.y), blue: CGFloat(m.z), alpha: 1)
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [a.cgColor, b.cgColor, (haze ? mist : b).cgColor, (haze ? mist : b).cgColor] as CFArray,
                               locations: [0, 0.5, 0.6, 1])!
            ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
    }

    /// Soft white cloud with gentle noise, fading out at the edges. Made once.
    static let cloud = cloudImage()
    static func cloudImage(size n: Int = 256) -> UIImage {
        var rng = SystemRandomNumberGenerator()
        func layer(_ cells: Int) -> [Float] { (0..<((cells + 1) * (cells + 1))).map { _ in Float.random(in: 0...1, using: &rng) } }
        let octaves = [(6, Float(0.55)), (14, 0.3), (32, 0.15)].map { ($0.0, $0.1, layer($0.0)) }
        var px = [UInt8](repeating: 0, count: n * n * 4)
        for y in 0..<n {
            for x in 0..<n {
                var v: Float = 0
                for (cells, weight, l) in octaves {
                    let fx = Float(x) / Float(n) * Float(cells), fy = Float(y) / Float(n) * Float(cells)
                    let x0 = Int(fx), y0 = Int(fy), tx = fx - Float(x0), ty = fy - Float(y0)
                    let s = { (i: Int, j: Int) in l[j * (cells + 1) + i] }
                    let a = s(x0, y0) * (1 - tx) + s(x0 + 1, y0) * tx, b = s(x0, y0 + 1) * (1 - tx) + s(x0 + 1, y0 + 1) * tx
                    v += (a * (1 - ty) + b * ty) * weight
                }
                let ex = Float(x) / Float(n) - 0.5, ey = Float(y) / Float(n) - 0.5
                let edge = max(0, 1 - pow(sqrt(ex * ex + ey * ey) / 0.5, 3))
                let alpha = (0.55 + 0.4 * v) * edge
                let o = (y * n + x) * 4, white = min(253, 244 + 9 * min(v, 1))
                // Premultiplied.
                px[o] = UInt8(white * alpha); px[o + 1] = UInt8(white * alpha); px[o + 2] = UInt8((white + 2) * alpha); px[o + 3] = UInt8(min(1, alpha) * 255)
            }
        }
        let ctx = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return UIImage(cgImage: ctx.makeImage()!)
    }


    static func face(_ text: String) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 128, height: 128)).image { _ in
            UIColor(red: 0.98, green: 0.97, blue: 0.94, alpha: 1).setFill(); UIBezierPath(ovalIn: CGRect(x: 4, y: 4, width: 120, height: 120)).fill()
            UIColor(red: 0.14, green: 0.22, blue: 0.18, alpha: 1).setStroke(); let p = UIBezierPath(ovalIn: CGRect(x: 6, y: 6, width: 116, height: 116)); p.lineWidth = 8; p.stroke()
            let a: [NSAttributedString.Key: Any] = [.font: Kit.uiFont("Inter", 44, 600), .foregroundColor: UIColor(red: 0.13, green: 0.15, blue: 0.13, alpha: 1)]
            let s = NSString(string: text), z = s.size(withAttributes: a)
            s.draw(at: CGPoint(x: 64 - z.width / 2, y: 64 - z.height / 2), withAttributes: a)
        }
    }
}

extension UnlitMaterial {
    /// An unlit material showing an image, as drawn (no tone mapping, so the sky keeps its colour).
    @MainActor init?(texture image: UIImage?) {
        guard let cg = image?.cgImage, let t = try? TextureResource(image: cg, options: .init(semantic: .color)) else { return nil }
        self.init(applyPostProcessToneMap: false); color = .init(texture: .init(t))
    }
}

/// The live model in a page. Orbit on a place, the route flight on a plan, still under Reduce Motion or when asked.
struct TerrainView: View {
    enum Mode { case orbit, flight, still }
    var summit: CLLocationCoordinate2D
    var route: [CLLocationCoordinate2D] = []
    var faces: [String] = []
    var mode = Mode.orbit
    /// The hour drawn: sun, sky and cloud sea. Nil is the calm default.
    var moment: SkyMoment?
    /// The colour set; nil is the person's chosen skin.
    var skin: Skin?
    /// Drag to orbit and pinch to zoom. Off inside scrolling pages, where TerrainExplorer opens it full screen instead.
    var touch = false
    /// A card on the page: no sky, the page's paper behind, so only the land and the route show.
    var paperSky = false
    var metres: Double = 6_000
    /// A change flies the route again on the model already there, so the card never blanks.
    var replay = 0
    @State private var model: TerrainModel?
    @State private var failed = false
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack {
            paperSky ? Kit.paper : Kit.warm
            if let model {
                RealityView { content in
                    content.camera = .virtual
                    content.add(model.root)
                    if touch { content.cameraTarget = model.land }
                    if let env = try? await EnvironmentResource(equirectangular: TerrainModel.gradient(model.skin.skyTones, size: CGSize(width: 64, height: 32))!.cgImage!) {
                        model.root.components.set(ImageBasedLightComponent(source: .single(env), intensityExponent: 0.4))
                        model.root.components.set(ImageBasedLightReceiverComponent(imageBasedLight: model.root))
                    }
                    let start = model.camera.transform; model.began = .now
                    _ = content.subscribe(to: SceneEvents.Update.self) { e in
                        guard !still, !touch else { return }
                        switch mode {
                        case .orbit: model.orbit(e.deltaTime)
                        case .flight: model.fly(at: Date.now.timeIntervalSince(model.began), from: start)
                        case .still: break
                        }
                    }
                } update: { _ in
                    model.apply(moment, animated: !still, paperSky: paperSky)
                }
                .realityViewCameraControls(touch ? .orbit : .none)
            } else if failed {
                Text("The 3D model needs a connection the first time.").kitType(.secondary).foregroundStyle(Kit.muted).padding(Spacing.x24)
            }
        }
        .onChange(of: replay) { model?.began = .now }
        .task(id: "\(summit.latitude),\(skin ?? Skin.current(pro: store.pro))") {
            do {
                let g = try await Relief.grid(around: summit, metres: metres)
                model = try await TerrainModel(grid: g, summit: summit, route: route, faces: faces, skin: skin ?? Skin.current(pro: store.pro))
            } catch { failed = true }
        }
        .accessibilityElement().accessibilityLabel("3D model of the mountain")
    }
}

/// The model full screen, as a toy: drag to turn it, pinch to come closer.
struct TerrainExplorer: View {
    var title: String
    var summit: CLLocationCoordinate2D
    var route: [CLLocationCoordinate2D] = []
    var faces: [String] = []
    var moment: SkyMoment?
    var skin: Skin?
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        TerrainView(summit: summit, route: route, faces: faces, mode: .still, moment: moment, skin: skin, touch: true, metres: 9_000)
            .ignoresSafeArea()
            .overlay(alignment: .top) {
                HStack {
                    Button { dismiss() } label: { Image(systemName: "xmark") }.buttonStyle(Circled()).accessibilityLabel("Close")
                    Spacer()
                    Text(title).font(Kit.headline).foregroundStyle(Kit.ink)
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)
                }
                .padding(.horizontal, Spacing.margin).padding(.top, Spacing.x8)
            }
            .overlay(alignment: .bottom) {
                Text("Drag to turn · pinch to zoom").kitType(.secondary).foregroundStyle(Kit.ink)
                    .padding(.horizontal, Spacing.x16).padding(.vertical, Spacing.x8).background(Kit.paper, in: .capsule).padding(.bottom, Spacing.x24)
            }
    }
}
