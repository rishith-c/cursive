import SwiftUI
import XCTest
@testable import Cursive

/// The photo header (A21, `HeaderPhoto`), measured on the picture the app draws, on made-up photos at the extremes and
/// on the photos in the app, so it always runs: the title reads at 4.5:1 on every pixel behind it at every text size,
/// at least 137 pt of the photo above it is sharp, and the foot is paper, with no line on the way there.
@MainActor final class GlassTests: XCTestCase {
    static let ink = Frost.luminance(SIMD3(0x0B, 0x0C, 0x0E) / 255), muted = Frost.luminance(SIMD3(0x68, 0x6E, 0x65) / 255)
    static func contrast(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }

    /// Header as drawn at 393, page width, height of the title block: one line, two lines, the largest text size.
    static let headers: [(String, CGFloat, CGFloat, CGFloat)] = [("place", 376, 390, 72), ("place, large phone", 376, 440, 72), ("builder, two lines", 300, 390, 118), ("ticket", 288, 390, 72), ("largest text", 288, 390, 420)]

    func testTheTitleReadsAndTheFootIsPaper() async throws {
        let paper = Frost.luminance(Frost.paper)
        XCTAssertGreaterThanOrEqual(Self.contrast(Self.muted, paper), 4.5, "muted text on paper")
        for (name, photo) in try TestPhotos.all() {
            try await TestPhotos.with(photo) { shot in
                for (header, drawn, width, text) in Self.headers {
                    let height = HeaderMath.height(drawn: drawn, width: width, text: text), top = HeaderMath.frosted(height: height, text: text)
                    XCTAssertGreaterThanOrEqual(top - CardFrost.large, 137, "\(header): too little sharp photo")
                    let made = await CardFrost.load(shot, .init(file: shot.file, size: CGSize(width: width, height: height), textTop: top.rounded(.down), scale: 1))
                    XCTAssertNotNil(made)
                    let r = ImageRenderer(content: HeaderPhoto(shot: shot, textTop: top).frame(width: width, height: height).environment(\.displayScale, 1))
                    r.scale = 1
                    let cg = try XCTUnwrap(r.cgImage), w = cg.width, px = Frost.pixels(cg)
                    let rows = (0..<cg.height).map { y in px[(y * w)..<((y + 1) * w)].map(Frost.luminance) }
                    let worst = Self.contrast(rows[Int(top + HeaderMath.lead)...].joined().min()!, Self.ink)
                    // One point to the next, down a column, from the first full frost to the foot.
                    let step = (Int(top)..<cg.height - 1).flatMap { y in stride(from: 4, to: w, by: 16).map { abs(rows[y][$0] - rows[y + 1][$0]) } }.max()!
                    let foot = rows.last!.map { abs($0 - paper) }.max()!
                    print("header \(name), \(header): ink \(String(format: "%.1f", worst)):1 at worst, largest step \(String(format: "%.3f", step)), foot off paper \(String(format: "%.3f", foot))")
                    XCTAssertGreaterThanOrEqual(worst, 4.5, "\(name), \(header)")
                    XCTAssertLessThanOrEqual(step, 0.03, "\(name), \(header): a line under the title")
                    XCTAssertLessThanOrEqual(foot, 0.03, "\(name), \(header): the photo ends in a line")
                    // (At the largest text that row is in the made-up photo's plain sky.)
                    if name == "bright", header != "largest text" {
                        let sharp = rows[Int(top) - 114]
                        XCTAssertGreaterThan(zip(sharp, sharp.dropFirst()).map { abs($0 - $1) }.max()!, 0.1, "\(header): the photo is not sharp above the frost")
                    }
                }
            }
        }
    }

    /// The heights of the sheet at 393, wider in proportion, and taller as soon as the title needs it.
    func testTheHeaderGrowsWithItsText() {
        XCTAssertEqual(HeaderMath.height(drawn: 288, width: 393, text: 68), 288)
        XCTAssertEqual(HeaderMath.height(drawn: 376, width: 440, text: 68), 421)
        XCTAssertEqual(HeaderMath.height(drawn: 288, width: 393, text: 300), 138 + 56 + 6 + 300 + 12)
    }
}
