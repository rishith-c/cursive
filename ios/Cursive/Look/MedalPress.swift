import Accelerate
import CoreGraphics
import CoreText
import Foundation
import Metal
import simd

/// What is struck on a medal, in words and shapes only: no maps, no positions on the earth.
struct MedalDie: Sendable {
    /// The way on the face: x to the right, y up, the coin's radius 1.
    var way: [SIMD2<Float>] = []
    /// Heights of the land under it, 0 to 1, in rows from the top; empty for a plain field.
    var land: [Float] = [], landSide = 0
    /// Along the top and the foot of the front.
    var top = "", foot = ""
    /// On the back: what it was given for, the large number, what else was measured, and the maker.
    var why = "", large = "", small = "", maker = "Cursive"
    /// The height line, left to right, 0 to 1.
    var profile: [Float] = []
    var gold = false
}

/// How a medal is held at one moment.
struct MedalPose: Equatable, Sendable {
    /// Turned round its upright axis, and tipped, in radians.
    var spin: Float = 0, tip: Float = 0
    /// How much of the way is engraved, 0 to 1.
    var carved: Float = 1
    /// The coin's radius as a part of half the picture's width, and its middle in the same measure.
    var size: Float = 0.94, middle: SIMD2<Float> = .zero
}

/// The dies cut into pictures the GPU reads.
@MainActor final class MedalStamp {
    let front: MTLTexture, back: MTLTexture, land: MTLTexture, way: MTLTexture, gold: Float, relief: Float
    fileprivate init(front: MTLTexture, back: MTLTexture, land: MTLTexture, way: MTLTexture, gold: Float, relief: Float) { self.front = front; self.back = back; self.land = land; self.way = way; self.gold = gold; self.relief = relief }
}

/// Strikes medals and draws them.
@MainActor final class MedalPress {
    static let shared = MedalPress()
    let device: MTLDevice, queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState, cut: MTLComputePipelineState
    private struct Uniforms { var turn: simd_float4x4, size: SIMD2<Float>, middle: SIMD2<Float>, radius: Float, carved: Float, gold: Float, relief: Float, land: Float, samples: Float, way: SIMD2<Float> }

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(), let library = try? device.makeLibrary(source: MedalShader.source, options: nil),
              let kernel = library.makeFunction(name: "medal_way"), let cut = try? device.makeComputePipelineState(function: kernel) else { return nil }
        let p = MTLRenderPipelineDescriptor()
        p.vertexFunction = library.makeFunction(name: "medal_vertex"); p.fragmentFunction = library.makeFunction(name: "medal_fragment")
        p.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: p) else { return nil }
        self.device = device; self.queue = queue; self.pipeline = pipeline; self.cut = cut
    }

    func strike(_ die: MedalDie) async -> MedalStamp? {
        let side = MedalFace.side
        async let a = Task.detached(priority: .userInitiated) { MedalFace.front(die) }.value
        async let b = Task.detached(priority: .userInitiated) { MedalFace.back(die) }.value
        let (front, back) = await (a, b)
        guard let buffer = queue.makeCommandBuffer(),
              let f = texture(.r8Unorm, side, front, row: side), let k = texture(.r8Unorm, side, back, row: side),
              let land = die.land.isEmpty ? texture(.r16Float, 1, [Float16(0)], row: 2) : texture(.r16Float, die.landSide, die.land.map { Float16($0) }, row: die.landSide * 2) else { return nil }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rg16Float, width: side / 2, height: side / 2, mipmapped: true)
        d.usage = [.shaderRead, .shaderWrite]; d.storageMode = .private
        guard let way = device.makeTexture(descriptor: d) else { return nil }
        // The steps of the way with how far along each begins and ends.
        var steps: [SIMD4<Float>] = [], along: [SIMD2<Float>] = [], gone: Float = 0
        let all = max(1e-6, zip(die.way, die.way.dropFirst()).reduce(Float(0)) { $0 + simd_distance($1.0, $1.1) })
        for (p, q) in zip(die.way, die.way.dropFirst()) {
            let l = simd_distance(p, q); steps.append(SIMD4(lowHalf: p, highHalf: q)); along.append([gone / all, (gone + l) / all]); gone += l
        }
        if steps.isEmpty { steps = [SIMD4(9, 9, 9, 9)]; along = [[0, 0]] }
        if let e = buffer.makeComputeCommandEncoder() {
            var count = UInt32(steps.count)
            e.setComputePipelineState(cut); e.setTexture(way, index: 0)
            e.setBuffer(device.makeBuffer(bytes: steps, length: steps.count * 16), offset: 0, index: 0)
            e.setBuffer(device.makeBuffer(bytes: along, length: along.count * 8), offset: 0, index: 1)
            e.setBytes(&count, length: 4, index: 2)
            let w = cut.threadExecutionWidth, h = cut.maxTotalThreadsPerThreadgroup / w, n = side / 2
            e.dispatchThreadgroups(MTLSize(width: (n + w - 1) / w, height: (n + h - 1) / h, depth: 1), threadsPerThreadgroup: MTLSize(width: w, height: h, depth: 1))
            e.endEncoding()
        }
        if let e = buffer.makeBlitCommandEncoder() {
            for t in [f, k, land, way] where t.mipmapLevelCount > 1 { e.generateMipmaps(for: t) }
            e.endEncoding()
        }
        await withCheckedContinuation { done in buffer.addCompletedHandler { _ in done.resume() }; buffer.commit() }
        return MedalStamp(front: f, back: k, land: land, way: way, gold: die.gold ? 1 : 0, relief: 0.088)
    }

    private func texture<T>(_ format: MTLPixelFormat, _ side: Int, _ bytes: [T], row: Int) -> MTLTexture? {
        guard bytes.count == side * side else { return nil }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: side, height: side, mipmapped: side > 1)
        d.usage = .shaderRead; d.storageMode = .shared
        let t = device.makeTexture(descriptor: d)
        bytes.withUnsafeBytes { t?.replace(region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: row) }
        return t
    }

    /// `fine`: four rays for each point, for a medal that is still.
    func draw(_ s: MedalStamp, _ pose: MedalPose, width: Int, height: Int, fine: Bool, into pass: MTLRenderPassDescriptor, _ buffer: MTLCommandBuffer) {
        guard let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        let half = Float(width) / 2, radius = half * pose.size
        let turn = simd_quatf(angle: pose.tip, axis: [1, 0, 0]) * simd_quatf(angle: pose.spin, axis: [0, 1, 0])
        var u = Uniforms(turn: simd_float4x4(turn), size: [Float(width), Float(height)], middle: [half * (1 + pose.middle.x), Float(height) / 2 - half * pose.middle.y],
                         radius: radius, carved: pose.carved >= 1 ? 2 : pose.carved * 1.005 - 0.004, gold: s.gold, relief: s.relief, land: s.land.width > 1 ? 1 : 0, samples: fine ? 4 : 2, way: .zero)
        e.setRenderPipelineState(pipeline)
        e.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        e.setFragmentTextures([s.front, s.back, s.land, s.way], range: 0..<4)
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        e.endEncoding()
    }

    /// One picture, clear round the coin.
    func still(_ s: MedalStamp, _ pose: MedalPose = MedalPose(), side: Int) async -> CGImage? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: side, height: side, mipmapped: false)
        d.usage = .renderTarget; d.storageMode = .shared
        guard let out = device.makeTexture(descriptor: d), let buffer = queue.makeCommandBuffer() else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = out; pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        draw(s, pose, width: side, height: side, fine: true, into: pass, buffer)
        await withCheckedContinuation { done in buffer.addCompletedHandler { _ in done.resume() }; buffer.commit() }
        guard buffer.status == .completed, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), let bytes = ctx.data else { return nil }
        out.getBytes(bytes, bytesPerRow: side * 4, from: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0)
        return ctx.makeImage()
    }
}

/// The words and the height line, drawn flat: white is raised.
enum MedalFace {
    static let side = 2048

    static func front(_ d: MedalDie) -> [UInt8] {
        paint { c in
            arc(d.top, c, radius: 0.785, size: 0.134, weight: 760, most: 2.75, foot: false)
            arc(d.foot, c, radius: 0.785, size: 0.100, weight: 700, most: 2.0, foot: true)
        }
    }
    static func back(_ d: MedalDie) -> [UInt8] {
        paint { c in
            // The climb of the outing, as a range that stands on the lower ring.
            if d.profile.count > 2 {
                let low: CGFloat = -0.40, tall: CGFloat = 0.30, w: CGFloat = 0.72, path = CGMutablePath()
                path.move(to: CGPoint(x: -w, y: -1))
                for (i, h) in d.profile.enumerated() { path.addLine(to: CGPoint(x: -w + 2 * w * CGFloat(i) / CGFloat(d.profile.count - 1), y: low + tall * CGFloat(h))) }
                path.addLine(to: CGPoint(x: w, y: -1)); path.closeSubpath()
                c.saveGState()
                c.addEllipse(in: CGRect(x: -0.688, y: -0.688, width: 1.376, height: 1.376)); c.clip()
                c.addPath(path); c.setFillColor(gray: 0.42, alpha: 1); c.fillPath()
                c.restoreGState()
            }
            arc(d.why, c, radius: 0.785, size: 0.118, weight: 740, most: 2.75, foot: false)
            arc(d.maker, c, radius: 0.785, size: 0.088, weight: 700, most: 1.4, foot: true)
            line(d.large, c, y: 0.10, size: 0.36, weight: 750, most: 1.16)
            line(d.small, c, y: -0.085, size: 0.104, weight: 700, most: 1.14)
        }
    }

    private static func paint(_ draw: (CGContext) -> Void) -> [UInt8] {
        let n = side
        guard let c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue), let data = c.data else { return [UInt8](repeating: 0, count: n * n) }
        c.setFillColor(gray: 0, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: n, height: n))
        c.translateBy(x: CGFloat(n) / 2, y: CGFloat(n) / 2); c.scaleBy(x: CGFloat(n) / 2, y: CGFloat(n) / 2)
        draw(c)
        // Sides that slope a little, as a struck letter has.
        var from = vImage_Buffer(data: data, height: vImagePixelCount(n), width: vImagePixelCount(n), rowBytes: n)
        var out = [UInt8](repeating: 0, count: n * n)
        out.withUnsafeMutableBytes { b in
            var to = vImage_Buffer(data: b.baseAddress, height: vImagePixelCount(n), width: vImagePixelCount(n), rowBytes: n)
            vImageTentConvolve_Planar8(&from, &to, nil, 0, 0, 9, 9, 0, vImage_Flags(kvImageEdgeExtend))
        }
        return out
    }

    private static func shaped(_ s: String, size: CGFloat, weight: CGFloat) -> CTLine {
        // Set at 1000 points and scaled, so no hinting or optical size changes with the coin.
        let font = CTFontCreateWithFontDescriptor(CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: "Manrope", kCTFontVariationAttribute: [NSNumber(value: 0x77676874): NSNumber(value: Double(weight))]] as CFDictionary), 1000, nil)
        return CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font, NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)]))
    }
    private static func glyphs(_ line: CTLine) -> [(path: CGPath, middle: CGFloat)] {
        (CTLineGetGlyphRuns(line) as! [CTRun]).flatMap { run -> [(CGPath, CGFloat)] in
            let n = CTRunGetGlyphCount(run), all = CFRange(location: 0, length: 0)
            var ids = [CGGlyph](repeating: 0, count: n), at = [CGPoint](repeating: .zero, count: n), wide = [CGSize](repeating: .zero, count: n)
            CTRunGetGlyphs(run, all, &ids); CTRunGetPositions(run, all, &at); CTRunGetAdvances(run, all, &wide)
            let font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName as String] as! CTFont
            return (0..<n).compactMap { i in
                let half = wide[i].width / 2; var back = CGAffineTransform(translationX: -half, y: at[i].y)
                return CTFontCreatePathForGlyph(font, ids[i], &back).map { ($0, at[i].x + half) }
            }
        }
    }
    /// Words on a circle, each letter upright on it. `most`: the angle they may take, in radians; longer ones get smaller.
    private static func arc(_ s: String, _ c: CGContext, radius: CGFloat, size: CGFloat, weight: CGFloat, most: CGFloat, foot: Bool) {
        guard !s.isEmpty else { return }
        let l = shaped(s, size: size, weight: weight), wide = CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil)), space: CGFloat = 1.03
        let k = min(size / 1000, most * radius / (wide * space)), half = 0.36 * k * 1000
        // The middle of the small letters rides on the circle, at the top as at the foot.
        for g in glyphs(l) {
            let angle = (g.middle - wide / 2) * k * space / radius
            c.saveGState()
            c.rotate(by: foot ? angle : -angle)
            c.translateBy(x: 0, y: foot ? -radius - half : radius - half)
            c.scaleBy(x: k, y: k); c.addPath(g.path); c.setFillColor(gray: 1, alpha: 1); c.fillPath()
            c.restoreGState()
        }
    }
    private static func line(_ s: String, _ c: CGContext, y: CGFloat, size: CGFloat, weight: CGFloat, most: CGFloat) {
        guard !s.isEmpty else { return }
        let l = shaped(s, size: size, weight: weight), wide = CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil)), k = min(size / 1000, most / wide)
        for g in glyphs(l) {
            c.saveGState(); c.translateBy(x: (g.middle - wide / 2) * k, y: y); c.scaleBy(x: k, y: k); c.addPath(g.path); c.setFillColor(gray: 1, alpha: 1); c.fillPath(); c.restoreGState()
        }
    }
}
