import SwiftUI

/// The perforation: holes on a line round the stamp, one pitch apart and one on every corner, so every bite is whole at
/// any size. Counted clockwise from the top left corner.
enum StampMath {
    static let across = 14, down = 16
    static let holes = 2 * (across + down)
    static let ratio = CGFloat(across) / CGFloat(down)
    /// A hole's radius, in pitches.
    static let bite: CGFloat = 0.3
    /// The white round the picture and the strip of paper under it, in pitches.
    static let border: CGFloat = 1.15, foot: CGFloat = 2.25
    /// The rest of the sheet round the stamp, in pitches.
    static let margin: CGFloat = 1.9
    /// Without a name under it the picture has the same border all round.
    static func picture(_ size: CGSize, named: Bool = true) -> CGRect {
        let p = size.width / CGFloat(across)
        return CGRect(x: border * p, y: border * p, width: size.width - 2 * border * p, height: size.height - (border + (named ? foot : border)) * p)
    }
    static func pictureRatio(named: Bool) -> CGFloat { let b = picture(CGSize(width: 140, height: 160), named: named); return b.width / b.height }

    static func hole(_ i: Int, _ size: CGSize) -> CGPoint {
        let i = ((i % holes) + holes) % holes, x = size.width / CGFloat(across), y = size.height / CGFloat(down)
        switch i {
        case ..<across: return CGPoint(x: CGFloat(i) * x, y: 0)
        case ..<(across + down): return CGPoint(x: size.width, y: CGFloat(i - across) * y)
        case ..<(2 * across + down): return CGPoint(x: size.width - CGFloat(i - across - down) * x, y: size.height)
        default: return CGPoint(x: 0, y: size.height - CGFloat(i - 2 * across - down) * y)
        }
    }
    static func punched(_ k: Double) -> Int { Int((min(1, max(0, k)) * Double(holes) + 1e-6).rounded(.down)) }
}

/// The stamp's outline with its first holes bitten out of it.
struct StampEdge: Shape {
    var punched = 1.0
    var animatableData: Double { get { punched } set { punched = newValue } }
    func path(in rect: CGRect) -> Path {
        let size = rect.size, r = min(size.width / CGFloat(StampMath.across), size.height / CGFloat(StampMath.down)) * StampMath.bite, n = StampMath.punched(punched)
        let corners = [0, StampMath.across, StampMath.across + StampMath.down, 2 * StampMath.across + StampMath.down]
        var p = Path()
        for i in 0..<StampMath.holes {
            let c = StampMath.hole(i, size), at = CGPoint(x: rect.minX + c.x, y: rect.minY + c.y)
            // Along the top the arc runs from 180 to 0 degrees through the paper; each side turns it by 90.
            let side = Double(corners.lastIndex { $0 <= i } ?? 0), corner = corners.contains(i)
            guard i < n else { if i == 0 { p.move(to: at) } else { p.addLine(to: at) }; continue }
            let from = Angle.degrees((corner ? 90 : 180) + side * 90)
            let start = CGPoint(x: at.x + r * cos(from.radians), y: at.y + r * sin(from.radians))
            if i == 0 { p.move(to: start) } else { p.addLine(to: start) }
            p.addRelativeArc(center: at, radius: r, startAngle: from, delta: .degrees(corner ? -90 : -180))
        }
        p.closeSubpath()
        return p
    }
}

/// The sheet a stamp is printed on, with the holes punched so far. Fill it even-odd.
private struct StampSheet: Shape {
    var punched: Double
    func path(in rect: CGRect) -> Path {
        let p = rect.width / CGFloat(StampMath.across), r = p * StampMath.bite, m = p * StampMath.margin
        var path = Path(rect.insetBy(dx: -m, dy: -m))
        for i in 0..<StampMath.punched(punched) {
            let c = StampMath.hole(i, rect.size)
            path.addEllipse(in: CGRect(x: rect.minX + c.x - r, y: rect.minY + c.y - r, width: 2 * r, height: 2 * r))
        }
        return path
    }
}

/// The sheet round the stamp: one piece while it is printed and punched, then its four strips are torn away.
struct StampSelvage: View {
    var punched: Double
    /// 0 whole, 1 gone.
    var torn: Double
    var body: some View {
        GeometryReader { g in
            let m = g.size.width / CGFloat(StampMath.across) * StampMath.margin, w = g.size.width, h = g.size.height
            if torn <= 0 {
                StampSheet(punched: punched).fill(StampPaper.colour, style: FillStyle(eoFill: true))
                    .shadow(color: .black.opacity(0.10), radius: 1, y: 1).shadow(color: .black.opacity(0.13), radius: 16, y: 12)
            } else if torn < 1 {
                let strips = [CGRect(x: -m, y: -m, width: w + 2 * m, height: m), CGRect(x: w, y: 0, width: m, height: h),
                              CGRect(x: -m, y: h, width: w + 2 * m, height: m), CGRect(x: -m, y: 0, width: m, height: h)]
                let ways: [(x: CGFloat, y: CGFloat, turn: Double)] = [(0.1, -0.9, 5), (1, 0.25, 9), (-0.1, 1, -4), (-1, 0.35, -8)]
                ForEach(0..<4, id: \.self) { i in
                    // One strip after another.
                    let k = min(1, max(0, torn * 1.6 - Double(i) * 0.2)), e = k * k
                    StampSheet(punched: 1).fill(StampPaper.colour, style: FillStyle(eoFill: true))
                        .mask { Rectangle().path(in: strips[i]) }
                        .shadow(color: .black.opacity(0.12), radius: 2, y: 2)
                        .rotationEffect(.degrees(ways[i].turn * e), anchor: UnitPoint(x: strips[i].midX / w, y: strips[i].midY / h))
                        .offset(x: ways[i].x * e * 130, y: ways[i].y * e * 130 + 60 * e * e)
                        .opacity(min(1, (1 - k) * 3.5))
                }
            }
        }
        .accessibilityHidden(true).allowsHitTesting(false)
    }
}

/// The paper of a finished stamp with its own small shadow, drawn once for each size and shared by every stamp.
@MainActor enum StampPaper {
    nonisolated static let white = SIMD3<Double>(254, 253, 250) / 255
    static let colour = Color(red: white.x, green: white.y, blue: white.z)
    private static let warm = Color(hex: "#F5F1E8")
    private static let kept = NSCache<NSNumber, UIImage>()
    /// Room round the paper for its shadow, as a part of the width.
    static let room: CGFloat = 0.1

    static func image(_ width: CGFloat) -> UIImage {
        let w = max(40, (width / 20).rounded(.up) * 20), key = NSNumber(value: Double(w))
        if let image = kept.object(forKey: key) { return image }
        let size = CGSize(width: w, height: w / StampMath.ratio), pad = w * room
        // At the size of the book white paper would be lost on the page: it is a little warmer, and lies a little higher.
        let small = w <= 130
        let f = UIGraphicsImageRendererFormat(); f.scale = 3; f.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: size.width + 2 * pad, height: size.height + 2 * pad), format: f).image { r in
            let c = r.cgContext, path = StampEdge().path(in: CGRect(origin: CGPoint(x: pad, y: pad), size: size)).cgPath
            for (blur, drop, dark) in (small ? [(w * 0.12, w * 0.05, 0.16), (w * 0.022, w * 0.009, 0.34)] : [(w * 0.05, w * 0.026, 0.16), (w * 0.012, w * 0.006, 0.22)]) {
                c.saveGState()
                c.setShadow(offset: CGSize(width: 0, height: drop), blur: blur, color: UIColor.black.withAlphaComponent(dark).cgColor)
                c.setFillColor(UIColor(small ? Self.warm : colour).cgColor); c.addPath(path); c.fillPath()
                c.restoreGState()
            }
            c.addPath(path); c.clip()
            if w > 130, let grain = StampNoise.grain { c.setAlpha(0.45); c.setBlendMode(.multiply); c.draw(grain, in: CGRect(x: 0, y: 0, width: 256, height: 256), byTiling: true) }
        }
        kept.setObject(image, forKey: key)
        return image
    }
}

/// Seeded grains, the same at every start.
enum StampNoise {
    static func bytes(_ count: Int, seed: UInt64) -> [UInt8] {
        var s = seed
        return (0..<count).map { _ in s ^= s << 13; s ^= s >> 7; s ^= s << 17; return UInt8(truncatingIfNeeded: s >> 24) }
    }
    private static func grey(_ side: Int, _ value: (Int, Int) -> UInt8) -> CGImage? {
        var b = [UInt8](repeating: 0, count: side * side)
        for y in 0..<side { for x in 0..<side { b[y * side + x] = value(x, y) } }
        return CGDataProvider(data: Data(b) as CFData).flatMap {
            CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [], provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        }
    }
    /// Where ink missed the paper: black, with grey up to `depth`.
    static func mottle(_ depth: Double) -> CGImage? { let n = bytes(256 * 256, seed: 0x5eed_0003); return grey(256) { x, y in UInt8(Double(n[y * 256 + x]) * depth) } }
    /// The paper's own grain: nearly white.
    static let grain: CGImage? = { let n = bytes(256 * 256, seed: 0x5eed_0001); return grey(256) { x, y in 255 - n[y * 256 + x] / 20 } }()
    /// How well a rubber stamp's ink took, spot by spot: soft patches and small misses. An alpha mask.
    @MainActor static let ink: UIImage? = {
        let side = 256, n = bytes(side * side, seed: 0x5eed_0002)
        func at(_ x: Int, _ y: Int, _ cell: Int) -> Double {
            let i = x / cell, j = y / cell, u = Double(x % cell) / Double(cell), v = Double(y % cell) / Double(cell), per = side / cell
            func g(_ a: Int, _ b: Int) -> Double { Double(n[((b % per) * 71 + cell * 13) % side * side + (a % per)]) / 255 }
            let s = u * u * (3 - 2 * u), t = v * v * (3 - 2 * v)
            return (g(i, j) * (1 - s) + g(i + 1, j) * s) * (1 - t) + (g(i, j + 1) * (1 - s) + g(i + 1, j + 1) * s) * t
        }
        var b = [UInt8](repeating: 0, count: side * side * 4)
        for y in 0..<side { for x in 0..<side {
            let patch = 0.55 * at(x, y, 64) + 0.45 * at(x, y, 16), speck = 0.5 * at(x, y, 4) + 0.5 * Double(n[y * side + x]) / 255
            let a = min(1, 0.62 + 0.6 * patch) * (speck < 0.24 + 0.2 * (1 - patch) ? 0.3 : 1)
            b[(y * side + x) * 4 + 3] = UInt8(a * 255)
        } }
        return CGDataProvider(data: Data(b) as CFData).flatMap {
            CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: $0, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        }.map { UIImage(cgImage: $0) }
    }()
}

/// A place's postage stamp: perforated white paper, the place's own photo printed inside a thin border, its name at the
/// foot and the year. Artwork: its words are sized with the paper, not with the phone's text size, so a page that shows
/// one says the name in its own type too.
struct Stamp: View {
    var shot: Shot?
    /// Shown where there is no photo: the place's own land (`LandStill`).
    var land: UIImage?
    /// Nil where the words would be too small to read: then there are none.
    var name: String?
    var date: Date
    /// The four plates one after another: yellow, magenta, cyan, black.
    var ink = 1.0
    /// Holes punched round the edge.
    var punched = 1.0
    /// Below 1 the mark is coming down on the paper; at 1 it has hit.
    var postmark = 0.0
    @State private var made: StampPrint?

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, box = StampMath.picture(g.size, named: name != nil), large = w > 130 || name != nil, source = StampPrint.Source(shot: shot, land: land)
            let print = source.flatMap { s in StampPrint.kept(s, large: large) ?? (made?.key == s.key ? made : nil) }
            ZStack(alignment: .topLeading) {
                if punched >= 1 {
                    let pad = w * StampPaper.room
                    Image(uiImage: StampPaper.image(w)).resizable().frame(width: w + 2 * pad, height: g.size.height + 2 * pad).offset(x: -pad, y: -pad)
                } else { StampEdge(punched: punched).fill(StampPaper.colour) }
                Group {
                    if let print { picture(print, box) } else if source == nil, ink >= 1 { nothing(box) }
                }
                .frame(width: box.width, height: box.height).offset(x: box.minX, y: box.minY)
                if ink > 0.75 { words(w).opacity(min(1, (ink - 0.75) * 8)) }
                if postmark > 0 {
                    let dark = print?.dark ?? false, left = print?.left ?? false, side = w * 0.46
                    Postmark(name: name, date: date, left: left, light: dark)
                        .frame(width: side, height: side)
                        .scaleEffect(1.5 - 0.5 * min(1, postmark), anchor: .center)
                        .opacity(postmark >= 1 ? 1 : 0.25 * postmark)
                        .offset(x: left ? w * 0.07 : w * 0.47, y: w * 0.08)
                        .frame(width: w, height: g.size.height, alignment: .topLeading)
                        .clipShape(StampEdge(punched: punched))
                }
            }
            .task(id: "\(source?.key ?? "")\(large)") { if let source { made = await StampPrint.make(source, large: large) } }
        }
        .aspectRatio(StampMath.ratio, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([tr("Stamp"), name, date.formatted(date: .long, time: .omitted)].compactMap { $0 }.joined(separator: ", "))
    }

    /// Finished: one picture. While it is printed: its four plates, each sliding in from its own side.
    @ViewBuilder private func picture(_ print: StampPrint, _ box: CGRect) -> some View {
        if ink >= 1 || print.plates.isEmpty {
            Image(uiImage: print.picture).resizable().interpolation(.high).scaledToFill()
                .frame(width: box.width * (1 + 2 * StampPrint.bleed), height: box.height * (1 + 2 * StampPrint.bleed)).clipped()
                .blendMode(print.plates.isEmpty ? .normal : .multiply).opacity(ink >= 1 ? 1 : ink)
        } else {
            ZStack {
                ForEach(print.plates.indices, id: \.self) { i in
                    let k = min(1, max(0, ink * 4 - Double(i))), far = StampPrint.slide(k), from = StampPrint.sides[i], off = StampPrint.settle[i]
                    if k > 0 {
                        Image(uiImage: print.plates[i]).resizable().frame(width: box.width, height: box.height)
                            .offset(x: box.width * (off.x + from.x * far), y: box.width * (off.y + from.y * far))
                            .opacity(min(1, k * 6)).blendMode(.multiply)
                    }
                }
            }
        }
    }
    /// Neither a photo nor its land is known: the flag that marks the place on every route.
    private func nothing(_ box: CGRect) -> some View {
        ZStack { Kit.warm; Image(systemName: "flag").resizable().scaledToFit().fontWeight(.light).foregroundStyle(Kit.ink).frame(width: box.width * 0.26) }
    }
    /// Laid out once at 340 wide and scaled with the paper.
    private func words(_ w: CGFloat) -> some View {
        let full: CGFloat = 340, p = full / CGFloat(StampMath.across), inside = full - 2 * StampMath.border * p, tall = full / StampMath.ratio
        return HStack(alignment: .firstTextBaseline, spacing: Spacing.x16) {
            if let name {
                Text(name).kitType(.heading, 700).lineLimit(1).minimumScaleFactor(0.5)
                Spacer(minLength: 0)
                Text(date.formatted(.dateTime.year())).kitType(.heading, 500).lineLimit(1).fixedSize()
            }
        }
        .foregroundStyle(Kit.ink).dynamicTypeSize(.large)
        .frame(width: inside, height: StampMath.foot * p)
        .offset(x: StampMath.border * p, y: tall - StampMath.foot * p)
        .frame(width: full, height: tall, alignment: .topLeading)
        .scaleEffect(w / full, anchor: .topLeading)
        .frame(width: w, height: w / StampMath.ratio, alignment: .topLeading)
    }
}

/// The round mark of the day: the place round the ring, the real date and time in it, and the lines that cancel the
/// stamp, in ink that did not take evenly.
struct Postmark: View {
    var name: String?
    var date: Date
    /// The lines run off to the right instead of the left.
    var left = false
    /// Light ink, on a picture too dark for black.
    var light = false
    var body: some View {
        GeometryReader { g in
            let k = g.size.width / 100
            Canvas { c, size in
                // The canvas is three rings wide, for the lines on either side.
                c.scaleBy(x: k, y: k); c.translateBy(x: 150, y: 50)
                let ink = GraphicsContext.Shading.color(light ? Color(hex: "#f4f1ea") : Color(hex: "#15181d"))
                c.stroke(Path(ellipseIn: CGRect(x: -48, y: -48, width: 96, height: 96)), with: ink, lineWidth: 2.2)
                c.stroke(Path(ellipseIn: CGRect(x: -33, y: -33, width: 66, height: 66)), with: ink, lineWidth: 1.1)
                for i in 0..<5 {
                    var wave = Path(); let y = Double(i - 2) * 12, x0 = (48.0 * 48 - y * y).squareRoot() + 2
                    for s in 0...40 {
                        let x = x0 + (149 - x0) * Double(s) / 40, q = CGPoint(x: left ? x : -x, y: y + 2.4 * sin(x / 6.5))
                        if s == 0 { wave.move(to: q) } else { wave.addLine(to: q) }
                    }
                    c.stroke(wave, with: ink, lineWidth: 2)
                }
                func line(_ s: String, _ type: TextStyle, _ weight: CGFloat, _ scale: CGFloat, _ y: CGFloat) {
                    var d = c; d.translateBy(x: 0, y: y); d.scaleBy(x: scale, y: scale)
                    var t = d.resolve(Text(s).font(Kit.style(type, weight))); t.shading = ink
                    d.draw(t, at: .zero, anchor: .center)
                }
                line(date.formatted(.dateTime.day().month(.abbreviated)), .text, 700, 0.92, -10)
                line(date.formatted(.dateTime.year()), .text, 700, 0.92, 5)
                line(date.formatted(date: .omitted, time: .shortened), .fine, 600, 0.72, 19)
                if let name {
                    // Letter by letter along the upper half, eased smaller where the name is long.
                    let letters = name.map { c.resolve(Text(String($0)).font(Kit.style(.fine, 650))) }
                    let widths = letters.map { max(3.4, $0.measure(in: CGSize(width: 99, height: 99)).width) }, whole = widths.reduce(0, +)
                    let radius = 40.5, scale = min(0.86, 1.72 * .pi * radius / whole)
                    var at = -whole * scale / 2 / radius
                    for (l, w) in zip(letters, widths) {
                        let half = w * scale / 2 / radius; at += half
                        var d = c; d.rotate(by: .radians(at)); d.translateBy(x: 0, y: -radius); d.scaleBy(x: scale, y: scale)
                        var l = l; l.shading = ink; d.draw(l, at: .zero, anchor: .center); at += half
                    }
                }
            }
            .frame(width: g.size.width * 3, height: g.size.width)
            .mask { if let took = StampNoise.ink { Image(uiImage: took).resizable(resizingMode: .tile) } else { Rectangle() } }
            .offset(x: -g.size.width)
            .opacity(0.88)
        }
        .rotationEffect(.degrees(left ? -9 : 11))
        .dynamicTypeSize(.large).accessibilityHidden(true).allowsHitTesting(false)
    }
}
