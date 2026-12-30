import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins

/// A QR code in our own drawing: its squares flow into each other, its corners are round and the C stands in its middle. It
/// is read as easily as a plain one: its highest correction (H) carries three times what the C covers.
struct FriendCode: Equatable, Sendable {
    /// Dark squares by row, from the top left corner.
    let rows: [[Bool]]
    var count: Int { rows.count }
    /// The empty edge a camera needs round it, in squares.
    static let quiet = 4

    init?(_ text: String) {
        let maker = CIFilter.qrCodeGenerator()
        maker.message = Data(text.utf8); maker.correctionLevel = "H"
        guard let image = maker.outputImage else { return nil }
        let wide = Int(image.extent.width), high = Int(image.extent.height)
        var bytes = [UInt8](repeating: 255, count: wide * high * 4)
        CIContext(options: [.workingColorSpace: NSNull()]).render(image, toBitmap: &bytes, rowBytes: wide * 4, bounds: image.extent, format: .RGBA8, colorSpace: nil)
        let dark = (0..<high).map { y in (0..<wide).map { x in bytes[(y * wide + x) * 4] < 128 } }
        // Apple leaves an edge of its own, which is not always as wide.
        guard let top = dark.firstIndex(where: { $0.contains(true) }), let left = dark[top].firstIndex(of: true), let right = dark[top].lastIndex(of: true) else { return nil }
        let side = right - left + 1
        guard side >= 21, (side - 17) % 4 == 0, top + side <= high else { return nil }
        rows = dark[top..<top + side].map { Array($0[left...right]) }
    }

    /// How many squares wide the round middle is that belongs to the C: a quarter of the code, and always an odd number, so
    /// that it stands in the very middle.
    var hole: Int { let n = Int((Double(count) * 0.255).rounded()); return n % 2 == 0 ? n + 1 : n }

    /// The code in a square, without its empty edge.
    func path(in box: CGRect) -> CGPath {
        let s = min(box.width, box.height) / CGFloat(count), x0 = box.midX - s * CGFloat(count) / 2, y0 = box.midY - s * CGFloat(count) / 2, all = CGMutablePath()
        for y in 0..<count { for x in 0..<count where shows(x, y) {
            let round = s * 0.5, up = shows(x, y - 1), down = shows(x, y + 1), before = shows(x - 1, y), after = shows(x + 1, y)
            // A corner is round where nothing goes on from it.
            add(all, CGRect(x: x0 + CGFloat(x) * s, y: y0 + CGFloat(y) * s, width: s, height: s), up || before ? 0 : round, up || after ? 0 : round, down || after ? 0 : round, down || before ? 0 : round)
        } }
        // The three large eyes that a camera looks for first.
        for (x, y) in [(0, 0), (count - 7, 0), (0, count - 7)] {
            let eye = CGRect(x: x0 + CGFloat(x) * s, y: y0 + CGFloat(y) * s, width: 7 * s, height: 7 * s)
            all.addPath(CGPath(roundedRect: eye, cornerWidth: 2.1 * s, cornerHeight: 2.1 * s, transform: nil))
            // Drawn the other way round, so it is a hole by either rule of filling.
            all.addPath(backwards(eye.insetBy(dx: s, dy: s), 1.3 * s))
            all.addPath(CGPath(roundedRect: eye.insetBy(dx: 2 * s, dy: 2 * s), cornerWidth: s, cornerHeight: s, transform: nil))
        }
        return all
    }
    /// The C of the app's icon, to be drawn as a line, and how thick.
    func letter(in box: CGRect) -> (line: CGPath, width: CGFloat) {
        let high = min(box.width, box.height) / CGFloat(count) * CGFloat(hole) * 0.62
        // On the icon's own measure it stands 664 high round (444, 507); its last stroke, which leads on to the u, ends early.
        let k = high / 664, c = CGMutablePath()
        c.move(to: .init(x: 676, y: 343))
        c.addCurve(to: .init(x: 516, y: 237), control1: .init(x: 649, y: 274), control2: .init(x: 592, y: 237))
        c.addCurve(to: .init(x: 207, y: 580), control1: .init(x: 356, y: 237), control2: .init(x: 207, y: 410))
        c.addCurve(to: .init(x: 405, y: 777), control1: .init(x: 207, y: 698), control2: .init(x: 283, y: 777))
        c.addCurve(to: .init(x: 681.4, y: 654.3), control1: .init(x: 493.2, y: 777), control2: .init(x: 584.4, y: 726.4))
        var put = CGAffineTransform(translationX: box.midX - 444 * k, y: box.midY - 507 * k).scaledBy(x: k, y: k)
        return (c.copy(using: &put) ?? c, 124 * k)
    }

    /// Whether a square is drawn by itself: dark, not of an eye, and not under the C.
    private func shows(_ x: Int, _ y: Int) -> Bool {
        guard x >= 0, y >= 0, x < count, y < count, rows[y][x], !eye(x, y) else { return false }
        let middle = Double(count - 1) / 2, dx = Double(x) - middle, dy = Double(y) - middle, r = Double(hole) / 2
        return dx * dx + dy * dy > r * r
    }
    private func eye(_ x: Int, _ y: Int) -> Bool { x < 7 && y < 7 || x >= count - 7 && y < 7 || x < 7 && y >= count - 7 }

    private func add(_ p: CGMutablePath, _ r: CGRect, _ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) {
        p.move(to: .init(x: r.minX + a, y: r.minY))
        p.addLine(to: .init(x: r.maxX - b, y: r.minY)); if b > 0 { p.addArc(tangent1End: .init(x: r.maxX, y: r.minY), tangent2End: .init(x: r.maxX, y: r.minY + b), radius: b) }
        p.addLine(to: .init(x: r.maxX, y: r.maxY - c)); if c > 0 { p.addArc(tangent1End: .init(x: r.maxX, y: r.maxY), tangent2End: .init(x: r.maxX - c, y: r.maxY), radius: c) }
        p.addLine(to: .init(x: r.minX + d, y: r.maxY)); if d > 0 { p.addArc(tangent1End: .init(x: r.minX, y: r.maxY), tangent2End: .init(x: r.minX, y: r.maxY - d), radius: d) }
        p.addLine(to: .init(x: r.minX, y: r.minY + a)); if a > 0 { p.addArc(tangent1End: .init(x: r.minX, y: r.minY), tangent2End: .init(x: r.minX + a, y: r.minY), radius: a) }
        p.closeSubpath()
    }
    private func backwards(_ r: CGRect, _ k: CGFloat) -> CGPath {
        let p = CGMutablePath()
        p.move(to: .init(x: r.minX + k, y: r.minY))
        p.addArc(tangent1End: .init(x: r.minX, y: r.minY), tangent2End: .init(x: r.minX, y: r.minY + k), radius: k)
        p.addArc(tangent1End: .init(x: r.minX, y: r.maxY), tangent2End: .init(x: r.minX + k, y: r.maxY), radius: k)
        p.addArc(tangent1End: .init(x: r.maxX, y: r.maxY), tangent2End: .init(x: r.maxX, y: r.maxY - k), radius: k)
        p.addArc(tangent1End: .init(x: r.maxX, y: r.minY), tangent2End: .init(x: r.maxX - k, y: r.minY), radius: k)
        p.closeSubpath()
        return p
    }

    /// The whole code as a picture on white, with its empty edge.
    func picture(side: Int, ink: CGColor = CGColor(srgbRed: 0, green: 99 / 255, blue: 217 / 255, alpha: 1)) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let whole = CGRect(x: 0, y: 0, width: side, height: side), edge = CGFloat(side) / CGFloat(count + 2 * Self.quiet) * CGFloat(Self.quiet), box = whole.insetBy(dx: edge, dy: edge)
        c.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)); c.fill(whole)
        // Ours counts from the top.
        c.translateBy(x: 0, y: CGFloat(side)); c.scaleBy(x: 1, y: -1)
        c.setFillColor(ink); c.addPath(path(in: box)); c.fillPath()
        let mark = letter(in: box)
        c.setStrokeColor(ink); c.setLineWidth(mark.width); c.setLineCap(.round); c.setLineJoin(.round); c.addPath(mark.line); c.strokePath()
        return c.makeImage()
    }
}
