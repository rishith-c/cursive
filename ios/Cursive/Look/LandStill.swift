import MetalKit
import simd
import SwiftUI

/// A small picture of the land, made once: for a patch, a row of a list, a card shared as an image. `LandView` draws the
/// same land live.
@MainActor enum LandStill {
    private static let kept = NSCache<NSString, UIImage>()

    /// The place in the middle of a square, in its dawn light; with a route, the route across it. Nil where the land is not known.
    static func image(of place: Point, on day: Date, route: [Point] = [], side: CGFloat) async -> UIImage? {
        let key = "\(place) \(day.timeIntervalSince1970) \(route.count) \(side)" as NSString
        if let image = kept.object(forKey: key) { return image }
        guard let land = try? await Land.load(around: place.coordinate, span: Land.span(of: route + [place]), route: route, fine: side > 100), let top = land.point(place) else { return nil }
        let way = route.compactMap(land.point), all = way + [top], from = way.first ?? top
        let far = all.max { simd_distance($0, from) < simd_distance($1, from) } ?? top
        let room: LandCamera.Room = way.count > 1 ? .init(x: 0.14...0.86, y: 0.36...0.76) : .init(x: 0.5...0.5, y: 0.46...0.46)
        let camera = LandCamera.fit(all, yaw: LandCamera.yaw(from: from, to: far), aspect: 1, room: room, nearest: 110)
        let light = LandLight(at: dawn(day, place), lat: place.lat, lon: place.lon)
        guard let ground = await picture(land, camera, light, edge: all.map { simd_dot($0, camera.away) }.max() ?? 0, size: CGSize(width: side, height: side), scale: 3) else { return nil }
        let image = UIGraphicsImageRenderer(size: ground.size, format: ground.imageRendererFormat).image { _ in
            ground.draw(at: .zero)
            guard way.count > 1 else { return }
            let line = UIBezierPath(); line.lineCapStyle = .round; line.lineJoinStyle = .round
            for (i, p) in way.compactMap({ camera.project($0, aspect: 1) }).enumerated() {
                let q = CGPoint(x: CGFloat(p.x) * side, y: CGFloat(p.y) * side)
                if i == 0 { line.move(to: q) } else { line.addLine(to: q) }
            }
            UIColor(Kit.accent).setStroke(); line.lineWidth = side / 14; line.stroke()
            UIColor(LandView.route).setStroke(); line.lineWidth = side / 24; line.stroke()
        }
        kept.setObject(image, forKey: key)
        return image
    }

    /// The land and its sky, without a route.
    static func picture(_ land: Land, _ camera: LandCamera, _ light: LandLight, edge: Float, size: CGSize, scale: CGFloat) async -> UIImage? {
        let scene = LandScene(land, camera, light, aspect: Float(size.width / size.height), edge: edge, quiet: false)
        guard let ground = await LandGPU.shared?.still(land, scene, light, width: Int(size.width * scale), height: Int(size.height * scale)) else { return nil }
        let f = UIGraphicsImageRendererFormat(); f.scale = scale; f.opaque = true
        return UIGraphicsImageRenderer(size: size, format: f).image { r in
            let sky = light.sky, colours = sky.map { UIColor(Color($0.colour)).cgColor } as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colours, locations: sky.map { CGFloat($0.at) }) {
                r.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: size.height), options: .drawsAfterEndLocation)
            }
            UIImage(cgImage: ground).draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// Sunrise on that day, or the hour itself where the sun does not rise.
    private static func dawn(_ day: Date, _ p: Point) -> Date { Sun.rise(on: day, lat: p.lat, lon: p.lon) ?? day }
}

extension LandGPU {
    /// One picture of the land, clear where there is sky.
    func still(_ land: Land, _ scene: LandScene, _ light: LandLight, width: Int, height: Int) async -> CGImage? {
        func texture(_ format: MTLPixelFormat, samples: Int) -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height, mipmapped: false)
            d.usage = .renderTarget; d.sampleCount = samples
            if samples > 1 { d.textureType = .type2DMultisample; d.storageMode = .private } else { d.storageMode = .shared }
            return device.makeTexture(descriptor: d)
        }
        guard let many = texture(.bgra8Unorm, samples: Self.samples), let deep = texture(.depth32Float, samples: Self.samples), let out = texture(.bgra8Unorm, samples: 1), let buffer = queue.makeCommandBuffer() else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = many; pass.colorAttachments[0].resolveTexture = out
        pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.depthAttachment.texture = deep; pass.depthAttachment.loadAction = .clear; pass.depthAttachment.storeAction = .dontCare; pass.depthAttachment.clearDepth = 1
        draw(land, scene, light, into: pass, buffer)
        await withCheckedContinuation { done in buffer.addCompletedHandler { _ in done.resume() }; buffer.commit() }
        guard buffer.status == .completed, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), let bytes = ctx.data else { return nil }
        out.getBytes(bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        return ctx.makeImage()
    }
}

/// The small picture of an outing in a list: a photo the person took on it, if they let Cursive read those, otherwise its
/// route on the land. Nothing where there is neither.
struct OutingPicture: View {
    var outing: Outing, side: CGFloat
    @State private var image: UIImage?
    /// Looked for, and there is none: then it takes no room, with the gap after it.
    @State private var none = false
    var body: some View {
        ZStack {
            if let image { Image(uiImage: image).resizable().scaledToFill().frame(width: side, height: side).clipShape(.rect(cornerRadius: Spacing.x16)) }
        }
        .frame(width: none ? 0 : side, height: none ? 0 : side).padding(.trailing, none ? 0 : Spacing.x12)
        .accessibilityHidden(true)
        .task(id: outing.id) {
            let o = outing, data = o.track?.run
            let run = await Task.detached { data.flatMap { try? Packed.decode(Run.self, from: $0) } }.value
            guard let run else { none = true; return }
            if let mine = await OutingPhotos.first(run) { image = mine; return }
            image = await LandStill.image(of: Point(lat: o.latitude, lon: o.longitude), on: o.start, route: run.way().compactMap { run.samples[$0].point }, side: side)
            none = image == nil
        }
    }
}
