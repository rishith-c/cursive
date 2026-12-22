import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

/// A photo card's ground (Rishith's pick, A16 option 1; recipe in prototypes/gems/TOKENS.md "Card frost"): the photo is
/// sharp at the top, blurs down to the first line of text, and under the text stays the same photo, strongly blurred and
/// lifted so ink reads on it. Never one flat colour. One opaque picture per crop, made once off the main thread.
struct CardPhoto: View {
    /// The sharpest copy of the photo on this phone, whichever screen asked for it.
    private var shot: Shot?
    /// The top of the first line of text, from the card's top; nil until it is measured.
    private var textTop: CGFloat?
    init(shot: Shot?, textTop: CGFloat?) { self.shot = shot.map(Photos.widest); self.textTop = textTop }
    @State private var made: UIImage?
    /// The sharp photo without its frost, shown for the moment the frost takes to make.
    @State private var plain: (file: String, photo: UIImage)?
    @Environment(\.displayScale) private var scale
    @Environment(\.accessibilityReduceTransparency) private var reduce
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        GeometryReader { g in
            let key = shot.flatMap { s in s.waiting ? nil : textTop.map { CardFrost.Key(file: s.file, size: g.size, textTop: $0.rounded(.down), scale: scale) } }
            // The crop already made shows at once; while a new text size is made, the last one stays.
            // The large card's crop made at the last start is read from the phone at once, so a saved feed opens sharp.
            let image = key.flatMap(CardFrost.cached) ?? made ?? (g.size.height > 300 ? key.flatMap(CardFrost.kept) : nil)
            ZStack {
                Kit.paper
                // Until the sharp photo is made: its own small copy, softened just enough to hide its pixels (A25), paling to paper under the words.
                let sharp = shot.flatMap { s in s.waiting ? nil : Frost.cached(s)?.photo ?? (plain?.file == s.file ? plain?.photo : nil) }
                if let shot, image == nil || shot.waiting, let tiny = sharp ?? Photos.tinyImage(shot) {
                    // Placed as the sharp one will be, so nothing jumps when it comes.
                    let words = min(g.size.height, max(1, textTop ?? g.size.height * 0.7)), ramp = min(words, CardFrost.style(g.size).ramp)
                    Image(uiImage: tiny).resizable().scaledToFill().frame(width: g.size.width, height: g.size.height)
                        .overlay(alignment: .top) {
                            Image(uiImage: tiny).resizable().scaledToFill().frame(width: g.size.width, height: words).clipped()
                                .mask(LinearGradient(stops: [.init(color: .black, location: 1 - ramp / words), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                        }
                        .blur(radius: sharp == nil ? 3 : 0).scaleEffect(sharp == nil ? 1.05 : 1).clipped()
                        .overlay {
                            // Light enough under the words for ink, whatever the photo.
                            let h = max(1, g.size.height)
                            LinearGradient(stops: [.init(color: Kit.paper.opacity(0), location: max(0, words - ramp) / h), .init(color: Kit.paper.opacity(0.74), location: words / h),
                                                   .init(color: Kit.paper.opacity(0.8), location: 1)], startPoint: .top, endPoint: .bottom)
                        }
                }
                if let image, !reduce, !(shot?.waiting ?? false) { Image(uiImage: image).resizable().transition(.opacity) }
                else if reduce, let photo = Frost.cached(shot)?.photo ?? made, let textTop {
                    // Reduce Transparency: the photo fades out above the text, which sits on plain paper.
                    Color.clear.frame(height: max(1, textTop - Spacing.x12)).overlay { Image(uiImage: photo).resizable().scaledToFill() }.clipped()
                        .mask(LinearGradient(stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                        .frame(maxHeight: .infinity, alignment: .top)
                }
            }
            .animation(still ? nil : .easeOut(duration: 0.3), value: image != nil)
            .task(id: key) {
                guard let key, let shot else { return }
                if CardFrost.cached(key) == nil, let photo = await Frost.load(shot)?.photo { plain = (shot.file, photo) }
                if let image = await CardFrost.load(shot, key), !Task.isCancelled { made = image }
            }
        }
        .accessibilityHidden(true)
    }
}

enum CardFrost {
    struct Key: Hashable, Sendable { var file: String; var size: CGSize; var textTop: CGFloat; var scale: CGFloat }

    /// The ramp's length and the final blur, by the crop's size (points): a tile, a low row, the large card. Half of what
    /// was first drawn: the frost took half the photo (Rishith, 2026-12-21: "make sure each image is not over blurred").
    static func style(_ size: CGSize) -> (ramp: CGFloat, sigma: Double) { size.width < 240 ? (40, 10) : size.height < 200 ? (36, 12) : (large, 15) }
    static let large: CGFloat = 56
    static let softSigma = 3.0
    static func smooth(_ t: Double) -> Double { let t = min(1, max(0, t)); return t * t * (3 - 2 * t) }

    private static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    /// Blurs and mixes in display sRGB, as the recipe does.
    nonisolated(unsafe) private static let context = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])
    nonisolated(unsafe) private static let cache: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.totalCostLimit = 160 << 20; return c }()

    private static func name(_ k: Key) -> NSString { "3|\(k.file)|\(k.size.width)x\(k.size.height)|\(k.textTop)|\(k.scale)" as NSString }
    static func cached(_ key: Key) -> UIImage? { cache.object(forKey: name(key)) }

    /// Crops already made, kept on the phone between starts (one JPEG each, made again if the Caches folder is cleared).
    private static let folder: URL = {
        let f = URL.cachesDirectory.appending(path: "cards", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        return f
    }()
    private static func file(_ k: Key) -> URL {
        // FNV-1a: the same name gives the same file at every start (Swift's own hash changes per start).
        var h: UInt64 = 0xcbf29ce484222325
        for b in (name(k) as String).utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return folder.appending(path: String(h, radix: 16) + ".jpg")
    }
    /// The crop made at an earlier start, decoded now and kept in memory.
    static func kept(_ key: Key) -> UIImage? {
        guard let data = try? Data(contentsOf: file(key)), let cg = UIImage(data: data)?.cgImage else { return nil }
        let image = UIImage(cgImage: cg, scale: key.scale, orientation: .up).preparingForDisplay() ?? UIImage(cgImage: cg, scale: key.scale, orientation: .up)
        cache.setObject(image, forKey: name(key), cost: cg.bytesPerRow * cg.height)
        return image
    }

    static func load(_ shot: Shot, _ key: Key) async -> UIImage? {
        if let hit = cached(key) { return hit }
        if let hit = await Task.detached(priority: .userInitiated, operation: { kept(key) }).value { return hit }
        guard key.size.width >= 1, key.size.height >= 1, let photo = await Frost.load(shot)?.photo.cgImage else { return nil }
        let made = await Task.detached(priority: .userInitiated) { bake(photo, key.size, textTop: key.textTop, scale: key.scale, focus: shot.focus).map { UIImage(cgImage: $0, scale: key.scale, orientation: .up) } }.value
        if let made {
            cache.setObject(made, forKey: name(key), cost: made.cgImage.map { $0.bytesPerRow * $0.height } ?? 0)
            let to = file(key)
            Task.detached(priority: .utility) { try? made.jpegData(compressionQuality: 0.85)?.write(to: to, options: .atomic) }
        }
        return made
    }

    /// The photo fills the card down to the words, not down to its foot: filled to the foot, half of a small card's photo
    /// lay under the frost and only its sky was seen (Rishith, 2026-12-21). Under the words the photo goes on where it is
    /// taller, and is mirrored below its own foot, so the frost keeps its colours.
    /// `focus`: the subject's top and foot, 0 to 1 from the photo's top. Centred, unless that puts the foot into the
    /// frost: then the crop moves up as far as the photo allows, keeping the subject's top.
    static func bake(_ photo: CGImage, _ size: CGSize, textTop: CGFloat, scale: CGFloat, focus: [Double]? = nil) -> CGImage? {
        let w = Int((size.width * scale).rounded()), h = Int((size.height * scale).rounded()), (ramp, sigma) = style(size)
        let seen = min(CGFloat(h), max(1, textTop * scale))
        let zoom = max(CGFloat(w) / CGFloat(photo.width), seen / CGFloat(photo.height))
        let dw = CGFloat(photo.width) * zoom, dh = CGFloat(photo.height) * zoom
        var top = (seen - dh) / 2
        if let f = focus, f.count == 2 {
            let line = (textTop - ramp * 0.5) * scale
            if top + CGFloat(f[1]) * dh > line { top = max(line - CGFloat(f[1]) * dh, -CGFloat(f[0]) * dh) }
            top = min(0, max(seen - dh, top))
        }
        guard var sharp = Pixels(w, h, { c in
            var y = CGFloat(h) - top - dh, turned = false
            while true {
                let r = CGRect(x: (CGFloat(w) - dw) / 2, y: y, width: dw, height: dh)
                c.saveGState()
                if turned { c.translateBy(x: 0, y: 2 * r.midY); c.scaleBy(x: 1, y: -1) }
                c.draw(photo, in: r)
                c.restoreGState()
                if y <= 0 { break }
                y -= dh; turned.toggle()
            }
        }),
              let crop = sharp.image else { return nil }
        let full = CGRect(x: 0, y: 0, width: w, height: h)
        // The crop's own edges carry on outwards, so nothing dark bleeds in along the card's sides.
        func blurred(_ sigma: Double) -> CIImage { let f = CIFilter.gaussianBlur(); f.inputImage = CIImage(cgImage: crop).clampedToExtent(); f.radius = Float(sigma * scale); return f.outputImage! }
        func pixels(_ image: CIImage, _ r: CGRect) -> Pixels? {
            context.createCGImage(image, from: r, format: .RGBA8, colorSpace: sRGB).flatMap { cg in Pixels(Int(r.width), Int(r.height)) { $0.draw(cg, in: CGRect(origin: .zero, size: r.size)) } }
        }
        // The final blur holds no detail finer than a point, so its colours are lifted at a pixel a point.
        let small = CGRect(x: 0, y: 0, width: (CGFloat(w) / scale).rounded(), height: (CGFloat(h) / scale).rounded())
        guard let soft = pixels(blurred(softSigma), full),
              var light = pixels(blurred(sigma).transformed(by: .init(scaleX: small.width / full.width, y: small.height / full.height)), small) else { return nil }
        for i in stride(from: 0, to: light.bytes.count, by: 4) {
            let c = lifted([Double(light.bytes[i]), Double(light.bytes[i + 1]), Double(light.bytes[i + 2])] / 255)
            for j in 0..<3 { light.bytes[i + j] = UInt8((c[j] * 255).rounded()) }
        }
        guard let lightImage = light.image,
              let frost = pixels(CIImage(cgImage: lightImage).clampedToExtent().transformed(by: .init(scaleX: full.width / small.width, y: full.height / small.height)), full) else { return nil }
        let start = textTop - ramp
        for y in min(h, max(0, Int(start * scale)))..<h {
            let t = Double(((CGFloat(y) + 0.5) / scale - start) / ramp)
            let a = Float(smooth(t / 0.65)), b = Float(smooth((t - 0.16) / 0.84))
            for i in stride(from: y * w * 4, to: (y + 1) * w * 4, by: 1) where i & 3 != 3 {
                let mixed = Float(sharp.bytes[i]) * (1 - a) + Float(soft.bytes[i]) * a
                sharp.bytes[i] = UInt8(mixed * (1 - b) + Float(frost.bytes[i]) * b + 0.5)
            }
        }
        return sharp.image
    }

    /// Lifts a colour until ink reads on it, in OKLab: the hue stays, strong colour rolls off gently and none is added.
    static func lifted(_ c: SIMD3<Double>) -> SIMD3<Double> {
        let lab = OKLab.from(c), chroma = (lab.y * lab.y + lab.z * lab.z).squareRoot()
        let l = max(lab.x, 0.75 + 0.245 * pow(max(0, lab.x), 1.4))
        guard chroma > 1e-6 else { return OKLab.to([l, 0, 0]) }
        let target = chroma <= 0.05 ? chroma : 0.05 + 0.045 * (1 - exp(-(chroma - 0.05) / 0.045))
        func at(_ k: Double) -> SIMD3<Double> { [l, lab.y * k, lab.z * k] }
        var k = target / chroma
        if OKLab.fits(at(k)) { return OKLab.to(at(k)) }
        var lo = 0.0, hi = k
        for _ in 0..<10 { k = (lo + hi) / 2; if OKLab.fits(at(k)) { lo = k } else { hi = k } }
        return OKLab.to(at(lo))
    }

    /// An opaque sRGB picture's bytes, RGBA, top row first.
    private struct Pixels {
        var bytes: [UInt8]
        let w: Int, h: Int
        init?(_ w: Int, _ h: Int, _ draw: (CGContext) -> Void) {
            self.w = w; self.h = h; bytes = .init(repeating: 255, count: w * h * 4)
            let ok = bytes.withUnsafeMutableBytes { b -> Bool in
                guard let c = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CardFrost.sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
                c.interpolationQuality = .high; draw(c); return true
            }
            if !ok { return nil }
        }
        var image: CGImage? {
            CGDataProvider(data: Data(bytes) as CFData).flatMap {
                CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CardFrost.sRGB, bitmapInfo: .init(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                        provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
            }
        }
    }
}
