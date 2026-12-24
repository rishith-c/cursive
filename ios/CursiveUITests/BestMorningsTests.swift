import XCTest

/// Best mornings on the debug fixture: near you, a typed town, free and Pro, nothing good and no forecast, and at the
/// largest text. Every picture is kept.
@MainActor final class BestMorningsUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = true }

    private func open(_ mode: String, _ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-osmfixture", "-mornings", mode, "-clock", "16:00"] + args
        app.launch()
        XCTAssertTrue(app.buttons["You"].firstMatch.waitForExistence(timeout: 120))
        app.buttons["You"].firstMatch.tap()
        app.buttons["Best mornings"].firstMatch.tap()
        return app
    }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func text(_ app: XCUIApplication, _ part: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }
    private func up(_ app: XCUIApplication) {
        let start = app.scrollViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.7))
        start.press(forDuration: 0.01, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -420))); sleep(1)
    }

    func testFreeThenPaywall() {
        let app = open("near", ["-notpro"])
        XCTAssertTrue(text(app, "6 more with Pro").waitForExistence(timeout: 60)); sleep(3); shot("free")
        XCTAssertTrue(text(app, "Clear above, fog below").exists)
        XCTAssertEqual(app.buttons.matching(identifier: "morningRow").count, 0, "free sees one")
        app.buttons["6 more with Pro"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["The next 10 days ranked, near you or anywhere you travel."].firstMatch.waitForExistence(timeout: 20)); sleep(3); shot("paywall")
    }

    func testProNearThenATown() {
        let app = open("near", ["-pro"])
        XCTAssertTrue(text(app, "Near you, the next 10 days").waitForExistence(timeout: 60)); sleep(3); shot("pro near 1")
        XCTAssertFalse(text(app, "more with Pro").exists)
        up(app); shot("pro near 2"); up(app); shot("pro near 3")
        for _ in 0..<3 { app.swipeUp() }
        let field = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
        for _ in 0..<6 where !field.isHittable { app.swipeDown(velocity: .slow) }
        field.tap(); field.typeText("Denver")
        app.buttons["send"].firstMatch.tap()
        XCTAssertTrue(text(app, "Around Denver, the next 10 days").waitForExistence(timeout: 60)); sleep(3); shot("town 1")
        XCTAssertTrue(text(app, "Times are Denver").exists)
        up(app); shot("town 2"); up(app); shot("town 3")
    }

    func testARowOpensItsPlace() {
        let app = open("near", ["-pro"])
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Mount Davidson'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 60)); sleep(2)
        row.tap()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 30), "no place page"); shot("place")
    }

    func testNothingGoodAndNoForecast() {
        var app = open("cloudy", ["-pro"])
        XCTAssertTrue(text(app, "Nothing looks good").waitForExistence(timeout: 60)); sleep(3); shot("cloudy")
        app.terminate()
        app = open("nosky", ["-pro"])
        XCTAssertTrue(app.buttons["Try again"].firstMatch.waitForExistence(timeout: 60)); sleep(1); shot("no forecast")
    }

    func testDiscoverLine() {
        let app = XCUIApplication()
        app.launchArguments = ["-osmfixture", "-mornings", "near", "-notpro"]
        app.launch()
        let line = app.buttons["Best mornings, next 10 days"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 180)); sleep(8); shot("discover")
        app.buttons["You"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Best mornings"].firstMatch.waitForExistence(timeout: 10)); sleep(1); shot("you")
        app.buttons["Discover"].firstMatch.tap()
        line.tap()
        XCTAssertTrue(text(app, "6 more with Pro").waitForExistence(timeout: 60))
    }

    func testLargestText() {
        for (name, args) in [("pro", ["-pro"]), ("free", ["-notpro"])] {
            let app = open("near", args + LargestTextTests.largest)
            XCTAssertTrue(text(app, "Near you, the next 10 days").waitForExistence(timeout: 60)); sleep(3)
            var problems: [String] = []
            for step in 0..<10 {
                let picture = XCUIScreen.main.screenshot()
                shot("largest \(name) \(step)"); problems += LargestTextTests.problems(app, picture, step: step)
                if name == "free", app.buttons["6 more with Pro"].firstMatch.isHittable { break }
                up(app)
            }
            XCTAssertEqual(problems, [], name)
            app.terminate()
        }
    }
}
