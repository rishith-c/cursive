import SwiftUI
import UIKit
import XCTest
@testable import Cursive

/// A limit on the text size (`.dynamicTypeSize(...)`) really stops our fonts growing, whatever the phone is set to, and
/// a label in the filled button is never cut by it.
@MainActor final class TypeLimitTests: XCTestCase {
    private func size(_ v: some View, _ type: DynamicTypeSize, width: CGFloat = 2000) -> CGSize {
        UIHostingController(rootView: v.dynamicTypeSize(type)).sizeThatFits(in: CGSize(width: width, height: 4000))
    }

    func testLimitedTextStopsGrowing() {
        for t in TextStyle.allCases {
            let free = Text("Mountain").kitType(t), limited = Text("Mountain").kitType(t).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            let normal = size(free, .large), top = size(free, .xxxLarge), largest = size(free, .accessibility5), held = size(limited, .accessibility5)
            print("LIMIT \(t) large \(normal) xxxL \(top) ax5 \(largest) held \(held)")
            XCTAssertGreaterThan(top.width, normal.width + 2, "\(t) does not grow")
            XCTAssertGreaterThan(largest.width, top.width + 2, "\(t) does not grow at the accessibility sizes")
            XCTAssertEqual(held.width, top.width, accuracy: 0.5, "\(t) grows past its limit")
            XCTAssertEqual(held.height, top.height, accuracy: 0.5, "\(t) grows past its limit")
            XCTAssertEqual(size(limited, .large).width, normal.width, accuracy: 0.5, "\(t): the limit changes the normal size")
        }
    }

    /// The fonts themselves are as before: the same face, weight, size and growth as UIKit's own scaling of them.
    func testFontsKeepTheirFaceWeightAndGrowth() {
        let sizes: [(DynamicTypeSize, UIContentSizeCategory)] = [(.large, .large), (.xxxLarge, .extraExtraExtraLarge), (.accessibility2, .accessibilityLarge), (.accessibility5, .accessibilityExtraExtraExtraLarge)]
        let uikit: [TextStyle: UIFont.TextStyle] = [.hero: .largeTitle, .title: .largeTitle, .heading: .title2, .text: .body, .secondary: .subheadline, .fine: .footnote]
        for t in TextStyle.allCases { for w in [t.weight, 500, 700] { for (d, c) in sizes {
            let scaled = UIFontMetrics(forTextStyle: uikit[t]!).scaledFont(for: Kit.uiFont(t.family, t.size, w), compatibleWith: UITraitCollection(preferredContentSizeCategory: c))
            let ours = size(Text("Handgloves on a mountain").font(Kit.style(t, w)), d), theirs = size(Text("Handgloves on a mountain").font(Font(scaled)), .large)
            print("FACE \(t) \(w) \(d) ours \(ours) theirs \(theirs) \(scaled.pointSize)")
            XCTAssertEqual(ours.width, theirs.width, accuracy: theirs.width * 0.02, "\(t) \(w) at \(d)")
            XCTAssertEqual(ours.height, theirs.height, accuracy: 2, "\(t) \(w) at \(d)")
        } } }
    }

    func testFilledButtonHoldsItsLabel() {
        let button = KitButton(text: "View history", action: {})
        XCTAssertEqual(size(button, .large, width: 345).height, Pill.height, accuracy: 0.01)
        XCTAssertEqual(size(button, .xxxLarge, width: 345).height, Pill.height, accuracy: 0.01)
        for type in [DynamicTypeSize.accessibility2, .accessibility5] {
            let word = size(Text("View history").font(Kit.inter(17, 550)).lineLimit(1), type).height, pill = size(button, type, width: 345).height
            print("PILL \(type) word \(word) pill \(pill)")
            XCTAssertGreaterThanOrEqual(pill, word + 16, "the words are taller than the button at \(type)")
        }
    }
}
