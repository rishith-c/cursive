import XCTest

/// Every time offered can be reached, with the clock fixed at 8:53 and a 68 min drive (88 min with parking and set-up):
/// the light of the day, the plan being made and the ticket; a page left open; and late evening.
@MainActor final class PlanTimeTests: XCTestCase {
    private func launch(_ screen: String, clock: String = "8:53", wish: String = "A peak above the clouds", _ more: [String] = []) -> XCUIApplication {
        Trip.open(["-noaccount", "-pro", "-open", wish, "-osmfixture", "-skyfixture", "clear", "-drive", "68", "-clock", clock, "-screen", screen] + more)
    }
    private func shoot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    /// A day under the sun's path: "Tuesday, Good".
    private func day(_ app: XCUIApplication, _ ahead: Int) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", Trip.weekday(ahead) + ",")).firstMatch }

    func testTicketLeavesAfterNow() {
        let app = launch("ticket"), leave = Trip.text(app, "Leave "), when = app.staticTexts["ticketWhen"].firstMatch
        XCTAssertTrue(when.waitForExistence(timeout: 60), "no ticket")
        XCTAssertTrue(leave.waitForExistence(timeout: 10), "it does not say when to leave"); shoot("ticket at 8:53")
        XCTAssertNotNil(Trip.minutes(leave.label), leave.label)
        // A plan for today leaves after 8:53; one for a later day (the wish's own morning) may leave earlier in the day.
        if when.label.hasPrefix(Trip.weekday(0)) { XCTAssertGreaterThanOrEqual(Trip.minutes(leave.label) ?? 0, 8 * 60 + 53, leave.label) }
    }

    /// A minute a second: a default whose wish runs out today (sunset today, 88 min away at 15:20) moves forward by
    /// itself, and says so. (A wish for tomorrow keeps tomorrow: WishTimeTests.)
    func testDefaultMovesOn() {
        let app = launch("builder", clock: "15:20", wish: "A peak for sunset today", ["-clockspeed", "60"])
        XCTAssertTrue(app.buttons["Make plan"].firstMatch.waitForExistence(timeout: 60), "no page to make the plan on")
        XCTAssertTrue(app.staticTexts["moved"].firstMatch.waitForExistence(timeout: 30), "the time never moved on")
        shoot("moved on"); XCTAssertFalse(app.staticTexts["late"].exists)
        XCTAssertTrue(app.buttons["Make plan"].firstMatch.isHittable, "moved on, and no plan can be made")
    }

    /// A time the person chose stays, the page says it cannot be made, and one tap takes the next that can.
    func testChosenTimeIsSaidToBeLate() {
        let app = launch("sky", ["-clockspeed", "60"]), path = app.descendants(matching: .any)["Time"].firstMatch
        XCTAssertTrue(path.waitForExistence(timeout: 60), "no sun path")
        // The page may open on a better day: a time today is the one that can run out.
        let today = day(app, 0); XCTAssertTrue(today.waitForExistence(timeout: 5), "today is not offered at 8:53"); today.tap()
        XCTAssertTrue(Trip.until(today, "isSelected == true"), "today was not taken")
        path.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.4)).press(forDuration: 0.1, thenDragTo: path.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.4)))
        let late = Trip.text(app, "You can’t get there by")
        XCTAssertTrue(late.waitForExistence(timeout: 30), "the page never said the time cannot be made")
        XCTAssertTrue(late.label.contains("The drive is 68 min."), late.label); shoot("chosen, late")
        let button = app.buttons["actionMain"].firstMatch
        XCTAssertTrue(button.label.hasPrefix("Change to "), button.label); button.tap()
        XCTAssertTrue(app.buttons["Use this time"].firstMatch.waitForExistence(timeout: 5), "the next time was not taken")
    }

    func testLateEveningOpensOnTomorrow() {
        let app = launch("sky", clock: "21:00")
        XCTAssertTrue(app.buttons["Use this time"].firstMatch.waitForExistence(timeout: 60), "no time to use")
        XCTAssertTrue(Trip.until(day(app, 1), "isSelected == true"), "it does not open on tomorrow"); shoot("sky at 21:00")
        XCTAssertFalse(day(app, 0).exists, "today is still offered at 21:00")
    }
}
