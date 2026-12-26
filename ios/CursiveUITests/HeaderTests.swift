import XCTest

/// A page under a photo header (A21): a pull down stretches the photo and leaves the page open (audit 20), and a
/// scrolled title is gone before it reaches Back (audit 22).
@MainActor final class HeaderTests: XCTestCase {
    func testPullAndScroll() {
        let app = XCUIApplication()
        app.launchArguments = ["-open", "A peak above the clouds", "-osmfixture", "-peaks", "-screen", "place"]
        app.launch()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 180), "no place page")
        sleep(3)
        shoot("place")
        let title = app.staticTexts["frostCaption"].firstMatch, rest = title.frame.minY
        drag(app, from: 0.42, by: 120)
        sleep(2)
        shoot("place after a pull")
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.isHittable, "a 120 pt pull closed the page")
        XCTAssertEqual(title.frame.minY, rest, accuracy: 1, "the page did not settle back")
        // In small steps past the bar: the page's title never shows under Back.
        let back = app.buttons["Back"].firstMatch.frame
        for i in 1...12 {
            drag(app, from: 0.7, by: -34)
            if title.exists, title.frame.minY < 400 { XCTAssertFalse(title.frame.intersects(back), "step \(i): title \(title.frame) under Back \(back)") }
            if i % 4 == 0 { shoot("place scrolled \(i)") }
        }
    }

    private func drag(_ app: XCUIApplication, from y: CGFloat, by points: CGFloat) {
        let a = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: y))
        a.press(forDuration: 0.05, thenDragTo: a.withOffset(CGVector(dx: 0, dy: points)), withVelocity: .slow, thenHoldForDuration: 0.2)
    }
    private func shoot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
}
