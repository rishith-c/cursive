import XCTest

/// The light of the day: the hour and what the sky does then read at 7:1 at sunrise, noon, sunset, under cloud and at night,
/// and never under 4.5:1 at the largest text, whatever land and light stand behind them.
@MainActor final class SkyContrastTests: XCTestCase {
    func testSunrise() { check("good", 446, "7:26") }
    func testNoon() { check("good", 720, "12:00") }
    func testSunset() { check("good", 1025, "5:05") }
    func testOvercast() { check("overcast", 600, "10:00") }
    func testNight() { check("good", 1080, "") }
    func testSunriseLargest() { check("good", 446, "7:26", largest: true) }
    func testNoonLargest() { check("good", 720, "12:00", largest: true) }
    func testSunsetLargest() { check("good", 1025, "5:05", largest: true) }
    func testOvercastLargest() { check("overcast", 600, "10:00", largest: true) }
    func testNightLargest() { check("good", 1080, "", largest: true) }

    private func check(_ sky: String, _ minute: Int, _ clock: String, largest: Bool = false) {
        let app = XCUIApplication()
        // Written out: `FloatingBarTests.set` names a sky of its own.
        app.launchArguments = ["-doorless", "-noaccount", "-osmfixture", "-peaks", "-skyfixture", sky, "-drive", "18", "-pro", "-open", "A peak above the clouds", "-screen", "sky", "-minute", "\(minute)"]
            + (largest ? LayoutTests.largest : [])
        app.launch()
        let hour = app.staticTexts["frostCaption"].firstMatch, words = app.staticTexts["skyVerdict"].firstMatch
        XCTAssertTrue(hour.waitForExistence(timeout: 30), "no light of the day")
        // The minute asked for is shown once the forecast is in; at night the button says that it is too late.
        if clock.isEmpty { XCTAssertTrue(app.buttons["After last light"].firstMatch.waitForExistence(timeout: 15), "not night: \(hour.label)") }
        else { expectation(for: NSPredicate(format: "label BEGINSWITH %@", clock), evaluatedWith: hour); waitForExpectations(timeout: 15) }
        let d = Drawn(app, "\(sky) \(minute)\(largest ? " largest" : "")", in: self)
        for (name, e) in [("the hour", hour), ("the words", words)] {
            XCTAssertTrue(e.exists, "no \(name)")
            let ratio = d.reads(e.frame)
            XCTAssertGreaterThanOrEqual(ratio, largest ? 4.5 : 7, "\(name) reads at \(ratio):1")
        }
    }
}
