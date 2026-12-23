import XCTest

/// Audit findings 3 and 16 on the paywall (`-screen pro`, default text).
/// 3: at rest both prices stand in the foot, at least 16 pt above the button.
/// 16: an old problem line is gone when the sheet opens; nothing ever says "Loading" or shows a dash as a price; within 10 s the main button has
/// an answer, and with no products it is a retry beside a plain line; the trial is named only from a loaded product.
@MainActor final class PaywallTests: XCTestCase {
    func testLoadsOrSaysSoAndTilesClearTheBar() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "pro", "-notpro"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Cursive Pro"].firstMatch.waitForExistence(timeout: 120), "no paywall")
        XCTAssertFalse(app.staticTexts["storeProblem"].exists, "a problem line is showing as the sheet opens")
        let main = app.buttons["actionMain"].firstMatch
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline && main.label == "Getting the prices" {
            XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Loading' OR label == '—'")).firstMatch.exists, "a dash or Loading while the prices are fetched")
            usleep(250_000)
        }
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "paywall after 10 s"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertNotEqual(main.label, "Getting the prices", "no answer after 10 s")
        let loaded = app.staticTexts["$4.99 / month"].exists
        if loaded {
            XCTAssertTrue(["Start 7 days free", "Subscribe"].contains(main.label), "main button '\(main.label)'")
        } else {
            XCTAssertEqual(main.label, "Try again")
            XCTAssertTrue(app.staticTexts["storeProblem"].exists, "no line saying the prices did not load")
            XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'days free'")).firstMatch.exists, "the trial is named with no product loaded")
        }
        for name in ["Yearly", "Monthly"] {
            let tile = app.buttons.containing(.staticText, identifier: name).firstMatch
            XCTAssertTrue(tile.exists, "no \(name) row")
            XCTAssertLessThanOrEqual(tile.frame.maxY, main.frame.minY - 16, "\(name) ends at \(tile.frame.maxY), the button starts at \(main.frame.minY)")
        }
    }
}
