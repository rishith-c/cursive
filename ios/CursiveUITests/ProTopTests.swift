import XCTest

/// The first view of Pro, without scrolling: the title beside Close, the message, the first thing Pro does, both prices
/// and the button, in that order and clear of each other.
@MainActor final class ProTopTests: XCTestCase {
    func testTheMessageAndThePricesInTheFirstView() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "pro", "-notpro"]
        app.launch()
        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 120), "no Pro sheet")
        sleep(3)
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = "Pro first view"; a.lifetime = .keepAlways; add(a)
        let title = app.staticTexts["frostCaption"].firstMatch.frame
        let message = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'A message, for example'")).firstMatch.frame
        let perk = app.staticTexts["Alerts for every place"].firstMatch.frame, bar = app.otherElements["actionBar"].firstMatch.frame
        let yearly = app.staticTexts["Yearly"].firstMatch.frame, main = app.descendants(matching: .any)["actionMain"].firstMatch.frame
        print("pro: close \(close.frame.integral) title \(title.integral) message \(message.integral) perk \(perk.integral) bar \(bar.integral) yearly \(yearly.integral) main \(main.integral)")
        XCTAssertEqual(title.midY, close.frame.midY, accuracy: 4, "the title is not beside Close")
        XCTAssertLessThanOrEqual(title.maxX, close.frame.minX)
        XCTAssertGreaterThanOrEqual(message.minY, title.maxY); XCTAssertGreaterThan(perk.minY, message.maxY)
        XCTAssertLessThanOrEqual(perk.maxY, bar.minY, "the first thing Pro does is under the foot")
        XCTAssertGreaterThanOrEqual(yearly.minY, bar.minY); XCTAssertLessThan(yearly.maxY, main.minY)
    }
}
