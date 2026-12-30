import XCTest

/// A second code for signing in, offered once to whoever has just come in: a calm page over the app, turned on right there or
/// put off with one tap. With the invented people of `-social` (no server); who is asked, and when, is in `SocialTests`.
@MainActor final class ProtectUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }
    private func open(_ more: [String]) -> XCUIApplication {
        let app = Trip.open(FloatingBarTests.home + ["-social", "-protect"] + more)
        XCTAssertTrue(title(app).waitForExistence(timeout: 30), "it is not offered"); moment(); return app
    }
    private func title(_ app: XCUIApplication) -> XCUIElement { app.staticTexts["Protect your account"].firstMatch }
    private func bar(_ app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)["tabBar"].firstMatch }

    /// Never forced: Not now is a whole target beside Turn on, and leads to the app.
    func testNotNow() {
        let app = open([]), no = app.buttons["Not now"].firstMatch, yes = app.buttons["Turn on"].firstMatch; picture("protect")
        XCTAssertFalse(bar(app).exists, "the app can be read behind it")
        for b in [no, yes] { XCTAssertTrue(b.isHittable, "\(b.label) cannot be tapped"); XCTAssertGreaterThanOrEqual(b.frame.height, 43.9, b.label) }
        no.tap(); XCTAssertTrue(title(app).waitForNonExistence(timeout: 5), "Not now does not close it")
        XCTAssertTrue(bar(app).waitForExistence(timeout: 5) && Trip.until(bar(app), "isHittable == true"), "the app is not there after Not now")
    }
    /// The same two steps as in Account and security, then the app.
    func testTurnOn() {
        let app = open(["-yesface"]); app.buttons["Turn on"].firstMatch.tap()
        let add = app.buttons["Add to Passwords"].firstMatch; XCTAssertTrue(add.waitForExistence(timeout: 5), "it does not lead to the second step"); XCTAssertTrue(Trip.until(add, "isHittable == true"))
        // Back is a way out of it too: nothing is on, and nothing was answered.
        app.buttons["Back"].firstMatch.tap(); XCTAssertTrue(Trip.until(title(app), "isHittable == true")); app.buttons["Turn on"].firstMatch.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5) && Trip.until(add, "isHittable == true")); add.tap()
        let code = app.textFields["Code"].firstMatch; XCTAssertTrue(code.waitForExistence(timeout: 5)); code.tap(); code.typeText("654321")
        XCTAssertTrue(bar(app).waitForExistence(timeout: 5), "turned on, and the app does not open"); XCTAssertFalse(title(app).exists); picture("protected")
    }
    /// Whoever holds an unlocked phone that is not theirs cannot lock its owner out with it.
    func testNobodyElseTurnsItOn() {
        let app = open(["-noface"]); app.buttons["Turn on"].firstMatch.tap(); moment(2)
        XCTAssertFalse(app.buttons["Add to Passwords"].exists, "on without a face or a passcode"); XCTAssertTrue(title(app).exists && app.buttons["Not now"].firstMatch.isHittable)
    }
    /// An outing that waits to be saved comes first: the page lies over nothing of it, and has its turn after that.
    func testAfterAnUnfinishedOuting() {
        var app = Trip.open(["-noaccount", "-outing", "live", "-real"])
        XCTAssertTrue(app.buttons["Pause"].firstMatch.waitForExistence(timeout: 20), "nothing is recorded"); app.terminate()
        app = Trip.open(Trip.places + ["-pro", "-health", "connected", "-social", "-protect"])
        let alert = app.alerts["Unfinished outing"].firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30), "the outing was lost"); XCTAssertFalse(title(app).exists, "it lies over the outing")
        alert.buttons["Save"].tap(); XCTAssertTrue(title(app).waitForExistence(timeout: 20), "it does not come once the outing is saved")
    }
}
