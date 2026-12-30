import XCTest

/// The prices open from inside the app (`-screen pro`, normal text): an old problem line is gone as they open, nothing
/// ever says "Loading" or shows a dash as a price, and within 10 s the button has an answer. With no products it is a
/// retry beside a plain line, and no price or saving is named that the App Store did not give. Nothing is ever free first,
/// and the old name of the membership, "Pro", is gone.
@MainActor final class PaywallTests: XCTestCase {
    private static func has(_ s: String, _ e: any XCUIElementSnapshot) -> Bool { e.identifier == s || e.label == s || e.children.contains { has(s, $0) } }

    func testLoadsOrSaysSo() {
        let app = XCUIApplication()
        app.launchArguments = ["-doorless", "-noaccount", "-osmfixture", "-peaks", "-skyfixture", "good", "-screen", "pro", "-notpro"]
        app.launch()
        XCTAssertTrue(app.staticTexts["prices"].firstMatch.waitForExistence(timeout: 30), "no prices")
        // Of one moment: an answer may come at once, but no problem is told while the prices are still being fetched.
        if let now = try? app.snapshot(), Self.has("Getting the prices", now) { XCTAssertFalse(Self.has("storeProblem", now), "a problem line is showing as the page opens") }
        let main = app.descendants(matching: .any)["actionMain"].firstMatch
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline && main.label == "Getting the prices" {
            XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Loading' OR label == '—'")).firstMatch.exists, "a dash or Loading while the prices are fetched")
            moment(0.25)
        }
        picture("prices after 10 s")
        XCTAssertNotEqual(main.label, "Getting the prices", "no answer after 10 s")
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'plan.'")).allElementsBoundByIndex
        XCTAssertEqual(rows.map(\.identifier), ["plan.monthly", "plan.yearly", "plan.lifetime"], "not the three plans in their order")
        if rows.contains(where: { $0.label.contains("$") }) {
            XCTAssertEqual(main.label, "Get Cursive for life")
            for r in rows { XCTAssertTrue(r.label.contains("$"), "a plan with no price: \(r.label)") }
        } else {
            XCTAssertEqual(main.label, "Try again")
            XCTAssertTrue(app.staticTexts["storeProblem"].exists, "no line saying the prices did not load")
            XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '% off' OR label CONTAINS 'percent off'")).firstMatch.exists, "a saving is named with no product loaded")
        }
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'free' OR label CONTAINS[c] 'trial'")).firstMatch.exists, "something is promised for free")
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES %@", "(?s).*\\bPro\\b.*")).firstMatch.exists, "the membership is called Pro")
        // 16 apart where the page is tight, and a frame is rounded to the pixel.
        for r in rows { XCTAssertLessThanOrEqual(r.frame.maxY, main.frame.minY - 15.5, "\(r.label) ends at \(r.frame.maxY), the button starts at \(main.frame.minY)") }
    }
}
