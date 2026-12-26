import XCTest

/// The raw App Store pictures, with live places and forecasts: TEST_RUNNER_STORE=<folder> on an iPhone 17 Pro Max with
/// location allowed at 37.7749,-122.4194 and `simctl status_bar … --time 9:41`. scripts/store-shots.py frames them.
@MainActor final class StoreShots: XCTestCase {
    private var folder = ""
    override func setUpWithError() throws {
        folder = ProcessInfo.processInfo.environment["STORE"] ?? ""
        try XCTSkipIf(folder.isEmpty, "set TEST_RUNNER_STORE")
        continueAfterFailure = false
    }
    private func start(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["-pro", "-noplans", "-nowatched"] + args; app.launch(); return app
    }
    private func keep(_ name: String) throws { try XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)/\(name).png")) }
    private func text(_ app: XCUIApplication, _ part: String) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch }

    /// The first run's own place at its next good morning.
    func testMorning() throws {
        XCUIApplication().resetAuthorizationStatus(for: .location)
        let app = start(["-firstrun", "-firstrunreset", "-fresh"])
        let climb = app.buttons["Climb"].firstMatch; XCTAssertTrue(climb.waitForExistence(timeout: 20)); sleep(2); climb.tap()
        let find = app.buttons["Find my morning"].firstMatch; XCTAssertTrue(find.waitForExistence(timeout: 10)); sleep(4); try keep("above"); find.tap()
        let kind = app.buttons["Standing above the clouds"].firstMatch; XCTAssertTrue(kind.waitForExistence(timeout: 10)); sleep(1); kind.tap(); app.buttons["Next"].firstMatch.tap()
        let here = app.buttons["Use my location"].firstMatch; XCTAssertTrue(here.waitForExistence(timeout: 10)); sleep(2); here.tap()
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if ask.waitForExistence(timeout: 10) { ask.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Allow While'")).firstMatch.tap() }
        XCTAssertTrue(app.buttons["Tell me the evening before"].firstMatch.waitForExistence(timeout: 90)); sleep(7); try keep("morning" + (ProcessInfo.processInfo.environment["CITY"] ?? ""))
    }
    func testBestMornings() throws {
        let app = start([])
        let line = app.buttons["Best mornings, next 10 days"].firstMatch; XCTAssertTrue(line.waitForExistence(timeout: 60)); sleep(3); try keep("discover"); line.tap()
        XCTAssertTrue(app.descendants(matching: .any)["morningRow"].firstMatch.waitForExistence(timeout: 120) || text(app, "Nothing looks good").exists); sleep(15); try keep("mornings")
    }
    func testAsk() throws {
        let app = start(["-open", ProcessInfo.processInfo.environment["ASK"] ?? "A peak for sunset"])
        XCTAssertTrue(text(app, "ft high").waitForExistence(timeout: 90)); sleep(6); try keep("ask")
        text(app, "ft high").tap(); XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 30)); sleep(10); try keep("place")
        app.swipeUp(velocity: .slow); sleep(5); try keep("light")
    }
    func testChat() throws {
        let app = start(["-social"]); app.buttons["Plans"].firstMatch.tap()
        let line = app.buttons["chatLine"].firstMatch; XCTAssertTrue(line.waitForExistence(timeout: 20)); sleep(1); try keep("plans"); line.tap(); sleep(3); try keep("chat")
    }
    func testOuting() throws {
        let app = XCUIApplication(); app.launchArguments = ["-pro", "-outing", "dawn", "-clock", "9:10", "-photofixture"]; app.launch(); sleep(14); try keep("outing")
    }
}
