import XCTest

/// Audit finding 41: "Message everyone" crashed where the device cannot send texts. There (the simulator is such a device)
/// it opens the share sheet and the app stays in front. It stands under who is in the plan, for friends without Cursive.
@MainActor final class MessageEveryoneTests: XCTestCase {
    func testShareSheetWhenTextsCannotBeSent() {
        let app = Trip.open(Trip.ticket + ["-crew", "-page", "people"])
        XCTAssertTrue(app.staticTexts["Who’s in"].firstMatch.waitForExistence(timeout: 60), "no page with the people")
        for name in ["Maya Lin", "Eli Park"] { XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch.exists, "no \(name)") }
        let button = app.buttons["Message everyone"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "no Message everyone"); XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        button.tap()
        let sheet = app.otherElements["ActivityListView"].firstMatch, copy = app.buttons["Copy"].firstMatch, copyCell = app.cells["Copy"].firstMatch
        let shown = sheet.waitForExistence(timeout: 10) || copy.exists || copyCell.exists
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "after Message everyone"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertTrue(shown, "no share sheet after Message everyone")
        XCTAssertEqual(app.state, .runningForeground, "the app left the front")
    }
}
