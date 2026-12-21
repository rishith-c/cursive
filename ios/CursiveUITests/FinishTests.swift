import XCTest

/// Audit findings 13 and 8: after Finish one Done goes home and nothing offers Resume; an outing that never came
/// near the place earns no patch.
@MainActor final class FinishTests: XCTestCase {
    func testFinishFarFromThePlace() {
        let app = XCUIApplication()
        // The simulator stands in San Francisco, 14 miles from East Peak.
        app.launchArguments = ["-open", "A peak above the clouds", "-osmfixture", "-screen", "ticket", "-notpro"]
        app.launch()
        let go = app.buttons["Go"].firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 240), "no ticket")
        go.tap()
        let start = app.staticTexts["Start trip"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10), "no Start trip")
        start.press(forDuration: 1.2)
        let finish = app.buttons["Finish"].firstMatch
        XCTAssertTrue(finish.waitForExistence(timeout: 10), "no Finish")
        sleep(3)
        finish.tap()
        XCTAssertTrue(app.staticTexts["notReached"].firstMatch.waitForExistence(timeout: 10), "the summary does not say the place was not reached")
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "summary far from the place"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertFalse(app.buttons["Collect your patch"].exists, "a patch for an outing that never reached the place")
        XCTAssertFalse(app.buttons["Back"].exists, "Back from the summary reopens the finished recording")
        XCTAssertFalse(app.buttons["Resume"].exists)
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Go Pro"].firstMatch.waitForExistence(timeout: 10), "Done did not reach the You tab")
        XCTAssertFalse(app.buttons["Resume"].exists, "Resume is still offered")
    }
}
