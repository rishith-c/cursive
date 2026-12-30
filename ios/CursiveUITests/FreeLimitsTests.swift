import XCTest

/// Once inside, opening places, results, a morning on Home and saving never ask for money (audit finding 14), and nothing
/// counts what is left. There is no free version any more: someone who has not paid never gets inside.
@MainActor final class FreeLimitsTests: XCTestCase {
    private let places = ["-doorless", "-noaccount", "-osmfixture", "-peaks", "-skyfixture", "good", "-notpro"]
    override func setUp() async throws { continueAfterFailure = false }

    /// The place is open, and no price came in its way.
    private func opened(_ app: XCUIApplication, _ what: String) {
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 10), "\(what) did not open")
        XCTAssertFalse(app.staticTexts["prices"].exists, "\(what) asks for money")
    }

    func testAFourthPlaceOpensAndSavingIsFree() {
        let app = Trip.open(places + ["-open", "A peak above the clouds", "-screen", "results"]), rows = app.buttons.matching(identifier: "resultRow")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 30), "no result rows")
        XCTAssertTrue(rows.element(boundBy: 3).waitForExistence(timeout: 10), "no fourth place to open")
        for i in 0..<4 {
            let row = rows.element(boundBy: i)
            for _ in 0..<4 where !row.isHittable { app.swipeUp(velocity: .slow) }
            row.tap(); opened(app, "place \(i + 1)")
            if i == 0 {
                // Whichever way it stood before, one tap changes it and the next puts it back.
                let was = app.buttons["Saved"].firstMatch.exists, save = app.buttons[was ? "Saved" : "Save"].firstMatch, done = app.buttons[was ? "Save" : "Saved"].firstMatch
                XCTAssertTrue(save.exists, "no bookmark"); save.tap()
                XCTAssertTrue(done.waitForExistence(timeout: 5), "it is not saved"); XCTAssertFalse(app.staticTexts["prices"].exists, "saving opened the prices")
                done.tap(); XCTAssertTrue(save.waitForExistence(timeout: 5))
            }
            app.buttons["Back"].firstMatch.tap(); XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10), "Back does not lead to the results")
        }
    }

    func testAMorningOpensAndNothingIsCounted() {
        let app = Trip.open(places + ["-mornings", "near"]), morning = app.buttons["morning"].firstMatch
        XCTAssertTrue(morning.waitForExistence(timeout: 30), "no morning on Home")
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'free' OR label CONTAINS[c] 'trial'")).firstMatch.exists, "something is counted or promised for free")
        morning.tap(); opened(app, "the morning")
    }

    /// The free plan a week went with the free version: who was here before and has not paid starts at the prices, with none of
    /// the first screens before them, nothing of the app on them and no way round.
    func testNothingIsOpenUnpaid() {
        // The first visit: from then on the phone keeps the places near, and by them it is known who was here before.
        let before = Trip.open(places); OutingTests.allowLocation(1)
        XCTAssertTrue(before.staticTexts["Nearby"].firstMatch.waitForExistence(timeout: 30), "no places on Home"); before.terminate()
        let app = Trip.open(places + ["-paywall"]), prices = app.staticTexts["prices"].firstMatch
        XCTAssertTrue(prices.waitForExistence(timeout: 30), "it does not start at the prices"); moment(3); picture("unpaid")
        XCTAssertTrue(prices.exists, "the prices did not stay")
        for id in ["firstRun.promise", "tabBar", "startWorkout", "search", "morning", "nearby", "Plan it", "notNow", "Back", "Skip"] { XCTAssertFalse(app.descendants(matching: .any)[id].firstMatch.exists, "\(id) is there unpaid") }
    }
}
