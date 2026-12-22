import XCTest

/// Every time offered can be reached, with the clock fixed at 8:53 and a 68 min drive (88 min with parking and set-up):
/// the sky screen, the builder and the ticket; a page left open; and late evening.
@MainActor final class PlanTimeTests: XCTestCase {
    private func launch(_ screen: String, clock: String = "8:53", wish: String = "A peak above the clouds", _ more: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-open", wish, "-osmfixture", "-skyfixture", "clear", "-drive", "68", "-clock", clock, "-screen", screen] + more
        app.launch()
        return app
    }
    private func shoot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func text(_ app: XCUIApplication, _ start: String) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }

    /// "10:25 AM" in minutes.
    private func minutes(_ s: String) -> Int? {
        guard let m = s.replacingOccurrences(of: "\u{202F}", with: " ").firstMatch(of: /(\d+):(\d\d) ([AP])M/) else { return nil }
        return Int(m.1)! % 12 * 60 + Int(m.2)! + (m.3 == "P" ? 720 : 0)
    }

    func testTicketLeavesAfterNow() {
        let app = launch("ticket")
        XCTAssertTrue(app.buttons["Invite friends"].firstMatch.waitForExistence(timeout: 120), "no ticket")
        let leave = text(app, "Leave ")
        XCTAssertTrue(leave.waitForExistence(timeout: 10)); shoot("ticket at 8:53")
        // A plan for today leaves after 8:53; one for a later day (the wish's own morning) may leave earlier in the day.
        if app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", Date.now.formatted(.dateTime.weekday(.wide)))).firstMatch.exists {
            XCTAssertGreaterThanOrEqual(minutes(leave.label) ?? 0, 8 * 60 + 53, leave.label)
        }
    }

    /// A minute a second: a default whose wish runs out today (sunset today, 88 min away at 15:20) moves forward by
    /// itself, and says so. (A wish for tomorrow keeps tomorrow: WishTimeTests.)
    func testDefaultMovesOn() {
        let app = launch("builder", clock: "15:20", wish: "A peak for sunset today", ["-clockspeed", "60"])
        XCTAssertTrue(app.descendants(matching: .any)["Make the plan"].firstMatch.waitForExistence(timeout: 120), "no builder")
        XCTAssertTrue(app.staticTexts["moved"].firstMatch.waitForExistence(timeout: 30), "the time never moved on")
        shoot("moved on")
        XCTAssertFalse(app.staticTexts["late"].exists)
    }

    /// A time the person chose stays, the page says it cannot be made, and one tap takes the next that can.
    func testChosenTimeIsSaidToBeLate() {
        let app = launch("sky", ["-clockspeed", "60"])
        let path = app.otherElements["Time"].firstMatch
        XCTAssertTrue(path.waitForExistence(timeout: 120), "no sun path")
        // The page may open on a better day: a time today is the one that can run out.
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", Date.now.formatted(.dateTime.weekday(.wide)))).firstMatch.tap()
        sleep(2)
        path.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).press(forDuration: 0.1, thenDragTo: path.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5)))
        let late = text(app, "You can’t get there by")
        XCTAssertTrue(late.waitForExistence(timeout: 60), "the page never said the time cannot be made")
        XCTAssertTrue(late.label.contains("The drive is 68 min."), late.label)
        shoot("chosen, late")
        let button = app.buttons["actionMain"].firstMatch
        XCTAssertTrue(button.label.hasPrefix("Change to "), button.label)
        button.tap()
        XCTAssertTrue(app.buttons["Use this time"].firstMatch.waitForExistence(timeout: 5), "the next time was not taken")
    }

    func testLateEveningOpensOnTomorrow() {
        let app = launch("sky", clock: "21:00")
        let use = app.buttons["Use this time"].firstMatch
        XCTAssertTrue(use.waitForExistence(timeout: 120), "no time to use")
        sleep(2); shoot("sky at 21:00")
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: .now)!, today = Date.now
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", tomorrow.formatted(.dateTime.weekday(.wide)))).firstMatch.isSelected)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", today.formatted(.dateTime.weekday(.wide)))).firstMatch.exists, "today is still offered at 21:00")
    }
}
