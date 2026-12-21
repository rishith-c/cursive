import SwiftUI
import XCTest
@testable import Cursive

/// The photo cards' frost (TOKENS.md "Card frost", A16 option 1), measured on the picture the app draws, for each card
/// size at the normal and at a tall text: ink reads at 4.5:1 on every pixel from the first line of text down, bottom
/// corners included, on a bright, a dark and a near-white photo; the colour under the text is the photo's, not one flat
/// colour; and the clipped corners show no dark line.
@MainActor final class CardFrostTests: XCTestCase {
    static let ink = Frost.luminance(SIMD3(0x0B, 0x0C, 0x0E) / 255)
    /// Card size, the first text line's top, the corner radius.
    static let crops: [(String, CGSize, CGFloat, CGFloat)] = [
        ("discover", CGSize(width: 345, height: 337), 255, 28), ("discover tall text", CGSize(width: 342, height: 520), 130, 28),
        ("tile", CGSize(width: 166, height: 220), 156, 20), ("row", CGSize(width: 345, height: 184), 112, 28)]

    /// A photo-like picture: three hills of different colour side by side under a sky, with fine dark and light grain.
    func photo(_ name: String) -> CGImage {
        let (sky, hills): ([CGFloat], [[CGFloat]]) = switch name {
        case "bright": ([0.98, 0.75, 0.35], [[0.95, 0.55, 0.1], [0.55, 0.8, 0.2], [0.3, 0.6, 0.95]])
        case "dark": ([0.05, 0.07, 0.12], [[0.02, 0.05, 0.02], [0.1, 0.03, 0.02], [0, 0, 0]])
        default: ([1, 1, 1], [[0.97, 0.98, 1], [1, 0.98, 0.95], [0.99, 1, 0.98]])
        }
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 1000), format: format).image { c in
            let fill = { (v: [CGFloat], r: CGRect) in UIColor(red: v[0], green: v[1], blue: v[2], alpha: 1).setFill(); c.fill(r) }
            fill(sky, CGRect(x: 0, y: 0, width: 1200, height: 1000))
            for (i, h) in hills.enumerated() { fill(h, CGRect(x: i * 400, y: 200, width: 400, height: 800)) }
            for x in stride(from: 0, to: 1200, by: 24) { fill(hills[x / 400].map { $0 * 0.6 }, CGRect(x: x, y: 200, width: 6, height: 800)) }
        }.cgImage!
    }

    func testInkReadsAndTheColourVaries() throws {
        for name in ["bright", "dark", "near-white"] {
            for (crop, size, top, _) in Self.crops {
                let made = try XCTUnwrap(CardFrost.bake(photo(name), size, textTop: top, scale: 2))
                XCTAssertEqual([made.width, made.height], [Int(size.width) * 2, Int(size.height) * 2])
                let px = Frost.pixels(made), w = made.width, under = Array(px[(Int(top) * 2 * w)...])
                let worst = under.map(Frost.luminance).min()!, ratio = (worst + 0.05) / (Self.ink + 0.05)
                // Along one line of text, a colour every 20 pt.
                let row = stride(from: 40, to: w - 40, by: 40).map { px[(Int(top) * 2 + 30) * w + $0] }
                let spread = row.flatMap { a in row.map { OKLab.distance(a, $0) } }.max()!
                print("card \(name), \(crop): ink \(String(format: "%.1f", ratio)):1 at worst, colour spread \(String(format: "%.3f", spread))")
                XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(name), \(crop)")
                if name != "near-white" { XCTAssertGreaterThan(spread, 0.02, "\(name), \(crop): one flat colour under the text") }
            }
        }
    }

    /// The top of the card is the photo as it is.
    func testThePhotoStaysSharpAboveTheRamp() throws {
        let made = try XCTUnwrap(CardFrost.bake(photo("bright"), CGSize(width: 345, height: 337), textTop: 255, scale: 2))
        let px = Frost.pixels(made), row = (0..<made.width).map { Frost.luminance(px[130 * 2 * made.width + $0]) }
        XCTAssertGreaterThan(zip(row, row.dropFirst()).map { abs($0 - $1) }.max()!, 0.1, "the grain is gone above the ramp")
    }

    /// The card as drawn on paper: along both bottom corners nothing is darker than the frost beside it.
    func testNoDarkLineOnTheBottomCorners() async throws {
        try FileManager.default.createDirectory(at: Photos.folder, withIntermediateDirectories: true)
        let url = Photos.folder.appending(path: "cardfrost-test.jpg")
        try UIImage(cgImage: photo("dark")).jpegData(compressionQuality: 0.95)!.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let shot = Shot(file: url.lastPathComponent, source: .commons, colours: [], quality: 1)
        for (crop, size, top, radius) in Self.crops {
            let loaded = await CardFrost.load(shot, .init(file: shot.file, size: size, textTop: top, scale: 2)); XCTAssertNotNil(loaded)
            let r = ImageRenderer(content: CardPhoto(shot: shot, textTop: top).frame(width: size.width, height: size.height)
                .clipShape(.rect(cornerRadius: radius)).padding(10).background(Kit.paper).environment(\.displayScale, 2))
            r.scale = 2
            let cg = try XCTUnwrap(r.cgImage), px = Frost.pixels(cg), w = cg.width, h = cg.height, side = Int(radius + 14) * 2
            for (corner, xs) in [("left", 0..<side), ("right", w - side..<w)] {
                let l = (h - side..<h).flatMap { y in xs.map { Frost.luminance(px[y * w + $0]) } }.min()!
                XCTAssertGreaterThan((l + 0.05) / (Self.ink + 0.05), 4.5, "\(crop), \(corner): a dark line on the corner")
            }
        }
    }
}
