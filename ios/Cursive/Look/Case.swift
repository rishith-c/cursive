import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

/// A place as a thing to pick up: a moulded, softly translucent case in its photo's own colour, with a card and a disc in
/// it. In the middle of the row the lid is clear and the photo sharp through it; beside it the lid is lightly frosted.
/// The two lids are pictures made once off the main thread (`CaseArt`); a swipe only mixes and turns them.
struct PlaceCase<Card: View, Disc: View>: View, Animatable {
    private var shot: Shot?
    /// The place's own land, where there is no photo of it.
    var land: UIImage?
    var place: String
    /// What stands at the lid's top.
    var name: String
    /// What stands at the lid's foot.
    var line: String
    /// 1 in the middle, 0 beside it.
    var focus: Double
    /// 0 shut, 1 with the lid swung open.
    var open: Double
    private var card: Card
    private var disc: Disc
    @State private var made: CaseArt?
    @Environment(\.displayScale) private var scale
    @Environment(\.accessibilityReduceMotion) private var still

    init(shot: Shot?, land: UIImage? = nil, of place: String, name: String, line: String, focus: Double, open: Double, @ViewBuilder card: () -> Card, @ViewBuilder disc: () -> Disc) {
        self.shot = shot.map(Photos.widest); self.land = land; self.place = place; self.name = name; self.line = line; self.focus = focus; self.open = open
        self.card = card(); self.disc = disc()
    }

    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { .init(focus, open) }
        set { focus = newValue.first; open = newValue.second }
    }

    var body: some View {
        GeometryReader { g in
            let key = CaseArt.Key(file: shot?.file ?? (land == nil ? "" : "land \(place)"), size: g.size, lettered: !(name + line).isEmpty, scale: scale)
            let art = CaseArt.cached(key) ?? made
            ZStack {
                // Reduce Motion: nothing swings, the shut case gives way to the open one.
                if still { whole(g.size, 0, art).opacity(1 - open); if open > 0 { whole(g.size, 1, art).opacity(open) } }
                else { whole(g.size, open, art) }
            }
            .task(id: key) { if let art = await CaseArt.load(shot, land, key), !Task.isCancelled { withAnimation(.easeOut(duration: 0.25)) { made = art } } }
        }
        .aspectRatio(1 / CaseMath.tall, contentMode: .fit)
    }

    private func whole(_ size: CGSize, _ o: Double, _ art: CaseArt?) -> some View {
        let w = size.width, h = size.height, u = w / CaseMath.drawn, tone = CaseArt.tone(shot)
        let round = w * CaseMath.disc
        return ZStack {
            CaseShadow(size: size, colour: tone.shade, strength: 0.42).offset(y: 13 * u)
            CaseTray(tone: tone, u: u).offset(x: 1.5 * u, y: 3 * u)
            disc.frame(width: round, height: round)
                .background { CaseShadow(size: CGSize(width: round, height: round), round: true, colour: tone.shade, strength: 0.4).offset(y: 4 * u) }
                .rotationEffect(.degrees(50 * o))
                .offset(x: w / 2 + w * (0.06 + 0.33 * o) - round / 2)
            if o > 0 {
                let cw = w * 0.93, ch = cw / StampMath.ratio
                card.frame(width: cw, height: ch)
                    .background { CaseShadow(size: CGSize(width: cw, height: ch), colour: tone.shade, strength: 0.45).offset(y: 5 * u) }
                    .rotationEffect(.degrees(3.2 * o)).offset(x: w * 0.11 * o)
                    // Not seen in the notch while the lid settles.
                    .opacity(CaseMath.smooth(o / 0.15))
            }
            lid(size, o, art, tone, u)
        }
        .frame(width: w, height: h)
        .scaleEffect(1 - (1 - CaseMath.openScale) * o)
        .offset(x: w * 0.25 * CaseMath.openScale * o)
    }

    private func lid(_ size: CGSize, _ o: Double, _ art: CaseArt?, _ tone: CaseTone, _ u: CGFloat) -> some View {
        let turn = CaseMath.swing * o, inside = turn > 90
        return ZStack {
            // Its own shadow turns with it: on the disc in the notch while shut, on the paper beside the case when open.
            CaseShadow(size: size, notched: true, colour: tone.shade, strength: 0.5 - 0.22 * o).offset(y: (2 + 7 * o) * u)
                .rotation3DEffect(.degrees(-turn), axis: (0, 1, 0), anchor: .leading, perspective: CaseMath.depth)
            // The lid has thickness: its own edge, a little behind the face, so it never vanishes side on.
            if o > 0 { ForEach(1..<4) { i in LidShape(u: u).fill(tone.rim).rotation3DEffect(.degrees(-turn), axis: (0, 1, 0), anchor: .leading, anchorZ: CGFloat(i) * 1.4 * u, perspective: CaseMath.depth) } }
            ZStack {
                if let art {
                    Image(uiImage: art.frosted).resizable()
                    if !inside { Image(uiImage: art.clear).resizable().opacity(focus) }
                } else {
                    // Until the lid is made: the photo's own small copy in the case's shape (A25), never a flat colour.
                    LidShape(u: u).fill(tone.face)
                    if let tiny = shot.flatMap(Photos.tinyImage) { Image(uiImage: tiny).resizable().scaledToFill().frame(width: size.width, height: size.height).clipShape(LidShape(u: u)).opacity(0.9) }
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).font(Kit.inter(13, 650))
                    Spacer(minLength: 0)
                    Text(line).font(Kit.inter(13, 500))
                }
                .lineLimit(1).foregroundStyle(Kit.ink).opacity(inside ? 0.35 : 1)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.x24).padding(.vertical, Spacing.x24)
                // The inside: the same print seen from behind, paler. Side on, the face turns out of the light.
                if inside { LidShape(u: u).fill(.white.opacity(0.34)) }
                if o > 0 { LidShape(u: u).fill(tone.shade.opacity((inside ? 0.12 : 0.24) * sin(turn * .pi / 180))) }
            }
            .rotation3DEffect(.degrees(-turn), axis: (0, 1, 0), anchor: .leading, perspective: CaseMath.depth)
        }
        .accessibilityHidden(true)
    }
}

/// The case's measures, in shares of its width; drawn at 273 pt.
enum CaseMath {
    static let drawn: CGFloat = 273
    /// Height over width.
    static let tall: CGFloat = 1.22
    /// The disc's width, and how far the lid swings.
    static let disc: CGFloat = 0.86, swing = 141.0, depth: CGFloat = 0.26
    /// Open, the case with its lid and disc takes the screen's width.
    static let openScale = 0.59
    static let gap: CGFloat = 36
    /// The least empty space over and under the row, together.
    static let air: CGFloat = 40

    /// The largest case the room allows, with the next one peeking.
    static func size(width: CGFloat, room: CGFloat) -> CGSize {
        let w = max(150, min(width * 0.72, room / tall)).rounded(.down)
        return CGSize(width: w, height: (w * tall).rounded(.down))
    }
    static func smooth(_ t: Double) -> Double { let t = min(1, max(0, t)); return t * t * (3 - 2 * t) }
    /// Lifts a colour until ink reads on it, in OKLab: the hue stays, strong colour rolls off gently and none is added.
    fileprivate static func lifted(_ c: SIMD3<Double>) -> SIMD3<Double> {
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
    /// How clear a lid is, `away` cases from the middle: clear for the last fifth of the way, frosted from two thirds.
    static func focus(_ away: Double) -> Double { 1 - smooth((abs(away) - 0.18) / 0.5) }
}

/// The lid: a rounded plate with a half-round thumb notch in its right edge, whose lips are rounded too.
struct LidShape: Shape {
    var u: CGFloat
    /// In from the edge, for the inner rim.
    var inset: CGFloat = 0
    var notched = true
    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset), corner = max(1, 33 * u - inset)
        let plate = Path(roundedRect: r, cornerRadius: corner, style: .continuous)
        guard notched else { return plate }
        // Round the notch the rim keeps its distance: a wider notch about the same centre.
        let n = 29 * u + inset, lip = max(1, 9 * u - inset / 2), c = CGPoint(x: rect.maxX, y: rect.midY)
        let dx = c.x - (r.maxX - lip), dy = ((n + lip) * (n + lip) - dx * dx).squareRoot(), a = atan2(dy, -dx)
        var cut = Path()
        cut.move(to: CGPoint(x: rect.maxX + 9, y: c.y - dy))
        cut.addLine(to: CGPoint(x: r.maxX, y: c.y - dy))
        cut.addArc(center: CGPoint(x: r.maxX - lip, y: c.y - dy), radius: lip, startAngle: .zero, endAngle: .radians(.pi - a), clockwise: false)
        cut.addArc(center: c, radius: n, startAngle: .radians(-a), endAngle: .radians(a), clockwise: true)
        cut.addArc(center: CGPoint(x: r.maxX - lip, y: c.y + dy), radius: lip, startAngle: .radians(a - .pi), endAngle: .zero, clockwise: false)
        cut.addLine(to: CGPoint(x: rect.maxX + 9, y: c.y + dy))
        cut.closeSubpath()
        return Path(plate.cgPath.subtracting(cut.cgPath))
    }
}

/// The shadow of one of the case's parts, a picture made once; it takes only the part's own room in the layout.
private struct CaseShadow: View {
    var size: CGSize
    var round = false, notched = false
    var colour: Color
    var strength: Double
    var body: some View {
        Color.clear.frame(width: size.width, height: size.height).overlay {
            if let image = CaseArt.shadow(size, round: round, notched: notched) { Image(uiImage: image).renderingMode(.template).fixedSize().foregroundStyle(colour).opacity(strength) }
        }
    }
}

/// The half that stays: a deeper tray of the same plastic, with a recess the card and disc lie in.
private struct CaseTray: View {
    var tone: CaseTone
    var u: CGFloat
    var body: some View {
        let edge = LinearGradient(colors: [.white.opacity(0.85), .white.opacity(0.15), tone.shade.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing)
        ZStack {
            LidShape(u: u, notched: false).fill(tone.rim)
            LidShape(u: u, inset: 0.5, notched: false).stroke(edge, lineWidth: 1)
            LidShape(u: u, inset: 9 * u, notched: false).fill(LinearGradient(colors: [tone.shade, tone.deep], startPoint: .topLeading, endPoint: .bottomTrailing))
            LidShape(u: u, inset: 9 * u, notched: false).stroke(LinearGradient(colors: [tone.shade.opacity(0.8), .white.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5 * u)
            // The seat the disc sits in.
            Circle().stroke(.white.opacity(0.22), lineWidth: 1.5 * u).padding(.horizontal, Spacing.x16)
        }
    }
}

/// The plastic's colours: the photo's most colourful main colour, at the lightness of tinted plastic.
struct CaseTone {
    var face: Color, rim: Color, deep: Color, shade: Color
    var rimRGB: SIMD3<Double>
    init(_ hexes: [String]) {
        func rgb(_ h: String) -> SIMD3<Double> {
            let v = UInt64(h.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
            return SIMD3(Double((v >> 16) & 255), Double((v >> 8) & 255), Double(v & 255)) / 255
        }
        func chroma(_ l: SIMD3<Double>) -> Double { (l.y * l.y + l.z * l.z).squareRoot() }
        // No photo: the grey of clear plastic on paper.
        let lab = hexes.map { OKLab.from(rgb($0)) }.max { chroma($0) < chroma($1) } ?? [0.8, 0, 0.004]
        let k = min(1, 0.1 / max(0.0001, chroma(lab)))
        func at(_ l: Double, _ c: Double) -> SIMD3<Double> {
            var s = c * k; while s > 0.05, !OKLab.fits([l, lab.y * s, lab.z * s]) { s -= 0.05 }
            return OKLab.to([l, lab.y * s, lab.z * s])
        }
        func colour(_ v: SIMD3<Double>) -> Color { Color(red: v.x, green: v.y, blue: v.z) }
        rimRGB = at(0.8, 1)
        face = colour(at(0.86, 0.8)); rim = colour(rimRGB); deep = colour(at(0.66, 1)); shade = colour(at(0.42, 0.9))
    }
}

/// A case's two lids, clear and frosted, as whole pictures: photo, frost, rims and the light on them.
struct CaseArt: Sendable {
    let clear: UIImage, frosted: UIImage
    struct Key: Hashable, Sendable { var file: String; var size: CGSize; var lettered: Bool; var scale: CGFloat }

    private final class Box { let art: CaseArt; init(_ a: CaseArt) { art = a } }
    nonisolated(unsafe) private static let cache: NSCache<NSString, Box> = { let c = NSCache<NSString, Box>(); c.totalCostLimit = 160 << 20; return c }()
    nonisolated(unsafe) private static let shadows = NSCache<NSString, UIImage>()
    nonisolated(unsafe) private static let context = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB)!])
    private static func name(_ k: Key) -> NSString { "\(k.file)|\(k.size.width)x\(k.size.height)|\(k.lettered)|\(k.scale)" as NSString }
    static func cached(_ k: Key) -> CaseArt? { cache.object(forKey: name(k))?.art }

    @MainActor private static var tones: [[String]: CaseTone] = [:]
    @MainActor static func tone(_ shot: Shot?) -> CaseTone {
        let c = shot?.colours ?? []
        if let t = tones[c] { return t }
        let t = CaseTone(c); tones[c] = t; return t
    }

    static func load(_ shot: Shot?, _ land: UIImage?, _ key: Key) async -> CaseArt? {
        if let hit = cached(key) { return hit }
        guard key.size.width >= 1, key.size.height >= 1 else { return nil }
        // A photo still coming is its small copy; the sharp one has another file name, so it is made when it is here.
        let path = shot?.path
        let photo = shot == nil ? land?.cgImage : shot?.waiting == true ? shot.flatMap(Photos.tinyImage)?.cgImage : await Task.detached(priority: .userInitiated) { path.flatMap(UIImage.init(contentsOfFile:))?.cgImage }.value
        let hexes = shot?.colours ?? []
        let art = await Task.detached(priority: .userInitiated) { bake(photo, key, tone: CaseTone(hexes).rimRGB) }.value
        if let art { cache.setObject(Box(art), forKey: name(key), cost: Int(key.size.width * key.size.height * key.scale * key.scale) * 8) }
        return art
    }

    /// The photo fills the lid. Frost lies at the rim and under the words only on the clear one, and lightly all over the
    /// other: the place can always be told (Rishith: "make sure each image is not over blurred").
    static func bake(_ photo: CGImage?, _ k: Key, tone: SIMD3<Double>) -> CaseArt? {
        let size = k.size, u = size.width / CaseMath.drawn, box = CGRect(origin: .zero, size: size)
        let toneColour = UIColor(red: tone.x, green: tone.y, blue: tone.z, alpha: 1)
        func draw(_ opaque: Bool, _ paint: (CGContext) -> Void) -> UIImage {
            let f = UIGraphicsImageRendererFormat(); f.scale = k.scale; f.opaque = opaque; f.preferredRange = .standard
            return UIGraphicsImageRenderer(size: size, format: f).image { paint($0.cgContext) }
        }
        let crop = draw(true) { c in
            toneColour.setFill(); c.fill(box)
            guard let photo else { return }
            let z = max(size.width / CGFloat(photo.width), size.height / CGFloat(photo.height)), w = CGFloat(photo.width) * z, h = CGFloat(photo.height) * z
            c.interpolationQuality = .high
            UIImage(cgImage: photo).draw(in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
        }
        guard let cg = crop.cgImage else { return nil }
        let full = CGRect(x: 0, y: 0, width: cg.width, height: cg.height)
        // A photo's small copy, drawn this large, is softened past its pixels.
        let up = photo.map { max(full.width / CGFloat($0.width), full.height / CGFloat($0.height)) } ?? 1
        let soft = CIFilter.gaussianBlur(); soft.inputImage = CIImage(cgImage: cg).clampedToExtent(); soft.radius = Float(up * 0.7)
        let base = up > 4 ? soft.outputImage!.cropped(to: full) : CIImage(cgImage: cg)
        func blurred(_ points: CGFloat) -> CIImage { let f = CIFilter.gaussianBlur(); f.inputImage = base.clampedToExtent(); f.radius = Float(points * k.scale); return f.outputImage! }
        // The frost under words: blurred past any detail, then lifted until ink reads on it, at a quarter of a point.
        let small = CGRect(x: 0, y: 0, width: (size.width / 4).rounded(), height: (size.height / 4).rounded())
        guard let few = context.createCGImage(blurred(13).transformed(by: .init(scaleX: small.width / full.width, y: small.height / full.height)), from: small) else { return nil }
        var px = Frost.pixels(few).map(CaseMath.lifted)
        let sw = few.width, sh = few.height
        var bytes = [UInt8](repeating: 255, count: sw * sh * 4)
        for i in px.indices { for j in 0..<3 { bytes[i * 4 + j] = UInt8((min(1, max(0, px[i][j])) * 255).rounded()) } }
        px = []
        guard let light = CGDataProvider(data: Data(bytes) as CFData).flatMap({ CGImage(width: sw, height: sh, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: sw * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: .init(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent) }) else { return nil }
        let frost = CIImage(cgImage: light).clampedToExtent().transformed(by: .init(scaleX: full.width / CGFloat(sw), y: full.height / CGFloat(sh))).cropped(to: full)

        // Where the frost is whole: under each line of words, easing off over 52 pt.
        let mask = draw(true) { c in
            UIColor.black.setFill(); c.fill(box)
            guard k.lettered else { return }
            let space = CGColorSpaceCreateDeviceGray(), n = 16
            let g = CGGradient(colorsSpace: space, colors: (0...n).map { CGColor(gray: 1 - CaseMath.smooth(Double($0) / Double(n)), alpha: 1) } as CFArray, locations: nil)!
            c.setBlendMode(.lighten)
            c.drawLinearGradient(g, start: CGPoint(x: 0, y: 36), end: CGPoint(x: 0, y: 88), options: .drawsBeforeStartLocation)
            c.drawLinearGradient(g, start: CGPoint(x: 0, y: size.height - 36), end: CGPoint(x: 0, y: size.height - 88), options: .drawsBeforeStartLocation)
        }
        guard let maskCG = mask.cgImage else { return nil }
        func over(_ under: CIImage) -> CIImage { let f = CIFilter.blendWithMask(); f.inputImage = frost; f.backgroundImage = under; f.maskImage = CIImage(cgImage: maskCG); return f.outputImage! }
        // Light frost: soft edges and a little paler, no more.
        let pale = CIFilter.dissolveTransition(); pale.inputImage = blurred(1.8).cropped(to: full); pale.targetImage = frost; pale.time = 0.34
        guard let clearCG = context.createCGImage(over(base), from: full), let frostedCG = context.createCGImage(over(pale.outputImage!), from: full), let rimCG = context.createCGImage(frost, from: full) else { return nil }

        let outer = LidShape(u: u).path(in: box).cgPath, inner = LidShape(u: u, inset: 9 * u).path(in: box).cgPath
        func gradient(_ stops: [(CGFloat, UIColor)]) -> CGGradient { CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: stops.map(\.1.cgColor) as CFArray, locations: stops.map(\.0))! }
        let from = CGPoint.zero, to = CGPoint(x: size.width, y: size.height)
        func stroke(_ c: CGContext, _ p: CGPath, _ width: CGFloat, _ stops: [(CGFloat, UIColor)]) {
            c.saveGState(); c.addPath(p); c.setLineWidth(width); c.replacePathWithStrokedPath(); c.clip()
            c.drawLinearGradient(gradient(stops), start: from, end: to, options: []); c.restoreGState()
        }
        let dark = UIColor(red: tone.x * 0.42, green: tone.y * 0.42, blue: tone.z * 0.42, alpha: 1)
        func finish(_ face: CGImage) -> UIImage {
            draw(false) { c in
                c.addPath(outer); c.clip()
                // The rim: the frost of the photo beside it, in the plastic's colour.
                UIImage(cgImage: rimCG).draw(in: box)
                toneColour.withAlphaComponent(0.24).setFill(); c.fill(box)
                c.saveGState(); c.addPath(inner); c.clip()
                UIImage(cgImage: face).draw(in: box)
                // The window lies a little below the rim: a soft shade along its top and left inside edge.
                c.setShadow(offset: CGSize(width: 1.5 * u, height: 2 * u), blur: 5 * u * k.scale, color: dark.withAlphaComponent(0.32).cgColor)
                c.addRect(box.insetBy(dx: -40, dy: -40)); c.addPath(inner); dark.setFill(); c.fillPath(using: .evenOdd)
                c.restoreGState()
                // Matte light from the upper left, a little shade at the lower right.
                c.drawLinearGradient(gradient([(0, .white.withAlphaComponent(0.26)), (0.34, .white.withAlphaComponent(0.04)), (0.62, .white.withAlphaComponent(0)), (1, dark.withAlphaComponent(0.16))]), start: from, end: to, options: [])
                stroke(c, inner, 1.6 * u, [(0, dark.withAlphaComponent(0.28)), (0.4, .white.withAlphaComponent(0.35)), (1, .white.withAlphaComponent(0.75))])
                stroke(c, outer, 6 * u, [(0, .white.withAlphaComponent(0.4)), (0.45, .white.withAlphaComponent(0.1)), (1, dark.withAlphaComponent(0.22))])
                stroke(c, outer, 2.4 * u, [(0, .white.withAlphaComponent(0.95)), (0.45, .white.withAlphaComponent(0.5)), (1, dark.withAlphaComponent(0.5))])
            }
        }
        return CaseArt(clear: finish(clearCG), frosted: finish(frostedCG))
    }

    /// A soft shadow's shape, tinted where it is used; small, and made once for each size.
    static func shadow(_ size: CGSize, round: Bool = false, notched: Bool = false) -> UIImage? {
        guard size.width >= 1, size.height >= 1 else { return nil }
        let key = "\(size.width)x\(size.height)\(round)\(notched)" as NSString
        if let hit = shadows.object(forKey: key) { return hit }
        let u = size.width / CaseMath.drawn, pad = 48 * u, all = CGSize(width: size.width + pad * 2, height: size.height + pad * 2)
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = false; f.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: all, format: f).image { r in
            let c = r.cgContext, box = CGRect(x: pad, y: pad, width: size.width, height: size.height), far: CGFloat = 4_000
            let p = notched ? LidShape(u: u).path(in: box).cgPath : round ? CGPath(ellipseIn: box, transform: nil) : CGPath(roundedRect: box, cornerWidth: 33 * u, cornerHeight: 33 * u, transform: nil)
            // Only the shadow is drawn: the shape itself is off the picture. A tight one where it touches, a wide soft one.
            var away = CGAffineTransform(translationX: -far, y: 0); let q = p.copy(using: &away)!
            for (blur, a) in notched ? [(12 * u, 0.8)] : [(10 * u, 0.55), (40 * u, 0.6)] {
                c.setShadow(offset: CGSize(width: far, height: 0), blur: blur, color: UIColor.black.withAlphaComponent(a).cgColor)
                c.addPath(q); c.setFillColor(UIColor.black.cgColor); c.fillPath()
            }
        }
        shadows.setObject(image, forKey: key)
        return image
    }
}

/// What waits in the case: the place's stamp, postmarked once you have been there.
struct CaseCard: View {
    var gem: Gem, land: UIImage?, been: Date?
    var body: some View { Stamp(shot: gem.shot, land: land, name: gem.name, date: been ?? Clock.now, postmark: been == nil ? 0 : 1).accessibilityHidden(true) }
}

/// And its medal: a blank coin until an outing there has been engraved in it.
struct CaseDisc: View {
    var gem: Gem, been: Date?
    @State private var coin: UIImage?
    @MainActor private static var blank: UIImage?
    @Environment(\.modelContext) private var context
    var body: some View {
        ZStack { if let coin = coin ?? Self.blank { Image(uiImage: coin).resizable() } else { Circle().fill(Color(white: 0.78)) } }
            .aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
            .task(id: been) {
                if Self.blank == nil, let press = MedalPress.shared, let stamp = await press.strike(MedalDie()) {
                    Self.blank = await press.still(stamp, MedalPose(size: 0.99), side: 720).map { UIImage(cgImage: $0, scale: 3, orientation: .up) }
                }
                coin = Self.blank
                guard been != nil, let o = Outings(context).at(place: gem.id).first(where: { $0.metres >= Medal.least }), let run = o.run, let plan = o.plan, Medal.earned(run),
                      let made = await Medal.make(run, plan, .of(run, in: Outings(context))) else { return }
                coin = await Medal.image(made, side: 240, pose: MedalPose(size: 0.99))
            }
    }
}

/// The row of cases: the next one peeks, each settles in the middle, turning a little in perspective as it passes.
struct CaseRow: View {
    /// One case: a place, what stands on its lid, and how it is read out.
    struct Item: Identifiable { var id: String, gem: Gem, top: String, line: String, said: String }
    var items: [Item]
    /// When a place was last reached.
    var been: (Gem) -> Date?
    @State private var lands: [String: UIImage] = [:]
    var size: CGSize
    var width: CGFloat
    @Binding var middle: String?
    /// The case being opened, and how far.
    var opening: String?
    var open: Double
    var zoom: Namespace.ID
    var tap: (Item) -> Void
    /// A finger has taken hold of the row.
    var held: () -> Void
    @State private var x: CGFloat = 0
    @State private var place = ScrollPosition(idType: String.self)
    /// The row stands on the case asked for: one that has just come starts at its first, which nobody chose.
    @State private var placed = false
    /// It moves under a finger, or still from it.
    @State private var moved = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let step = size.width + CaseMath.gap, x = Self.pin.map { CGFloat($0) * step } ?? x
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: CaseMath.gap) {
                ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                    let gem = item.gem, land = lands[gem.id]
                    let d = max(-1.5, min(1.5, Double(i) - Double(x / step))), mine = opening == item.id
                    Button { if middle == item.id || abs(d) < 0.5 { tap(item) } else { middle = item.id } } label: {
                        PlaceCase(shot: gem.shot, land: land, of: gem.id, name: item.top, line: item.line, focus: CaseMath.focus(d), open: mine ? open : 0) {
                            CaseCard(gem: gem, land: land, been: been(gem))
                        } disc: { CaseDisc(gem: gem, been: been(gem)) }
                    }
                    .buttonStyle(Pressed())
                    .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
                    .accessibilityLabel(item.said).accessibilityValue(tr("\(i + 1) of \(items.count)")).accessibilityIdentifier("case")
                    .accessibilitySortPriority(Double(items.count - i))
                    .frame(width: size.width, height: size.height)
                    // The place grows out of the open case and goes back into it: the lid and the disc reach past the shut one.
                    .frame(width: width, height: size.height + 64)
                    .matchedTransitionSource(id: "case-" + item.id, in: zoom)
                    .frame(width: size.width, height: size.height)
                    .task(id: gem.shot == nil) {
                        // A photo on its way is waited for; the land would only flash before it.
                        guard gem.shot == nil, lands[gem.id] == nil else { return }
                        if gem.candidate.photoFile != nil { try? await Task.sleep(for: .seconds(6)); if Task.isCancelled { return } }
                        lands[gem.id] = await LandStill.image(of: gem.spot, on: Clock.now, side: 440)
                    }
                    // The stamp of the case in the middle is printed before anyone lifts the lid.
                    .task(id: "\(middle == item.id) \(gem.shot?.file ?? "") \(land == nil)") {
                        guard middle == item.id, let source = StampPrint.Source(shot: gem.shot, land: land) else { return }
                        try? await Task.sleep(for: .seconds(0.25)); if Task.isCancelled { return }
                        _ = await StampPrint.make(source, large: true)
                    }
                    .rotation3DEffect(.degrees(still ? 0 : -16 * d), axis: (0, 1, 0), anchor: d > 0 ? .leading : .trailing, perspective: 0.5)
                    .scaleEffect(still ? 1 : 1 - 0.07 * min(1, abs(d)))
                    .opacity(opening == nil || mine ? 1 : 1 - open)
                    .zIndex(mine ? 1 : 0)
                }
            }
            .scrollTargetLayout()
            .accessibilityElement(children: .contain)
            .offset(x: Self.pin == nil ? 0 : -x)
        }
        .contentMargins(.horizontal, (width - size.width) / 2, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition($place, anchor: .center)
        .onChange(of: middle) { if placed, !moved { stand(moving: !still) } }
        .onChange(of: near) { if moved { tell() } }
        .task(id: items.map(\.id)) {
            // Once the cases are laid out: before that there is nothing to go to.
            placed = false
            for _ in 0..<20 where !Task.isCancelled && middle != nil && near != middle { stand(moving: false); try? await Task.sleep(for: .milliseconds(50)) }
            if !Task.isCancelled { placed = true }
        }
        .scrollClipDisabled()
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x + $0.contentInsets.leading } action: { self.x = $1 }
        .onScrollPhaseChange { _, new in
            if new == .interacting { held(); moved = true; placed = true }
            // Also where VoiceOver moved it.
            if new == .idle, placed { tell(); moved = false }
        }
        .sensoryFeedback(.selection, trigger: middle)
        .frame(height: size.height)
        .accessibilityIdentifier("row")
    }

    /// The case nearest the middle now.
    private var near: String? {
        guard !items.isEmpty else { return nil }
        return items[max(0, min(items.count - 1, Int((x / (size.width + CaseMath.gap)).rounded())))].id
    }
    private func stand(moving: Bool) {
        guard let middle, items.contains(where: { $0.id == middle }) else { return }
        withAnimation(moving ? .snappy : nil) { place.scrollTo(id: middle, anchor: .center) }
    }
    private func tell() { if let near, near != middle { middle = near } }

    /// Debug: `-caseat 0.5` stands the row half way to the second case, for pictures.
    static var pin: Double? {
        #if DEBUG
        Dump.args.firstIndex(of: "-caseat").flatMap { $0 + 1 < Dump.args.count ? Double(Dump.args[$0 + 1]) : nil }
        #else
        nil
        #endif
    }
}
