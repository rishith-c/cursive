import XCTest

/// When the phone's place never comes (location allowed but silent, or refused) and none is known: after about five
/// seconds one line asks for a town with the field ready, never "Looking..." for minutes (coordinator, 2026-12-21).
/// Run by scratchpad town.sh after a fresh install with the location cleared and then refused.
@MainActor final class TownTests: XCTestCase {
    static let line = "Where are you? Type a town to see places near it."

    private func shoot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }

    private func noToSystem() {
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if ask.waitForExistence(timeout: 3) {
            let no = ask.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don'")).firstMatch
            if no.exists { no.tap() }
        }
    }

    private func town(_ args: [String], then ready: (XCUIApplication) -> XCUIElement) throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TOWN"] == "1", "needs location refused: run by town.sh (TEST_RUNNER_TOWN=1)")
        let app = XCUIApplication()
        app.launchArguments = ["-fresh"] + args
        app.launch()
        let start = Date.now
        noToSystem()
        let line = app.staticTexts[Self.line].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 20), "no town line")
        print("TOWN line after \(String(format: "%.1f", Date.now.timeIntervalSince(start))) s")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4), "the field is not ready")
        shoot("asks for a town \(args.joined(separator: " "))")
        app.typeText("Oakland\n")
        XCTAssertTrue(ready(app).waitForExistence(timeout: 40), "nothing for the town typed")
        shoot("after Oakland \(args.joined(separator: " "))")
    }

    /// Location allowed but silent: within about five seconds the last place known is used (the simulator keeps one),
    /// or, with none, the town line. Never "Looking..." on and on.
    private func silent(_ args: [String], done: (XCUIApplication) -> XCUIElement) throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TOWN"] == "1", "needs location silent: run by town.sh (TEST_RUNNER_TOWN=1)")
        let app = XCUIApplication()
        app.launchArguments = ["-fresh"] + args
        app.launch()
        let start = Date.now
        noToSystem()
        let line = app.staticTexts[Self.line].firstMatch, places = done(app)
        while Date.now.timeIntervalSince(start) < 15, !line.exists, !places.exists { Thread.sleep(forTimeInterval: 0.25) }
        print("TOWN silent: \(line.exists ? "town line" : places.exists ? "places for the last known place" : "nothing") after \(String(format: "%.1f", Date.now.timeIntervalSince(start))) s")
        shoot("silent \(args.joined(separator: " "))")
        XCTAssertTrue(line.exists || places.exists, "still waiting 15 s after launch")
    }

    func testSilentDiscover() throws { try silent([]) { $0.staticTexts["Today's gem"].firstMatch } }
    func testSilentAsk() throws { try silent(["-open", "A peak for sunset"]) { $0.buttons.matching(identifier: "resultRow").firstMatch } }

    func testDiscoverAsksForATown() throws { try town([]) { $0.staticTexts["Today's gem"].firstMatch } }
    func testAskAsksForATown() throws { try town(["-open", "A peak for sunset"]) { $0.buttons.matching(identifier: "resultRow").firstMatch } }
}
