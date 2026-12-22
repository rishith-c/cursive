import XCTest

/// Audit finding 14, docs/pricing.md: opening places, results, Today's gem and saving are free without a limit, and the
/// paywall names only what Pro does today.
@MainActor final class FreeLimitsTests: XCTestCase {
    func testAFourthPlaceOpensAndSavingIsFree() {
        let app = XCUIApplication()
        app.launchArguments = ["-open", "A peak above the clouds", "-osmfixture", "-peaks", "-notpro", "-screen", "results"]
        app.launch()
        let rows = app.buttons.matching(identifier: "resultRow")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 180), "no result rows")
        sleep(2)
        for i in 0..<rows.count {
            rows.element(boundBy: i).tap()
            XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 10), "place \(i + 1) did not open")
            if i == 0 {
                let save = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'bookmark' OR label CONTAINS[c] 'save'")).firstMatch
                XCTAssertTrue(save.exists, "no bookmark")
                save.tap(); sleep(1)
                XCTAssertFalse(app.staticTexts["Cursive Pro"].exists, "saving opened the paywall")
                save.tap()
            }
            app.buttons["Back"].firstMatch.tap()
            XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
        }
        app.terminate()
        app.launchArguments = ["-osmfixture", "-notpro"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Today's gem"].firstMatch.waitForExistence(timeout: 180), "no feed")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'free places left'")).firstMatch.exists)
        app.buttons.matching(NSPredicate(format: "label CONTAINS ' mi'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 10), "Today's gem, a fourth place, did not open")
    }

    func testThePaywallNamesOnlyWhatProDoes() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "pro", "-notpro"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Unlimited plans"].firstMatch.waitForExistence(timeout: 120), "no paywall")
        // The order of docs/brief-v1.md 5B.
        let order = ["Sky alerts for all your places", "Weekend picks", "Unlimited plans", "Every terrain style"].map { app.staticTexts[$0].firstMatch.frame.minY }
        XCTAssertEqual(order, order.sorted(), "not in the brief's order")
        XCTAssertTrue(app.staticTexts["Every terrain style"].firstMatch.exists)
        for gone in ["a day", "Farther", "Search up to", "Every place"] {
            XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", gone)).firstMatch.exists, "the paywall still says '\(gone)'")
        }
    }
}
