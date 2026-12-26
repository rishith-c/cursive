import SwiftUI

/// What is measured from a photo: how light it is behind a line of type.
struct Frost: Sendable {
    /// The luminance of every pixel of the photo at `width` pixels across, row by row.
    let lum: [Double], w: Int, h: Int

    static let width: CGFloat = 160
    static let paper = SIMD3<Double>(1, 254.0 / 255, 250.0 / 255)

    /// The darkest and the lightest of the photo behind a rectangle of the header (5th and 95th percentile), where the
    /// photo fills `size` (down to the words), centred as `CardFrost` crops it: every wrapped line and any land under it included.
    func extremes(_ rect: CGRect, in size: CGSize) -> [Double] {
        guard size.width > 0, size.height > 0, !rect.isEmpty, w > 0, h > 0 else { return [] }
        let k = max(size.width / CGFloat(w), size.height / CGFloat(h))
        let top = (CGFloat(h) * k - size.height) / 2, left = (CGFloat(w) * k - size.width) / 2
        func clamp(_ v: CGFloat, _ n: Int) -> Int { max(0, min(n - 1, Int(v))) }
        let x0 = clamp((rect.minX + left) / k, w), x1 = clamp((rect.maxX + left) / k, w)
        let y0 = clamp((rect.minY + top) / k, h), y1 = clamp((rect.maxY + top) / k, h)
        let l = (y0...y1).flatMap { y in (x0...x1).map { lum[y * w + $0] } }.sorted()
        return [l[l.count / 20], l[l.count * 19 / 20]]
    }

    /// WCAG relative luminance of an sRGB colour.
    static func luminance(_ c: SIMD3<Double>) -> Double {
        func lin(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(c.x) + 0.7152 * lin(c.y) + 0.0722 * lin(c.z)
    }

    struct Loaded { var file: String; var photo: UIImage; var glass: Frost? }
    private final class Box { let value: Loaded; init(_ v: Loaded) { value = v } }
    nonisolated(unsafe) private static let cache: NSCache<NSString, Box> = { let c = NSCache<NSString, Box>(); c.countLimit = 24; return c }()

    static func cached(_ shot: Shot?) -> Loaded? { shot.flatMap { cache.object(forKey: $0.file as NSString)?.value } }

    /// The photo and its measure, made once per file off the main thread.
    static func load(_ shot: Shot?) async -> Loaded? {
        guard let shot else { return nil }
        if let hit = cached(shot) { return hit }
        let path = shot.path
        let made: Loaded? = await Task.detached(priority: .userInitiated) {
            // Decoded once here, so scrolling never decodes the JPEG again.
            guard let ui = UIImage(contentsOfFile: path), let photo = ui.preparingForDisplay() ?? Optional(ui), let cg = photo.cgImage else { return nil }
            return Loaded(file: shot.file, photo: photo, glass: make(cg))
        }.value
        if let made { cache.setObject(Box(made), forKey: shot.file as NSString) }
        return made
    }

    static func make(_ cg: CGImage) -> Frost? {
        let w = Int(width), h = max(1, Int((width * CGFloat(cg.height) / CGFloat(cg.width)).rounded())), px = pixels(cg, w, h)
        return px.isEmpty ? nil : Frost(lum: px.map(luminance), w: w, h: h)
    }

    /// Every pixel of an image as sRGB 0…1, drawn at its own size or another.
    static func pixels(_ cg: CGImage, _ width: Int? = nil, _ height: Int? = nil) -> [SIMD3<Double>] {
        let w = width ?? cg.width, h = height ?? cg.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return [] }
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return stride(from: 0, to: bytes.count, by: 4).map { SIMD3(Double(bytes[$0]), Double(bytes[$0 + 1]), Double(bytes[$0 + 2])) / 255 }
    }
}
