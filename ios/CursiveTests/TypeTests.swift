import XCTest
import SwiftUI
import UIKit
import CoreText
@testable import Cursive

/// The weights in the type tokens are drawn, not only requested: SwiftUI's rendering of a title carries the ink of
/// the font forced to that weight on its wght axis, and clearly more than Regular (Astra's TOKENS.md).
@MainActor final class TypeTests: XCTestCase {
    /// Total ink (sum of darkness, 0…1 per pixel) of black text on white.
    private func ink(_ cg: CGImage) -> Double {
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(UIColor.white.cgColor); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return stride(from: 0, to: px.count, by: 4).reduce(0.0) { $0 + (1 - Double(px[$1 + 1]) / 255) }
    }

    /// The text drawn by CoreText from the font forced to `weight` on its wght axis, at 3x.
    private func forced(_ text: String, _ family: String, _ size: CGFloat, _ weight: Double) -> CGImage {
        let font = Kit.uiFont(family, size, weight) as CTFont
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor.black]))
        let k: CGFloat = 3, b = CTLineGetBoundsWithOptions(line, [])
        let w = Int((b.width + 8) * k), h = Int((size * 2) * k)
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(UIColor.white.cgColor); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.scaleBy(x: k, y: k); ctx.textPosition = CGPoint(x: 4, y: size * 0.6)
        CTLineDraw(line, ctx)
        return ctx.makeImage()!
    }

    /// The text as SwiftUI draws it on screen, with the token's font.
    private func drawn(_ text: some View) -> CGImage {
        let r = ImageRenderer(content: text.foregroundStyle(.black).padding(4).background(.white).environment(\.dynamicTypeSize, .large))
        r.scale = 3
        return r.cgImage!
    }

    func testTitlesAreDrawnAtTheirWeights() {
        // As the screens set them: the section title, and a card title (kitTitle at the card's size).
        let cases: [(String, AnyView, String, CGFloat, Double)] = [
            ("Today’s gem", AnyView(Text("Today’s gem").kitType(.heading)), "Manrope", 24, 650),
            ("Corona Heights Summit", AnyView(Text("Corona Heights Summit").kitTitle(26)), "Manrope", 24, 700),
            ("Saved", AnyView(Text("Saved").kitTitle(34)), "Manrope", 34, 700),
        ]
        for (s, text, family, size, weight) in cases {
            let regular = ink(forced(s, family, size, 400)), heavy = ink(forced(s, family, size, weight)), screen = ink(drawn(text))
            print("type \(s): drawn \(Int(screen)), forced \(Int(weight)) \(Int(heavy)), forced 400 \(Int(regular))")
            XCTAssertGreaterThan(heavy / regular, 1.15, "\(s): \(Int(weight)) and 400 barely differ, the test cannot tell them apart")
            XCTAssertEqual(screen / heavy, 1, accuracy: 0.05, "\(s) is drawn at \(screen / heavy) of the ink of \(Int(weight))")
        }
    }

    func testScaledFontsKeepTheirWeight() {
        for (family, weight, style) in [("Manrope", 650.0, UIFont.TextStyle.title2), ("Inter", 500.0, .subheadline), ("Inter", 400.0, .body)] {
            let scaled = UIFontMetrics(forTextStyle: style).scaledFont(for: Kit.uiFont(family, 17, weight))
            let v = (CTFontCopyVariation(scaled as CTFont) as? [NSNumber: NSNumber])?[NSNumber(value: 0x77676874)]?.doubleValue ?? 400
            print("type \(family) \(weight): \(scaled.fontName) wght \(v)")
            XCTAssertEqual(v, weight, accuracy: 1, "\(family) \(weight) renders as \(scaled.fontName)")
        }
    }

    /// In TypeTests: Bold Text in Settings makes our own fonts bolder too.
    @MainActor func testBoldTextIsHeard() {
    let before = Kit.bolder; defer { Kit.bolder = before }
    Kit.bolder = 0; let normal = ink(drawn(Text("Weather in the morning").font(Kit.style(.text))))
    Kit.bolder = 150; let bold = ink(drawn(Text("Weather in the morning").font(Kit.style(.text))))
    XCTAssertGreaterThan(bold / normal, 1.08)
    }
}
