import XCTest

/// Audit findings 13 and 8: after Finish one Done goes home and nothing offers Resume; an outing that never came
/// near the place earns no patch.
@MainActor final class FinishTests: XCTestCase {
    func testFinishFarFromThePlace() {
        continueAfterFailure = false
        OutingTests.stand()
        let app = Trip.open(OutingTests.planned)
        OutingTests.open(app)
        OutingTests.start(app)
        OutingTests.finish(app)
        XCTAssertTrue(app.staticTexts["notReached"].firstMatch.waitForExistence(timeout: 10), "the summary does not say the place was not reached")
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "summary far from the place"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertFalse(app.buttons["Collect your stamp"].exists, "a stamp for an outing that never reached the place")
        XCTAssertFalse(app.buttons["Back"].exists, "Back from the summary reopens the finished recording")
        XCTAssertFalse(app.buttons["Resume"].exists)
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["goal"].firstMatch.waitForExistence(timeout: 10), "Done did not reach the You tab")
        XCTAssertTrue(app.buttons["You"].firstMatch.isSelected)
        XCTAssertFalse(app.buttons["Resume"].exists, "Resume is still offered"); XCTAssertFalse(app.buttons["recording"].exists, "it still says that it records")
        XCTAssertTrue(app.buttons["startWorkout"].firstMatch.isHittable, "nothing new can be started")
    }
}
