import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

/// The photo-to-page hand-over (docs/gems.md "Fade" and "White paper base", phone 3 of docs/frost-directions.png).
/// The photo is sharp down to `sharp` (the caption's baseline); below that the same photo, progressively blurred, takes
/// over by cross-dissolving aligned copies of one image, while warm paper rises over it, so by about the middle of the
/// screen the page is paper with at most a trace of the photo. No line, band or second surface anywhere.
/// The blurred copies are made once per photo and cached; scrolling only moves the masks.
struct PhotoFrostFade: View {
    var shot: Shot?
    /// Where the photo stops being sharp, in this view's frame (moves with the caption as the page scrolls).
    var sharp: CGFloat
    /// How long the sharp photo takes to dissolve, and the tint to rise.
    var fade: CGFloat = 220
    var ramp: CGFloat = 180
    /// The hour's grade (Sky screen): colour and dimming over the photo, kept off the glass behind the text.
    var tone: GlassLayers.Tone?
    /// The Sky screen: the photo's top edge at the frame's top (its sky behind the status bar), not centred.
    var anchorTop = false
    /// What shows until the photo is in: paper unless given (a top is a photo or paper, never a colour on its own).
    var fallback: [Color]?
    /// A short top: the photo fills only this much of the frame from the top, so its subject sits behind the title
    /// instead of only its sky; paper below.
    var photoHeight: CGFloat?
    @State private var loaded: Frost.Loaded?

    init(shot: Shot?, sharp: CGFloat, fade: CGFloat = 220, ramp: CGFloat = 180, tone: GlassLayers.Tone? = nil, anchorTop: Bool = false, fallback: [Color]? = nil, photoHeight: CGFloat? = nil) {
        self.shot = shot; self.sharp = sharp; self.fade = fade; self.ramp = ramp; self.tone = tone; self.anchorTop = anchorTop
        self.fallback = fallback; self.photoHeight = photoHeight
        _loaded = State(initialValue: Frost.cached(shot))
    }

    var body: some View {
        GlassLayers(photo: loaded?.photo, glass: loaded?.glass, fallback: fallback ?? [], sharp: sharp, fade: fade, ramp: ramp, tone: tone, anchorTop: anchorTop, photoHeight: photoHeight)
            .task(id: shot?.file) { if loaded == nil || loaded?.file != shot?.file { loaded = await Frost.load(shot) } }
            .accessibilityHidden(true)
    }
}

/// The layers, given the images: the frosted copy, the softly blurred copy dissolving into it, the sharp photo
/// dissolving into both, and the warm-white tint rising. All four fill the same frame the same way, so they line up.
struct GlassLayers: View {
    var photo: UIImage?
    var glass: Frost?
    var fallback: [Color] = []
    var sharp: CGFloat
    var fade: CGFloat = 220
    var ramp: CGFloat = 180
    var tone: Tone?
    var anchorTop = false
    var photoHeight: CGFloat?
    @Environment(\.accessibilityReduceTransparency) private var reduce

    struct Tone: Equatable { var colour: Color; var strength: Double; var dim: Double }

    var body: some View {
        GeometryReader { g in
            let h = max(1, g.size.height)
            // A short top: the frost and the paper over it end by the photo's own end, the paper whole there, so the
            // cut-off photo never shows as a line across the page.
            let ramp = photoHeight.map { max(1, min(ramp, $0 - sharp)) } ?? ramp
            let paperTop = photoHeight == nil ? Frost.paperTop : 1
            ZStack {
                if let glass, !reduce {
                    if photoHeight != nil { Kit.paper }
                    fill(glass.frosted, g.size)
                    fill(glass.soft, g.size).mask(Self.ease(from: sharp, length: ramp, h, rising: false))
                    if let photo { fill(photo, g.size).mask(Self.ease(from: sharp, length: fade, h, rising: false)) }
                    if let tone {
                        // Full grade over the sharp photo; a faint hint of its colour carries into the glass.
                        ZStack { tone.colour.opacity(tone.strength).blendMode(.softLight); Color.black.opacity(tone.dim) }
                            .mask(Self.ease(from: sharp, length: fade, h, rising: false))
                        tone.colour.opacity(tone.strength * 0.3).blendMode(.softLight)
                    }
                    // Paper rising to all but a trace of the photo, eased at both ends so it has no start line.
                    Kit.paper.mask(Self.ease(from: sharp, length: ramp, h, rising: true, top: paperTop))
                } else {
                    // Reduce Transparency, or before the glass is made: a flat warm-white page, the photo fading into it.
                    Kit.paper
                    if let photo { fill(photo, g.size).mask(Self.ease(from: sharp, length: fade, h, rising: false)) }
                    else if !fallback.isEmpty { LinearGradient(colors: fallback, startPoint: .top, endPoint: .bottom).mask(Self.ease(from: sharp, length: fade, h, rising: false)) }
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
    }

    private func fill(_ image: UIImage, _ size: CGSize) -> some View {
        Image(uiImage: image).resizable().scaledToFill().frame(width: size.width, height: min(size.height, photoHeight ?? size.height), alignment: anchorTop ? .top : .center).clipped()
            .frame(width: size.width, height: size.height, alignment: .top)
    }

    nonisolated static func smooth(_ t: Double) -> Double { let t = min(1, max(0, t)); return t * t * (3 - 2 * t) }

    /// An eased opacity ramp between `from` and `from + length` (points in a frame `height` tall), as a gradient of many
    /// stops so the curve has no knee. Rising goes 0 → `top`; falling goes 1 → 0.
    static func ease(from: CGFloat, length: CGFloat, _ height: CGFloat, rising: Bool, top: Double = 1) -> LinearGradient {
        let n = 24
        let stops = (0...n).map { i -> Gradient.Stop in
            let t = Double(i) / Double(n), v = smooth(t)
            return .init(color: .black.opacity(rising ? v * top : 1 - v), location: t)
        }
        return LinearGradient(stops: stops, startPoint: UnitPoint(x: 0.5, y: from / height), endPoint: UnitPoint(x: 0.5, y: (from + max(1, length)) / height))
    }
}

/// The two blurred copies of one photo, and what is measured from it.
struct Frost: @unchecked Sendable {
    /// The whole photo at its own aspect, downsampled to `width` pixels: a light blur, and the heavy frost
    /// (about 40 pt where the photo fills a phone screen). Colour as it is: no page may end in a colour.
    let soft: UIImage
    let frosted: UIImage
    /// The soft copy's mean luminance, row by row from the top.
    let rows: [Double]
    /// How busy each row of the soft copy is: the mean luminance step between neighbouring pixels (sky is near 0).
    var detail: [Double] = []
    /// Every pixel's luminance of the downsampled photo before any blur, row by row (`soft`'s size), so land under
    /// a line of type is not averaged away.
    var lum: [Double] = []

    static let width: CGFloat = 160
    static let frostSigma: Double = 9, softSigma: Double = 2.5
    /// How much paper covers the photo at the end of the hand-over on a page.
    static let paperTop = 0.985
    static let paper = SIMD3<Double>(1, 254.0 / 255, 250.0 / 255)

    /// WCAG relative luminance of an sRGB colour.
    /// The darkest and the lightest of the photo behind a rectangle of the screen (5th and 95th percentile of its
    /// unblurred pixels), where the photo fills `size` (centred across, its top edge at the top with `anchorTop`): the grounds a
    /// line of type there must read against, every wrapped line and any land under it included.
    func extremes(_ rect: CGRect, in size: CGSize, anchorTop: Bool = false) -> [Double] {
        guard let cg = soft.cgImage, lum.count == cg.width * cg.height, size.width > 0, size.height > 0, !rect.isEmpty else { return [] }
        let k = max(size.width / CGFloat(cg.width), size.height / CGFloat(cg.height))
        let top = anchorTop ? 0 : (CGFloat(cg.height) * k - size.height) / 2, left = (CGFloat(cg.width) * k - size.width) / 2
        func clamp(_ v: CGFloat, _ n: Int) -> Int { max(0, min(n - 1, Int(v))) }
        let x0 = clamp((rect.minX + left) / k, cg.width), x1 = clamp((rect.maxX + left) / k, cg.width)
        let y0 = clamp((rect.minY + top) / k, cg.height), y1 = clamp((rect.maxY + top) / k, cg.height)
        let l = (y0...y1).flatMap { y in (x0...x1).map { lum[y * cg.width + $0] } }.sorted()
        return [l[l.count / 20], l[l.count * 19 / 20]]
    }

    /// The mean detail of the rows behind a band (see `detail`).
    func busy(_ band: ClosedRange<CGFloat>, in size: CGSize, anchorTop: Bool = false) -> Double {
        let d = slice(detail, band, size, anchorTop); return d.isEmpty ? 0 : d.reduce(0, +) / Double(d.count)
    }
    private func slice(_ values: [Double], _ band: ClosedRange<CGFloat>, _ size: CGSize, _ anchorTop: Bool) -> [Double] {
        guard let cg = soft.cgImage, !values.isEmpty, size.width > 0, size.height > 0 else { return [] }
        let k = max(size.width / CGFloat(cg.width), size.height / CGFloat(cg.height))
        let top = anchorTop ? 0 : (CGFloat(cg.height) * k - size.height) / 2
        let a = Int((band.lowerBound + top) / k), b = Int((band.upperBound + top) / k)
        return Array(values[max(0, min(values.count - 1, a))...max(0, min(values.count - 1, b))])
    }

    static func luminance(_ c: SIMD3<Double>) -> Double {
        func lin(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(c.x) + 0.7152 * lin(c.y) + 0.0722 * lin(c.z)
    }

    struct Loaded { var file: String; var photo: UIImage; var glass: Frost? }
    private final class Box { let value: Loaded; init(_ v: Loaded) { value = v } }
    nonisolated(unsafe) private static let cache: NSCache<NSString, Box> = { let c = NSCache<NSString, Box>(); c.countLimit = 24; return c }()
    nonisolated(unsafe) private static let context = CIContext(options: [.useSoftwareRenderer: false])

    static func cached(_ shot: Shot?) -> Loaded? { shot.flatMap { cache.object(forKey: $0.file as NSString)?.value } }

    /// The photo and its glass, made once per file off the main thread.
    static func load(_ shot: Shot?) async -> Loaded? {
        guard let shot else { return nil }
        if let hit = cached(shot) { return hit }
        // The Sky screen's own sky photos are in the app; every other photo is in the photo cache.
        let path = shot.source == .bundled ? Bundle.main.path(forResource: shot.file, ofType: nil) ?? "" : Photos.folder.appending(path: shot.file).path
        let made: Loaded? = await Task.detached(priority: .userInitiated) {
            // Decoded once here, so scrolling never decodes the JPEG again.
            guard let ui = UIImage(contentsOfFile: path), let photo = ui.preparingForDisplay() ?? Optional(ui), let cg = photo.cgImage else { return nil }
            return Loaded(file: shot.file, photo: photo, glass: make(cg))
        }.value
        if let made { cache.setObject(Box(made), forKey: shot.file as NSString) }
        return made
    }

    /// Downsample, clamp the edges, blur, crop back to the photo.
    static func make(_ cg: CGImage) -> Frost? {
        let source = CIImage(cgImage: cg)
        let k = width / source.extent.width
        let small = source.transformed(by: CGAffineTransform(scaleX: k, y: k))
        let extent = small.extent.integral
        func copy(_ sigma: Double) -> CGImage? {
            let blur = CIFilter.gaussianBlur(); blur.inputImage = small.clampedToExtent(); blur.radius = Float(sigma)
            guard let out = blur.outputImage?.cropped(to: extent) else { return nil }
            return context.createCGImage(out, from: extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        }
        guard let soft = copy(softSigma), let frosted = copy(frostSigma) else { return nil }
        let px = pixels(soft), w = soft.width
        let rows = stride(from: 0, to: px.count, by: w).map { i in px[i..<min(px.count, i + w)].map(luminance).reduce(0, +) / Double(w) }
        let detail = stride(from: 0, to: px.count, by: w).map { i -> Double in
            let l = px[i..<min(px.count, i + w)].map(luminance)
            return zip(l.dropFirst(), l).map { abs($0 - $1) }.reduce(0, +) / Double(max(1, l.count - 1))
        }
        let sharp = context.createCGImage(small.cropped(to: extent), from: extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        let lum = sharp.map { pixels($0).map(luminance) } ?? []
        return Frost(soft: UIImage(cgImage: soft), frosted: UIImage(cgImage: frosted), rows: rows, detail: detail,
                     lum: lum.count == px.count ? lum : px.map(luminance))
    }

    /// Every pixel of an image as sRGB 0…1.
    static func pixels(_ cg: CGImage) -> [SIMD3<Double>] {
        let w = cg.width, h = cg.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return [] }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return stride(from: 0, to: bytes.count, by: 4).map { SIMD3(Double(bytes[$0]), Double(bytes[$0 + 1]), Double(bytes[$0 + 2])) / 255 }
    }
}
