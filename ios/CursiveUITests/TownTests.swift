import XCTest

/// When the phone's place never comes (location allowed but silent, or refused) and none is known: after about five seconds the
/// page asks where you are and a town can be typed, never "Looking..." for minutes (coordinator, 2026-12-21).
/// Run after a fresh install with the location cleared or refused, TEST_RUNNER_TOWN=1. The towns come from Apple's maps, so the
/// two that type one need a network.
@MainActor final class TownTests: XCTestCase {
    static let line = "Where are you? Type a town to see places near it."

    private func launch(_ args: [String]) throws -> XCUIApplication {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TOWN"] == "1", "needs the location refused or silent (TEST_RUNNER_TOWN=1)")
        let app = XCUIApplication(); app.launchArguments = FloatingBarTests.set + ["-fresh"] + args; app.launch()
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if ask.waitForExistence(timeout: 3) {
            let no = ask.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don'")).firstMatch
            if no.exists { no.tap() }
        }
        return app
    }
    private func type(_ app: XCUIApplication) {
        let field = app.textFields["townField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no field for a town")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the field is not ready"); picture("asks for a town")
        field.typeText("Oakland")
        let town = app.buttons["town"].firstMatch
        XCTAssertTrue(town.waitForExistence(timeout: 10), "no towns for what was typed"); town.tap()
    }
    /// Location allowed but silent: the last place known is used (the simulator keeps one), or, with none, the question.
    private func silent(_ app: XCUIApplication, asks: XCUIElement, places: XCUIElement) {
        let either = NSPredicate { _, _ in MainActor.assumeIsolated { asks.exists || places.exists } }
        expectation(for: either, evaluatedWith: nil); waitForExpectations(timeout: 15); picture("silent")
    }

    func testSilentDiscover() throws { let app = try launch([]); silent(app, asks: app.staticTexts["Where are you?"].firstMatch, places: app.buttons["morning"].firstMatch) }
    func testSilentAsk() throws { let app = try launch(["-open", "A peak for sunset"]); silent(app, asks: app.staticTexts[Self.line].firstMatch, places: app.buttons["resultRow"].firstMatch) }

    func testDiscoverAsksForATown() throws {
        let app = try launch([])
        XCTAssertTrue(app.staticTexts["Where are you?"].firstMatch.waitForExistence(timeout: 20), "Home does not ask")
        app.buttons["Choose a town"].firstMatch.tap()
        type(app)
        XCTAssertTrue(app.buttons["morning"].firstMatch.waitForExistence(timeout: 20), "nothing for the town typed"); picture("after the town")
        XCTAssertFalse(app.staticTexts["Where are you?"].exists)
    }
    func testAskAsksForATown() throws {
        let app = try launch(["-open", "A peak for sunset"])
        XCTAssertTrue(app.staticTexts[Self.line].firstMatch.waitForExistence(timeout: 20), "the ask does not say what is missing")
        type(app)
        XCTAssertTrue(app.buttons["resultRow"].firstMatch.waitForExistence(timeout: 20), "nothing for the town typed"); picture("after the town")
    }
}
