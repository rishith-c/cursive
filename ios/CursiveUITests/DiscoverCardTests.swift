import XCTest

/// Home's leftovers (look check, 2026-12-20): a place's card said its distance twice, and the words of the bar that are not
/// chosen were a pale grey. A card says how far it is once, the large morning says its name once, and the bar's quiet words are
/// a dark grey (#4B534B, 7.5:1 as drawn), never paler than 6:1.
@MainActor final class DiscoverCardTests: XCTestCase {
    func testDistanceOnceAndInkWords() {
        let app = XCUIApplication(); app.launchArguments = FloatingBarTests.home; app.launch()
        let morning = app.buttons["morning"].firstMatch
        XCTAssertTrue(morning.waitForExistence(timeout: 30), "no morning on Home")
        let name = morning.label.components(separatedBy: ", ")[0]
        XCTAssertEqual(morning.label.components(separatedBy: name).count, 2, "the name is said twice: \(morning.label)")
        let d = Drawn(app, "the bar on Home", in: self)
        for name in ["Plans", "You"] {
            let f = app.buttons[name].firstMatch.frame, ratio = FloatingBarTests.contrast(d.cg, CGRect(x: f.midX - 20, y: f.maxY - 22, width: 40, height: 14), d.k)
            XCTAssertGreaterThanOrEqual(ratio, 6, "\(name) is pale: \(ratio):1")
        }
        let card = app.buttons["nearby"].firstMatch
        for _ in 0..<6 where !card.exists { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(card.waitForExistence(timeout: 10), "no place under Nearby")
        picture("a place nearby")
        for label in app.buttons.matching(identifier: "nearby").allElementsBoundByIndex.map(\.label) {
            XCTAssertLessThanOrEqual(label.matches(of: /[0-9.,]+ (mi|km|ft|m)\b/).count, 1, "the distance is said more than once: \(label)")
        }
    }
}
