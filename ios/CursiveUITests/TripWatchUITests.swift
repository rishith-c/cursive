import XCTest

/// The plan's page once its forecast has turned bad (`-tripfixture`, `-skyfixture trip`: two days ahead, and the day after
/// is good). Each step keeps a picture.
@MainActor final class TripWatchUITests: XCTestCase {
    private func keep(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func open(_ more: [String]) -> XCUIApplication {
        continueAfterFailure = false
        let app = Trip.open(["-noaccount", "-osmfixture", "-tripfixture", "-skyfixture", "trip", "-social", "-nowatched", "-tab", "Plans"] + more)
        let row = Trip.line(app, "East Peak"); XCTAssertTrue(row.waitForExistence(timeout: 60), "the plan is not on Plans")
        Trip.lift(row, over: app.otherElements["tabBar"].firstMatch, in: app); row.tap()
        XCTAssertTrue(news(app).waitForExistence(timeout: 20), "the change is not said")
        return app
    }
    private func news(_ app: XCUIApplication) -> XCUIElement { app.staticTexts["tripNews"].firstMatch }
    private func move(_ app: XCUIApplication) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Move to '")).firstMatch }
    private func members(_ app: XCUIApplication) -> XCUIElement { app.buttons["Members get told, and see a better time."].firstMatch }

    /// A member who made the plan sees the better time and is there with one tap.
    func testAMemberMovesIt() {
        let app = open(["-pro"]); keep("member")
        XCTAssertTrue(news(app).label.contains("looks better"), news(app).label)
        let button = move(app), when = app.staticTexts["ticketWhen"].firstMatch
        XCTAssertTrue(button.exists, "no way to move it"); XCTAssertGreaterThanOrEqual(button.frame.height, 44); XCTAssertFalse(members(app).exists)
        XCTAssertTrue(when.label.hasPrefix(Trip.weekday(2)), when.label)
        Trip.lift(button, over: app.buttons["Go"].firstMatch, in: app); button.tap()
        XCTAssertTrue(news(app).waitForNonExistence(timeout: 10), "moved to a good hour, nothing left to say")
        XCTAssertTrue(Trip.until(when, "label BEGINSWITH '\(Trip.weekday(3))'"), "the page still says \(when.label)"); keep("member moved")
    }
    /// Without a membership the change is said all the same, and what members get leads to the prices.
    func testWithoutAMembership() {
        let app = open(["-notpro"]); keep("no membership")
        XCTAssertFalse(news(app).label.contains("looks better"), news(app).label); XCTAssertFalse(move(app).exists)
        let button = members(app); XCTAssertTrue(button.exists); XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        Trip.lift(button, over: app.buttons["Go"].firstMatch, in: app); button.tap()
        XCTAssertTrue(app.staticTexts["prices"].waitForExistence(timeout: 10)); keep("no membership, prices")
    }
    /// A friend's plan is theirs to move.
    func testAFriendsPlan() {
        let app = open(["-pro", "-tripguest"]); keep("friend's")
        XCTAssertFalse(move(app).exists, "a guest can move it")
    }

    /// At the largest text what can be tapped comes clear of the foot whole.
    private func largest(_ who: String, _ button: (XCUIApplication) -> XCUIElement) {
        let app = open([who] + ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]), last = button(app), bar = app.buttons["Go"].firstMatch
        Trip.lift(last, over: bar, in: app); keep("largest \(who)")
        XCTAssertTrue(last.exists && last.frame.maxY <= bar.frame.minY, "never clear of the foot"); XCTAssertTrue(last.isHittable)
    }
    func testLargestTextForAMember() { largest("-pro") { move($0) } }
    func testLargestTextWithoutAMembership() { largest("-notpro") { members($0) } }
}
