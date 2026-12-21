import XCTest
import UIKit
@testable import Cursive

/// The weights asked for reach the variable fonts after Dynamic Type scaling (Manrope SemiBold titles, Inter Medium labels).
final class TypeTests: XCTestCase {
    func testScaledFontsKeepTheirWeight() {
        for (family, weight, style) in [("Manrope", 600.0, UIFont.TextStyle.title2), ("Inter", 500.0, .subheadline), ("Inter", 400.0, .body)] {
            let scaled = UIFontMetrics(forTextStyle: style).scaledFont(for: Kit.uiFont(family, 17, weight))
            let v = (CTFontCopyVariation(scaled as CTFont) as? [NSNumber: NSNumber])?[NSNumber(value: 0x77676874)]?.doubleValue ?? 400
            print("type \(family) \(weight): \(scaled.fontName) wght \(v)")
            XCTAssertEqual(v, weight, accuracy: 1, "\(family) \(weight) renders as \(scaled.fontName)")
        }
    }
}
