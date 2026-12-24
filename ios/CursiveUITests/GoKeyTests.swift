import XCTest

/// Audit finding 5: the keyboard's Go key added a line to the wish instead of asking. Type a wish, press Go: the
/// results open within 2 s with the wish as their title.
@MainActor final class GoKeyTests: XCTestCase {
    func testGoAsks() {
        let app = XCUIApplication()
        app.launchArguments += ["-noaccount"]; app.launch()
        let field = app.descendants(matching: .any)["field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 120), "no wish field on Discover")
        field.tap()
        let wish = "A peak above the clouds"
        app.typeText(wish)
        // The software keyboard's Go key, or Return on a hardware keyboard (the same line break to the field).
        let go = app.keyboards.buttons["Go"].firstMatch
        if go.isHittable { go.tap() } else { app.typeText("\n") }
        let title = app.staticTexts.matching(identifier: "frostCaption").matching(NSPredicate(format: "label CONTAINS %@", wish)).firstMatch
        let shown = title.waitForExistence(timeout: 2)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "after Go"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertTrue(shown, "Go did not open the results within 2 s")
    }
}
