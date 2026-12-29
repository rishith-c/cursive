import Accelerate
import CoreLocation
import Foundation
import ImageIO

/// Real elevation from the Terrain Tiles open dataset (Mapzen, on AWS Open Data; sources include USGS 3DEP, NASA SRTM,
/// GMTED and ETOPO). Terrarium PNG tiles: elevation in metres = R * 256 + G + B / 256 - 32768.
struct HeightGrid: Sendable {
    var width: Int, height: Int
    /// Metres between neighbouring cells.
    var spacing: Double
    var values: [Float]
    /// Global pixel position of cell (0, 0) at `zoom`, and how many global pixels one cell spans.
    var originX: Double, originY: Double, step: Double, zoom: Int

    func at(_ x: Int, _ y: Int) -> Float { values[min(height - 1, max(0, y)) * width + min(width - 1, max(0, x))] }
    func sample(_ fx: Double, _ fy: Double) -> Float {
        let x0 = Int(fx.rounded(.down)), y0 = Int(fy.rounded(.down)), tx = Float(fx - Double(x0)), ty = Float(fy - Double(y0))
        let a = at(x0, y0) * (1 - tx) + at(x0 + 1, y0) * tx, b = at(x0, y0 + 1) * (1 - tx) + at(x0 + 1, y0 + 1) * tx
        return a * (1 - ty) + b * ty
    }
    var low: Float { values.min() ?? 0 }
    var high: Float { values.max() ?? 0 }
    /// Where a coordinate falls on the grid, in cells.
    func cell(_ c: CLLocationCoordinate2D) -> (x: Double, y: Double) {
        let p = Relief.pixel(c, zoom: zoom)
        return ((p.x - originX) / step, (p.y - originY) / step)
    }
}

enum Relief {
    static let credit = "Elevation: Terrain Tiles (Mapzen, AWS Open Data; USGS, NASA SRTM and others)"

    static func decode(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> Double { Double(r) * 256 + Double(g) + Double(b) / 256 - 32768 }

    /// Web Mercator global pixel position (256-pixel tiles).
    static func pixel(_ c: CLLocationCoordinate2D, zoom: Int) -> (x: Double, y: Double) {
        let n = 256 * pow(2, Double(zoom)), lat = c.latitude * .pi / 180
        return ((c.longitude + 180) / 360 * n, (1 - log(tan(lat) + 1 / cos(lat)) / .pi) / 2 * n)
    }
    static func metresPerPixel(lat: Double, zoom: Int) -> Double { 156_543.034 * cos(lat * .pi / 180) / pow(2, Double(zoom)) }

    static func url(z: Int, x: Int, y: Int) -> URL { URL(string: "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/\(z)/\(x)/\(y).png")! }
    static var folder: URL {
        let f = URL.cachesDirectory.appending(path: "terrain")
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        return f
    }

    /// The tiles of the first run's mountain, which are in the app.
    private static func own(_ z: Int, _ x: Int, _ y: Int) -> URL? { Bundle.main.url(forResource: "\(z)-\(x)-\(y)", withExtension: "tile") }

    /// One tile's 256 x 256 elevations, from the cache or the network.
    static func tile(z: Int, x: Int, y: Int) async throws -> [Float] {
        let file = folder.appending(path: "\(z)-\(x)-\(y).png")
        let data: Data
        if let d = (try? Data(contentsOf: file)) ?? own(z, x, y).flatMap({ try? Data(contentsOf: $0) }) { data = d } else {
            let (d, r) = try await URLSession.shared.data(from: url(z: z, x: x, y: y))
            guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            try? d.write(to: file, options: .atomic); data = d
        }
        guard let src = CGImageSourceCreateWithData(data as CFData, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { throw URLError(.cannotDecodeContentData) }
        var px = [UInt8](repeating: 0, count: 256 * 256 * 4)
        let ctx = CGContext(data: &px, width: 256, height: 256, bitsPerComponent: 8, bytesPerRow: 256 * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: 256, height: 256))
        // `decode`, for all of them at once.
        var z = [Float](repeating: -32768, count: 256 * 256), one = z
        for (k, by) in [Float(256), 1, Float(1) / 256].enumerated() {
            px.withUnsafeBufferPointer { vDSP_vfltu8($0.baseAddress! + k, 4, &one, 1, 65_536) }
            z = vDSP.add(multiplication: (a: one, b: by), z)
        }
        return z
    }

    static func tiles(around c: CLLocationCoordinate2D, metres: Double, zoom: Int) -> (x0: Double, y0: Double, size: Double, x: ClosedRange<Int>, y: ClosedRange<Int>) {
        let p = pixel(c, zoom: zoom), half = metres / 2 / metresPerPixel(lat: c.latitude, zoom: zoom), x0 = p.x - half, y0 = p.y - half, size = 2 * half
        return (x0, y0, size, Int(floor(x0 / 256))...Int(floor((x0 + size) / 256)), Int(floor(y0 / 256))...Int(floor((y0 + size) / 256)))
    }
    /// Whether that square is on the phone already.
    static func has(around c: CLLocationCoordinate2D, metres: Double, zoom: Int) -> Bool {
        let t = tiles(around: c, metres: metres, zoom: zoom), f = folder
        return t.x.allSatisfy { x in t.y.allSatisfy { FileManager.default.fileExists(atPath: f.appending(path: "\(zoom)-\(x)-\($0).png").path) || own(zoom, x, $0) != nil } }
    }

    /// A square of real terrain `metres` wide around a place, at most `cells` cells a side.
    static func grid(around c: CLLocationCoordinate2D, metres: Double = 6_000, zoom: Int = 13, cells: Int = 160) async throws -> HeightGrid {
        let mpp = metresPerPixel(lat: c.latitude, zoom: zoom), (x0, y0, size, tx, ty) = tiles(around: c, metres: metres, zoom: zoom)
        var tiles: [String: [Float]] = [:]
        try await withThrowingTaskGroup(of: (String, [Float]).self) { group in
            for x in tx { for y in ty { group.addTask { ("\(x),\(y)", try await tile(z: zoom, x: x, y: y)) } } }
            for try await (k, v) in group { tiles[k] = v }
        }
        let n = min(cells, Int(size)), step = size / Double(n - 1)
        let values = resample(tiles, x0: x0, y0: y0, step: step, count: n)
        return HeightGrid(width: n, height: n, spacing: step * mpp, values: values, originX: x0, originY: y0, step: step, zoom: zoom)
    }

    /// The lowest ground near a person, out of one square some 15 km wide: whoever sends it learns only that much of where
    /// they are. Closer squares are asked for around places alone.
    static func low(near c: CLLocationCoordinate2D) async -> Double? {
        let p = pixel(c, zoom: 11)
        return (try? await tile(z: 11, x: Int(p.x / 256), y: Int(p.y / 256))).map { low(in: $0, at: c, zoom: 11) }
    }
    /// The lowest of the heights within `reach` metres of a point, as far as they are on its own square.
    static func low(in tile: [Float], at c: CLLocationCoordinate2D, zoom: Int, reach: Double = 3_000) -> Double {
        let p = pixel(c, zoom: zoom), r = reach / metresPerPixel(lat: c.latitude, zoom: zoom), x = p.x.truncatingRemainder(dividingBy: 256), y = p.y.truncatingRemainder(dividingBy: 256)
        let across = max(0, Int(x - r))...min(255, Int(x + r)), down = max(0, Int(y - r))...min(255, Int(y + r))
        return Double(down.lazy.map { j in tile[(j * 256 + across.lowerBound)...(j * 256 + across.upperBound)].min()! }.min()!)
    }

    /// The heights of `count` by `count` cells, each between its four nearest pixels, whose heights are at their middles.
    /// Taking the nearest pixel alone doubled some and skipped others, which drew a net over the hills.
    static func resample(_ tiles: [String: [Float]], x0: Double, y0: Double, step: Double, count n: Int) -> [Float] {
        let left = Int(floor(x0 - 0.5)), top = Int(floor(y0 - 0.5)), side = Int(ceil(Double(n - 1) * step)) + 2
        var px = [Float](repeating: .nan, count: side * side)
        for ky in Int(floor(Double(top) / 256))...Int(floor(Double(top + side - 1) / 256)) {
            for kx in Int(floor(Double(left) / 256))...Int(floor(Double(left + side - 1) / 256)) {
                guard let t = tiles["\(kx),\(ky)"] else { continue }
                for y in max(top, ky * 256)..<min(top + side, ky * 256 + 256) {
                    let a = max(left, kx * 256), b = min(left + side, kx * 256 + 256), from = (y - ky * 256) * 256 + a - kx * 256, to = (y - top) * side + a - left
                    if a < b { px.replaceSubrange(to..<(to + b - a), with: t[from..<(from + b - a)]) }
                }
            }
        }
        var out = [Float](repeating: 0, count: n * n)
        // Every tile is there: whole rows at once.
        if !vDSP.sum(px).isNaN {
            let across = (0..<n).map { Float(min(Double(side - 1) - 0.001, x0 + Double($0) * step - 0.5 - Double(left))) }
            var rows: [Int: [Float]] = [:]
            func row(_ y: Int) -> [Float] {
                if let r = rows[y] { return r }
                var r = [Float](repeating: 0, count: n)
                px.withUnsafeBufferPointer { vDSP_vlint($0.baseAddress! + y * side, across, 1, &r, 1, vDSP_Length(n), vDSP_Length(side)) }
                rows = rows.filter { $0.key >= y - 1 }; rows[y] = r
                return r
            }
            for j in 0..<n {
                let fy = y0 + Double(j) * step - 0.5 - Double(top), y = min(side - 2, Int(fy))
                out.replaceSubrange((j * n)..<(j * n + n), with: vDSP.linearInterpolate(row(y), row(y + 1), using: Float(fy - Double(y))))
            }
            return out
        }
        for j in 0..<n {
            let fy = y0 + Double(j) * step - 0.5 - Double(top), y = min(side - 2, Int(fy)), v = Float(fy - Double(y))
            for i in 0..<n {
                let fx = x0 + Double(i) * step - 0.5 - Double(left), x = min(side - 2, Int(fx)), u = Float(fx - Double(x))
                // At the edge of the last tile the outer pixel is missing: use the inner one.
                func at(_ x: Int, _ y: Int) -> Float { px[y * side + x] }
                let a = at(x, y), b = at(x + 1, y), c = at(x, y + 1), d = at(x + 1, y + 1)
                let known = [a, b, c, d].first { !$0.isNaN } ?? 0
                func k(_ z: Float) -> Float { z.isNaN ? known : z }
                out[j * n + i] = (k(a) * (1 - u) + k(b) * u) * (1 - v) + (k(c) * (1 - u) + k(d) * u) * v
            }
        }
        return out
    }

    /// Where the top of the cloud sea sits. Good chance: well below the summit, so the peak rises out of it.
    /// Fair: just under the top. Poor: over the top, so it drowns. Nil when there is no low cloud to draw.
    static func cloudTop(chance: SkyCall.Chance?, low: Double?, ground: Double, summit: Double) -> Double? {
        guard let low, low >= 0.3, summit > ground else { return nil }
        let relief = summit - ground
        switch chance {
        case .good: return ground + relief * 0.55
        case .fair: return ground + relief * 0.82
        default: return summit + max(60, relief * 0.08)
        }
    }
}
