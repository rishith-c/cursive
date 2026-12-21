import XCTest

/// Audit finding 2: the Plans tab never showed a plan. Make one, relaunch, open Plans: the place and a countdown
/// are there, and a tap opens its ticket.
@MainActor final class PlansTabTests: XCTestCase {
    func testAMadePlanShowsAndOpens() {
        let make = XCUIApplication()
        make.launchArguments = ["-open", "A peak above the clouds", "-osmfixture", "-screen", "ticket"]
        make.launch()
        XCTAssertTrue(make.buttons["Invite friends"].firstMatch.waitForExistence(timeout: 240), "no plan was made")
        make.terminate()

        let app = XCUIApplication()
        app.launch()
        let plans = app.buttons["Plans"].firstMatch
        XCTAssertTrue(plans.waitForExistence(timeout: 120), "no Plans tab")
        plans.tap()
        XCTAssertTrue(app.staticTexts["East Peak"].firstMatch.waitForExistence(timeout: 10), "the plan's place is not on Plans")
        let countdown = app.staticTexts["countdown"].firstMatch
        XCTAssertTrue(countdown.exists, "no countdown")
        XCTAssertTrue(countdown.label.hasPrefix("In "), "countdown reads \(countdown.label)")
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "Plans with a plan"; shot.lifetime = .keepAlways; add(shot)
        app.staticTexts["East Peak"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Invite friends"].firstMatch.waitForExistence(timeout: 10), "a tap did not open the ticket")
    }
}
