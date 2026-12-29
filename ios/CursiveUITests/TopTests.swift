import XCTest

/// The top of a page that has a photo shows that photo, never a plain wash of colour (docs/gems.md, "Top colour comes from a
/// photo chosen for the moment"). From Home to the ticket by taps, so the one photo, from the app itself, goes all the way. Under
/// the round buttons and above the words, clear of both sides, a photo changes along each row, a wash only from top to bottom: the
/// usual spread along a row is at least 6 of 255 (the sky alone measured 0 to 2.5; a photo 13 to 19). Nothing of the page
/// stands under the clock.
@MainActor final class TopTests: XCTestCase {
    func testPlaceBuilderAndTicket() {
        continueAfterFailure = false
        let app = XCUIApplication(); app.launchArguments = FloatingBarTests.home; app.launch()
        let morning = app.buttons["morning"].firstMatch
        XCTAssertTrue(morning.waitForExistence(timeout: 30), "no morning on Home")
        look(app, "Home", above: morning); morning.tap()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 10), "the place did not open")
        look(app, "the place", above: app.staticTexts["East Peak"].firstMatch); app.buttons["Plan it"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Make plan"].firstMatch.waitForExistence(timeout: 10), "the plan did not open")
        look(app, "the plan", above: app.staticTexts["East Peak"].firstMatch); app.buttons["Make plan"].firstMatch.tap()
        let ticket = app.staticTexts["ticketName"].firstMatch
        XCTAssertTrue(ticket.waitForExistence(timeout: 20), "no ticket")
        look(app, "the ticket", above: ticket)
    }

    private func look(_ app: XCUIApplication, _ page: String, above words: XCUIElement) {
        XCTAssertTrue(words.waitForExistence(timeout: 5), "\(page): no words")
        let screen = app.windows.firstMatch.frame
        func detail() -> Double { Drawn(app, page, in: self).varies(CGRect(x: 80, y: 122, width: screen.width - 160, height: max(20, words.frame.minY - 134))) }
        // The page may still be sliding in, or its photo fading up.
        var best = detail()
        for _ in 0..<4 where best < 6 { moment(); best = detail() }
        XCTAssertGreaterThanOrEqual(best, 6, "\(page): the top is a plain wash, no photo in it")
        for e in [words, app.buttons["Back"].firstMatch, app.buttons["search"].firstMatch] where e.exists { XCTAssertGreaterThanOrEqual(e.frame.minY, 54, "\(page): '\(e.label)' is under the clock") }
    }
}
