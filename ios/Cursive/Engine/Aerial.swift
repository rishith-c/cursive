import CoreLocation
import Foundation
import ImageIO

/// Photographs of the ground, taken from aeroplanes: USGS The National Map, orthoimagery in the public domain, and only for the
/// United States. Elsewhere there are none, and the land is painted.
enum Aerial {
    static let credit = "Aerial photos: USGS, The National Map"
    static let finest = 16
    /// The states, Alaska on both sides of the date line, Hawaii, Puerto Rico with the Virgin Islands, Guam with the
    /// Marianas, and American Samoa. South, west, north, east.
    private static let lands: [(Double, Double, Double, Double)] = [(24.3, -125, 49.05, -95.2), (24.3, -95.2, 49.5, -66.8), (51, -180, 71.6, -129.9), (51, 172, 53.6, 180), (18.8, -160.5, 22.4, -154.6), (17.6, -68, 18.6, -64.5), (13.1, 144.5, 20.7, 146.2), (-14.7, -171.2, -11, -168)]
    /// Whether anybody photographed the ground there: elsewhere the service is not asked, and nothing waits for it.
    static func covers(_ c: CLLocationCoordinate2D) -> Bool { lands.contains { c.latitude > $0.0 && c.longitude > $0.1 && c.latitude < $0.2 && c.longitude < $0.3 } }

    static func url(z: Int, x: Int, y: Int) -> URL { URL(string: "https://basemap.nationalmap.gov/arcgis/rest/services/USGSImageryOnly/MapServer/tile/\(z)/\(y)/\(x)")! }

    /// Not in Low Data Mode: the painted land does without.
    private static func request(_ z: Int, _ x: Int, _ y: Int) -> URLRequest { var r = URLRequest(url: url(z: z, x: x, y: y)); r.allowsConstrainedNetworkAccess = false; return r }

    /// A square picture of the ground, north up, `half` metres from its middle to its edges. Clear where there is no photo.
    struct Square: Sendable { let bytes: [UInt8], side: Int, half: Double }

    /// The square around a place. Nil when there is no photo of most of it.
    static func square(around c: CLLocationCoordinate2D, metres: Double, zoom: Int) async -> Square? {
        let t = Relief.tiles(around: c, metres: metres, zoom: zoom), side = Int(t.size.rounded())
        var found: [(x: Int, y: Int, image: CGImage)] = []
        await withTaskGroup(of: (Int, Int, CGImage?).self) { group in
            for x in t.x { for y in t.y { group.addTask { (x, y, await tile(z: zoom, x: x, y: y)) } } }
            for await (x, y, image) in group { if let image { found.append((x, y, image)) } }
        }
        guard found.count * 2 > t.x.count * t.y.count, side > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        guard let ctx = CGContext(data: &bytes, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        // Whole pixels, so no line shows between two tiles.
        for f in found { ctx.draw(f.image, in: CGRect(x: f.x * 256 - Int(t.x0.rounded()), y: side - (f.y + 1) * 256 + Int(t.y0.rounded()), width: 256, height: 256)) }
        soften(ctx, t.x, t.y, Set(found.map { "\($0.x) \($0.y)" })) { CGPoint(x: $0 * 256 - Int(t.x0.rounded()), y: side - $1 * 256 + Int(t.y0.rounded())) }
        return Square(bytes: bytes, side: side, half: metres / 2)
    }

    /// Beside a tile that is missing the photo runs out softly, with no straight edge. `corner` is a tile's top left.
    private static func soften(_ ctx: CGContext, _ xs: ClosedRange<Int>, _ ys: ClosedRange<Int>, _ found: Set<String>, corner: (Int, Int) -> CGPoint) {
        guard found.count < xs.count * ys.count, let fade = CGGradient(colorsSpace: nil, colors: [CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0)] as CFArray, locations: nil) else { return }
        ctx.setBlendMode(.destinationOut)
        for x in xs { for y in ys where !found.contains("\(x) \(y)") {
            let c = corner(x, y), wide = 200.0
            // Rings around the missing tile: straight along its sides, round at its corners.
            for (dx, dy) in [(-1, 0), (1, 0), (0, -1), (0, 1)] where found.contains("\(x + dx) \(y + dy)") {
                let n = corner(x + dx, y + dy), from = CGPoint(x: dx == 0 ? c.x : c.x + (dx > 0 ? 256 : 0), y: dy == 0 ? c.y : c.y - (dy > 0 ? 256 : 0))
                ctx.saveGState(); ctx.clip(to: CGRect(x: n.x, y: n.y - 256, width: 256, height: 256))
                ctx.drawLinearGradient(fade, start: from, end: CGPoint(x: from.x + Double(dx) * wide, y: from.y - Double(dy) * wide), options: []); ctx.restoreGState()
            }
            for (dx, dy) in [(-1, -1), (1, -1), (-1, 1), (1, 1)] where found.contains("\(x + dx) \(y + dy)") && found.contains("\(x + dx) \(y)") && found.contains("\(x) \(y + dy)") {
                let n = corner(x + dx, y + dy), at = CGPoint(x: c.x + (dx > 0 ? 256 : 0), y: c.y - (dy > 0 ? 256 : 0))
                ctx.saveGState(); ctx.clip(to: CGRect(x: n.x, y: n.y - 256, width: 256, height: 256))
                ctx.drawRadialGradient(fade, startCenter: at, startRadius: 0, endCenter: at, endRadius: wide, options: []); ctx.restoreGState()
            }
        } }
    }

    private static func tile(z: Int, x: Int, y: Int) async -> CGImage? {
        let file = Relief.folder.appending(path: "photo-\(z)-\(x)-\(y).jpg")
        var data = try? Data(contentsOf: file)
        if data == nil, let (d, r) = try? await URLSession.shared.data(for: request(z, x, y)), (r as? HTTPURLResponse)?.statusCode == 200 { try? d.write(to: file, options: .atomic); data = d }
        guard let data, let src = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        return empty(image) ? nil : image
    }
    /// White all over: the service's own empty tile. A salt flat or snow is never that even.
    private static func empty(_ image: CGImage) -> Bool {
        var px = [UInt8](repeating: 0, count: 16 * 16 * 4)
        guard let ctx = CGContext(data: &px, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 64, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: 16, height: 16))
        return stride(from: 0, to: px.count, by: 4).allSatisfy { min(px[$0], px[$0 + 1], px[$0 + 2]) > 252 }
    }
}
