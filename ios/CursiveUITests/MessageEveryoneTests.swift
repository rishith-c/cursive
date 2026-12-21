import XCTest

/// Audit finding 41: "Message everyone" on the ticket crashed where the device cannot send texts. There (the simulator
/// is such a device) it opens the share sheet and the app stays in front.
@MainActor final class MessageEveryoneTests: XCTestCase {
    func testShareSheetWhenTextsCannotBeSent() {
        let app = XCUIApplication()
        app.launchArguments = ["-open", "A peak above the clouds", "-osmfixture", "-screen", "ticket", "-crew"]
        app.launch()
        let button = app.buttons["Message everyone"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 240), "no Message everyone on the ticket")
        var swipes = 0
        while !button.isHittable && swipes < 10 { app.swipeUp(); swipes += 1 }
        button.tap()
        let sheet = app.otherElements["ActivityListView"].firstMatch
        let copy = app.buttons["Copy"].firstMatch, copyCell = app.cells["Copy"].firstMatch
        let shown = sheet.waitForExistence(timeout: 10) || copy.exists || copyCell.exists
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "after Message everyone"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertTrue(shown, "no share sheet after Message everyone")
        XCTAssertEqual(app.state, .runningForeground, "the app left the front")
    }
}
