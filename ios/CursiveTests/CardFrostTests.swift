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

    func testInkReadsAndTheColourVaries() throws {
        for name in ["bright", "dark", "near-white"] {
            for (crop, size, top, _) in Self.crops {
                let made = try XCTUnwrap(CardFrost.bake(TestPhotos.made(name), size, textTop: top, scale: 2))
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

    /// The whole height of a wide photo is seen above the words: what is at 70% of it is at 70% of the way to them.
    func testTheWholePhotoIsAboveTheWords() throws {
        let c = try XCTUnwrap(CGContext(data: nil, width: 600, height: 400, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        c.setFillColor(gray: 0, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: 600, height: 400))
        c.setFillColor(gray: 1, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: 600, height: 120))
        let made = try XCTUnwrap(CardFrost.bake(XCTUnwrap(c.makeImage()), CGSize(width: 166, height: 220), textTop: 156, scale: 1)), px = Frost.pixels(made)
        XCTAssertLessThan(Frost.luminance(px[105 * 166 + 83]), 0.1); XCTAssertGreaterThan(Frost.luminance(px[113 * 166 + 83]), 0.9)
    }

    /// The top of the card is the photo as it is.
    func testThePhotoStaysSharpAboveTheRamp() throws {
        let made = try XCTUnwrap(CardFrost.bake(TestPhotos.made("bright"), CGSize(width: 345, height: 337), textTop: 255, scale: 2))
        let px = Frost.pixels(made), row = (0..<made.width).map { Frost.luminance(px[130 * 2 * made.width + $0]) }
        XCTAssertGreaterThan(zip(row, row.dropFirst()).map { abs($0 - $1) }.max()!, 0.1, "the grain is gone above the ramp")
    }

    /// The card as drawn on paper: along both bottom corners nothing is darker than the frost beside it.
    func testNoDarkLineOnTheBottomCorners() async throws {
        try await TestPhotos.with(TestPhotos.made("dark")) { shot in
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
}
