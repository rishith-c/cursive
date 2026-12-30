import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import Vision

/// The four inks. A colour is taken apart by density, as a printer does: black first, then what each ink must hold back,
/// with inks that are not perfect (cyan holds back a little green too), so each plate has a real ink's colour and the
/// four multiplied on white paper are about the photo again.
enum Separation {
    /// What one unit of each ink takes from red, green and blue.
    static let yellow = SIMD3(0.0, 0.06, 1.0), magenta = SIMD3(0.07, 1.0, 0.34), cyan = SIMD3(1.0, 0.2, 0.05)
    /// How much of the grey the black plate carries, from this density on.
    static let black = 0.72, from = 0.12
    private static let inverse = simd_double3x3(yellow, magenta, cyan).inverse

    /// Yellow, magenta, cyan and black, each as its own colour on white.
    static func plates(_ c: SIMD3<Double>) -> [SIMD3<Double>] {
        let d = SIMD3(-log10(max(0.012, c.x)), -log10(max(0.012, c.y)), -log10(max(0.012, c.z)))
        let k = black * max(0, d.min() - from), ink = inverse * (d - SIMD3(repeating: k))
        func on(_ a: SIMD3<Double>, _ v: Double) -> SIMD3<Double> { let v = max(0, v); return SIMD3(pow(10, -a.x * v), pow(10, -a.y * v), pow(10, -a.z * v)) }
        return [on(yellow, ink.x), on(magenta, ink.y), on(cyan, ink.z), SIMD3(repeating: pow(10, -k))]
    }

    /// Each plate as a colour cube for Core Image.
    static let side = 32
    static let cubes: [Data] = {
        var out = [[Float]](repeating: [], count: 4)
        for i in out.indices { out[i].reserveCapacity(side * side * side * 4) }
        let top = Double(side - 1)
        for b in 0..<side { for g in 0..<side { for r in 0..<side {
            for (i, p) in plates(SIMD3(Double(r), Double(g), Double(b)) / top).enumerated() { out[i] += [Float(p.x), Float(p.y), Float(p.z), 1] }
        } } }
        return out.map { v in v.withUnsafeBytes { Data($0) } }
    }()
}

/// A place's photo as it is printed on its stamp: a few tones fewer, rich ink, the plates a hair off each other. Made
/// once off the main thread and kept.
final class StampPrint: Sendable {
    /// The photo or the land it is made from.
    struct Source: Sendable {
        var key: String
        var path: String?
        var land: UIImage?
        @MainActor init?(shot: Shot?, land: UIImage?) {
            let shot = shot.map(Photos.widest)
            if let shot, !shot.waiting, FileManager.default.fileExists(atPath: shot.path) { key = shot.file; path = shot.path }
            // The print holds on to its land, so this name stays its own.
            else if let land { key = "land \(ObjectIdentifier(land).hashValue)"; self.land = land }
            else { return nil }
        }
    }
    let key: String
    let picture: UIImage
    /// Yellow, magenta, cyan, black; only of the large print.
    let plates: [UIImage]
    /// OKLab hue in turns, 0 to 1, and how colourful the picture is.
    let hue: Double, chroma: Double
    /// Its main colour, light enough to be a page's ground.
    let ground: Color
    /// The postmark goes to the lighter upper corner; `dark` when even that is too dark for black ink.
    let left: Bool, dark: Bool
    private let land: UIImage?

    private init(key: String, picture: UIImage, plates: [UIImage], hue: Double, chroma: Double, ground: Color, left: Bool, dark: Bool, land: UIImage?) {
        self.key = key; self.picture = picture; self.plates = plates; self.hue = hue; self.chroma = chroma; self.ground = ground; self.left = left; self.dark = dark; self.land = land
    }

    /// Room round the picture where a plate that is off shows.
    static let bleed: CGFloat = 0.01
    /// Where each plate settles, in picture widths.
    static let settle: [CGPoint] = [CGPoint(x: 0.0009, y: 0.0006), CGPoint(x: -0.0008, y: 0.0004), CGPoint(x: 0.0003, y: -0.0008), .zero]
    /// The side each plate comes from.
    static let sides: [CGPoint] = [CGPoint(x: -1.25, y: 0), CGPoint(x: 1.25, y: 0), CGPoint(x: 0, y: -1.4), CGPoint(x: -1.25, y: 0)]
    /// How far a plate still is, 1 to 0, going a hair past its place; it lies still for the last third.
    static func slide(_ k: Double) -> Double {
        let t = min(1, k / 0.66), s = 0.55, u = t - 1
        return -(u * u * ((s + 1) * u + s))
    }

    nonisolated(unsafe) private static let cache: NSCache<NSString, StampPrint> = { let c = NSCache<NSString, StampPrint>(); c.totalCostLimit = 120 << 20; return c }()
    static func kept(_ s: Source, large: Bool) -> StampPrint? { cache.object(forKey: "\(large) \(s.key)" as NSString) }
    static func make(_ s: Source, large: Bool) async -> StampPrint? {
        if let hit = kept(s, large: large) { return hit }
        return await StampPressRoom.shared.print(s, large: large)
    }
    fileprivate static func press(_ s: Source, large: Bool) -> StampPrint? {
        guard let photo = s.path.flatMap({ image($0, side: large ? 1600 : 600) }) ?? s.land?.cgImage, let made = bake(photo, large: large, key: s.key, land: s.land) else { return nil }
        cache.setObject(made, forKey: "\(large) \(s.key)" as NSString, cost: large ? 24 << 20 : 1 << 19)
        return made
    }
    private static func image(_ path: String, side: Int) -> CGImage? {
        CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil).flatMap {
            CGImageSourceCreateThumbnailAtIndex($0, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: side, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary)
        }
    }

    // MARK: Baking

    private static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    /// No colour management in between: the inks are multiplied as the screen multiplies them.
    nonisolated(unsafe) private static let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])

    /// The part of the photo that goes on the stamp: as much as fits, about where the eye goes.
    static func crop(_ size: CGSize, ratio: CGFloat, eye: CGPoint) -> CGRect {
        let w = min(size.width, size.height * ratio), h = w / ratio
        return CGRect(x: min(size.width - w, max(0, eye.x * size.width - w / 2)), y: min(size.height - h, max(0, eye.y * size.height - h / 2)), width: w, height: h)
    }
    private static func eye(_ cg: CGImage) -> CGPoint {
        let r = VNGenerateAttentionBasedSaliencyImageRequest()
        try? VNImageRequestHandler(cgImage: cg).perform([r])
        guard let box = r.results?.first?.salientObjects?.max(by: { $0.confidence < $1.confidence })?.boundingBox else { return CGPoint(x: 0.5, y: 0.5) }
        return CGPoint(x: box.midX, y: 1 - box.midY)
    }

    /// The photo in a printer's tones, before it is taken apart.
    static func toned(_ photo: CGImage, width: CGFloat, ratio: CGFloat) -> CIImage {
        let part = photo.cropping(to: crop(CGSize(width: photo.width, height: photo.height), ratio: ratio, eye: eye(photo)).integral) ?? photo
        let size = CGSize(width: width, height: (width / ratio).rounded()), frame = CGRect(origin: .zero, size: size)
        var i = CIImage(cgImage: part)
        let l = CIFilter.lanczosScaleTransform(); l.inputImage = i.clampedToExtent(); l.scale = Float(size.height / i.extent.height); l.aspectRatio = Float(size.width / i.extent.width / (size.height / i.extent.height))
        i = (l.outputImage ?? i).cropped(to: frame)
        // Fine noise goes, edges stay.
        for _ in 0..<(width > 600 ? 2 : 1) { let m = CIFilter.median(); m.inputImage = i.clampedToExtent(); i = m.outputImage?.cropped(to: frame) ?? i }
        let s = CIFilter.toneCurve(); s.inputImage = i; s.point0 = CGPoint(x: 0, y: 0.03); s.point1 = CGPoint(x: 0.25, y: 0.235); s.point2 = CGPoint(x: 0.5, y: 0.54); s.point3 = CGPoint(x: 0.75, y: 0.815); s.point4 = CGPoint(x: 1, y: 1)
        i = s.outputImage ?? i
        let v = CIFilter.vibrance(); v.inputImage = i; v.amount = 0.32; i = v.outputImage ?? i
        let c = CIFilter.colorControls(); c.inputImage = i; c.saturation = 1.12; c.contrast = 1.03; i = c.outputImage ?? i
        // Fewer tones, partly mixed in. The noise before the cut breaks a sky into fine stipple, where it would show contours.
        let n = CIFilter.dither(); n.inputImage = i; n.intensity = 0.11
        let p = CIFilter.colorPosterize(); p.inputImage = (n.outputImage ?? i).cropped(to: frame); p.levels = 11
        let d = CIFilter.dissolveTransition(); d.inputImage = i; d.targetImage = p.outputImage; d.time = 0.32; i = d.outputImage ?? i
        let u = CIFilter.unsharpMask(); u.inputImage = i.clampedToExtent(); u.radius = Float(width / 420); u.intensity = 0.6
        return (u.outputImage ?? i).cropped(to: frame)
    }

    /// A tone's four plates, in Core Image.
    static func plates(_ tone: CIImage) -> [CIImage] {
        Separation.cubes.map { cube in
            let f = CIFilter.colorCube(); f.inputImage = tone; f.cubeDimension = Float(Separation.side); f.cubeData = cube
            return (f.outputImage ?? tone).cropped(to: tone.extent)
        }
    }

    static func bake(_ photo: CGImage, large: Bool, key: String, land: UIImage? = nil) -> StampPrint? {
        let width: CGFloat = large ? 960 : 270, tone = toned(photo, width: width, ratio: StampMath.pictureRatio(named: large)), frame = tone.extent
        // Grain in the ink: it did not take everywhere.
        let grain = StampNoise.mottle(large ? 0.16 : 0.05).map { CIImage(cgImage: $0) } ?? CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: 256, height: 256))
        let tile = CIFilter.affineTile(); tile.inputImage = grain; tile.transform = CGAffineTransform(scaleX: 1.5, y: 1.5)
        let plates = plates(tone).enumerated().map { i, plate -> CIImage in
            let s = CIFilter.screenBlendMode(); s.inputImage = tile.outputImage!.transformed(by: CGAffineTransform(translationX: CGFloat(i) * -311, y: CGFloat(i) * -173)); s.backgroundImage = plate
            return (s.outputImage ?? plate).cropped(to: frame)
        }
        // The finished picture is these four where they settle, so nothing jumps when the last one lies still.
        let out = frame.insetBy(dx: -(frame.width * bleed), dy: -(frame.height * bleed)), paper = large ? SIMD3(1.0, 1, 1) : StampPaper.white
        var sheet = CIImage(color: CIColor(red: paper.x, green: paper.y, blue: paper.z)).cropped(to: out)
        for (plate, off) in zip(plates, settle) {
            let m = CIFilter.multiplyBlendMode(); m.inputImage = plate.transformed(by: CGAffineTransform(translationX: off.x * width, y: -off.y * width)); m.backgroundImage = sheet
            sheet = (m.outputImage ?? sheet).cropped(to: out)
        }
        func made(_ i: CIImage, _ r: CGRect) -> CGImage? { context.createCGImage(i, from: r, format: .RGBA8, colorSpace: sRGB) }
        guard let picture = made(sheet, out) else { return nil }
        let look = Photos.pixels(picture, side: 48), c = colour(look.rgb)
        func light(_ x: Range<Double>) -> Double {
            var sum = 0.0, n = 0.0
            for y in 0..<(look.height / 2) { for i in Int(x.lowerBound * Double(look.width))..<Int(x.upperBound * Double(look.width)) { sum += look.grey[y * look.width + i]; n += 1 } }
            return n > 0 ? sum / n : 1
        }
        let l = light(0.02..<0.5), r = light(0.5..<0.98)
        return StampPrint(key: key, picture: UIImage(cgImage: picture), plates: large ? plates.compactMap { made($0, frame).map { UIImage(cgImage: $0) } } : [],
                          hue: c.hue, chroma: c.chroma, ground: Color(red: c.ground.x, green: c.ground.y, blue: c.ground.z), left: l > r + 0.12, dark: max(l, r) < 0.4, land: land)
    }

    /// A picture's hue, as the eye names it: the strongest group of colourful pixels, not the average of all of them.
    static func colour(_ rgb: [SIMD3<Double>]) -> (hue: Double, chroma: Double, ground: SIMD3<Double>) {
        var bins = [Double](repeating: 0, count: 24), all = 0.0
        let labs = rgb.map(OKLab.from)
        func turn(_ c: SIMD3<Double>) -> Double { let t = atan2(c.z, c.y) / (2 * .pi); return t < 0 ? t + 1 : t }
        for c in labs { let chroma = (c.y * c.y + c.z * c.z).squareRoot(); all += chroma; bins[min(23, Int(turn(c) * 24))] += chroma * chroma }
        let soft = bins.indices.map { bins[$0] + 0.6 * (bins[($0 + 1) % 24] + bins[($0 + 23) % 24]) }, best = soft.indices.max { soft[$0] < soft[$1] } ?? 0
        var a = 0.0, b = 0.0
        for c in labs where { let g = abs($0 - best); return min(g, 24 - g) <= 1 }(min(23, Int(turn(c) * 24))) { let w = (c.y * c.y + c.z * c.z).squareRoot(); a += c.y * w; b += c.z * w }
        let hue = turn([0, a, b]), chroma = all / Double(max(1, rgb.count)), strength = min(0.055, chroma * 0.8)
        return (hue, chroma, OKLab.to([0.885, strength * cos(hue * 2 * .pi), strength * sin(hue * 2 * .pi)]))
    }
}

/// One picture is made once however many stamps ask for it, a few at a time, the one asked for last first: SwiftUI asks
/// for a page from its end, and what was just scrolled to matters most.
private actor StampPressRoom {
    static let shared = StampPressRoom()
    private var running: [String: Task<StampPrint?, Never>] = [:]
    private var free = 3
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func print(_ s: StampPrint.Source, large: Bool) async -> StampPrint? {
        if let hit = StampPrint.kept(s, large: large) { return hit }
        let key = "\(large) \(s.key)"
        if let job = running[key] { return await job.value }
        let job = Task { () -> StampPrint? in
            if free > 0 { free -= 1 } else { await withCheckedContinuation { waiting.append($0) } }
            let made = await Task.detached(priority: .userInitiated) { StampPrint.press(s, large: large) }.value
            if waiting.isEmpty { free += 1 } else { waiting.removeLast().resume() }
            running[key] = nil
            return made
        }
        running[key] = job
        return await job.value
    }
}
