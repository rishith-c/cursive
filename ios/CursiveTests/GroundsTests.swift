import SwiftUI
import XCTest
@testable import Cursive

/// Every look can be read: white words on the dark ones, near-black ones on the light. And each has its icon and its pictures.
@MainActor final class GroundsTests: XCTestCase {
    private struct Shade { var r: Double, g: Double, b: Double }
    private func shade(_ hex: String) -> Shade {
        let v = Int(hex, radix: 16) ?? 0
        return Shade(r: Double(v >> 16) / 255, g: Double(v >> 8 & 255) / 255, b: Double(v & 255) / 255)
    }
    private func shade(_ c: Color) -> Shade { let c = c.resolve(in: EnvironmentValues()); return Shade(r: Double(c.red), g: Double(c.green), b: Double(c.blue)) }
    private func mix(_ a: Shade, over b: Shade, _ part: Double) -> Shade { Shade(r: a.r * part + b.r * (1 - part), g: a.g * part + b.g * (1 - part), b: a.b * part + b.b * (1 - part)) }
    private func light(_ s: Shade) -> Double {
        func line(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * line(s.r) + 0.7152 * line(s.g) + 0.0722 * line(s.b)
    }
    private func ratio(_ a: Shade, _ b: Shade) -> Double { let (x, y) = (light(a), light(b)); return (max(x, y) + 0.05) / (min(x, y) + 0.05) }
    private let white = Shade(r: 1, g: 1, b: 1)
    private var ink: Shade { shade(Kit.ink) }

    /// First words 4.5 to 1 and more, second ones too, wherever they may stand.
    func testWordsAreReadOnEveryLook() {
        for theme in Theme.allCases where theme != .sky {
            let rows = theme.painted.0.split(separator: " ").map(Theme.each)
            XCTAssertEqual(rows.count, 10, theme.id); XCTAssertTrue(rows.allSatisfy { $0.count == Theme.Light.across && $0.allSatisfy { $0.count == 6 && Int($0, radix: 16) != nil } }, theme.id)
            let words = theme.dark ? white : ink
            for (i, row) in rows.enumerated() where !theme.dark || i < Theme.Light.held {
                for ground in row.map(shade) {
                    XCTAssertGreaterThan(ratio(words, ground), 5.5, "\(theme.id), row \(i)")
                    XCTAssertGreaterThan(ratio(mix(words, over: ground, 0.86), ground), 4.5, "second words on \(theme.id), row \(i)")
                }
            }
        }
    }
    /// Its two own colours: one under white words, one under near-black marks.
    func testItsColours() {
        for theme in Theme.allCases {
            XCTAssertGreaterThan(ratio(white, shade(theme.deep)), 4.5, theme.id)
            XCTAssertGreaterThan(ratio(ink, shade(theme.main)), 6, theme.id)
        }
        XCTAssertEqual(ratio(shade(Theme.sky.deep), shade(Kit.accent)), 1, accuracy: 0.001, "the app as it comes keeps its blue")
    }
    /// The app knows an icon for each look and none besides, and has the small and the large picture of it.
    func testEveryLookHasItsIconAndItsPictures() {
        let icons = (Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any])?["CFBundleAlternateIcons"] as? [String: Any] ?? [:]
        XCTAssertEqual(Set(icons.keys), Set(Theme.allCases.compactMap(\.icon)))
        for theme in Theme.allCases { XCTAssertNotNil(UIImage(named: "Look-\(theme.id)"), theme.id); XCTAssertNotNil(UIImage(named: "Look-\(theme.id)-large"), theme.id) }
    }
}

/// What holding the app's icon offers.
@MainActor final class QuickActionTests: XCTestCase {
    override func tearDown() async throws { QuickAction.pressed = nil; QuickAction.asked = nil }

    func testWhatTheIconOffers() {
        let items = QuickAction.items
        XCTAssertEqual(items.map(\.type), ["search", "workout", "mornings", "icon"], "four, as many as iOS shows")
        XCTAssertTrue(items.allSatisfy { !$0.localizedTitle.isEmpty })
        for what in QuickAction.allCases { XCTAssertNotNil(UIImage(systemName: what.sign), what.sign) }
    }
    func testATap() {
        XCTAssertTrue(QuickAction.press(QuickAction.items[3])); XCTAssertEqual(QuickAction.pressed, .icon)
        QuickAction.pressed = nil
        // The app was opened by its icon, or by an action of another copy of it.
        XCTAssertFalse(QuickAction.press(nil)); XCTAssertFalse(QuickAction.press(UIApplicationShortcutItem(type: "voice", localizedTitle: "Voice")))
        XCTAssertNil(QuickAction.pressed)
    }
    /// A page takes only what is its own, and once.
    func testAPageTakesWhatIsItsOwn() {
        QuickAction.asked = .search
        XCTAssertFalse(QuickAction.takes(.mornings)); XCTAssertTrue(QuickAction.takes(.search)); XCTAssertFalse(QuickAction.takes(.search)); XCTAssertNil(QuickAction.asked)
    }
}
