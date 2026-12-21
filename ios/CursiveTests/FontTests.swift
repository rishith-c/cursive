import UIKit
import XCTest
@testable import Cursive

/// The bundled variable fonts load, and the weight axis really changes the drawn weight.
final class FontTests: XCTestCase {
    func width(_ family: String, _ weight: CGFloat) -> CGFloat {
        let font = Kit.uiFont(family, 30, weight)
        return ("East Peak" as NSString).size(withAttributes: [.font: font]).width
    }

    func testFontsAreBundledAndWeighted() {
        for family in ["Manrope", "Inter"] {
            XCTAssertTrue(UIFont.familyNames.contains(family), "\(family) is not registered: \(UIFont.familyNames.filter { $0.hasPrefix("M") || $0.hasPrefix("I") })")
            let font = Kit.uiFont(family, 30, 700)
            XCTAssertEqual(font.familyName, family)
            XCTAssertGreaterThan(width(family, 800), width(family, 200) + 4, "\(family): weight axis has no effect")
        }
    }
}
