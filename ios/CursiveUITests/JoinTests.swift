import XCTest

/// Audit finding 33: Join on the friends line did nothing unless the friends' place was one of your own cards. Tap
/// Join: that place's page opens.
@MainActor final class JoinTests: XCTestCase {
    func testJoinOpensThePlace() {
        let app = XCUIApplication()
        app.launchArguments = ["-friends"]
        app.launch()
        let join = app.buttons["Join"].firstMatch
        XCTAssertTrue(join.waitForExistence(timeout: 120), "no Join on Discover")
        join.tap()
        let page = app.buttons["Plan it"].firstMatch
        let shown = page.waitForExistence(timeout: 30)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "after Join"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertTrue(shown, "Join did not open the place")
        XCTAssertTrue(app.staticTexts["East Peak"].firstMatch.exists, "the page is not East Peak's")
    }
}
