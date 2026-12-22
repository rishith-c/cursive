import XCTest

/// Pro with no photo: the title began about 40 % down an empty sheet, and the facts were below the fold on the 17e and
/// under "Not now" on the 18 Pro Max. The title now starts within 32 pt under the close button; the prices come before
/// the facts; and the first two facts (the second's detail included) end at least 24 pt above "Not now", so they show without scrolling.
@MainActor final class ProTopTests: XCTestCase {
    func testTitlePricesAndTwoFactsInTheFirstView() {
        let app = XCUIApplication()
        app.launchArguments = ["-screen", "pro", "-notpro"]
        app.launch()
        let notNow = app.buttons["Not now"].firstMatch
        XCTAssertTrue(notNow.waitForExistence(timeout: 120), "no Pro sheet")
        sleep(3)
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = "Pro first view"; a.lifetime = .keepAlways; add(a)
        let close = app.buttons["Close"].firstMatch.frame
        let title = app.descendants(matching: .any)["frostCaption"].firstMatch.frame
        let yearly = app.staticTexts["Yearly"].firstMatch.frame
        let first = app.staticTexts["Sky alerts for all your places"].firstMatch.frame
        let second = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "On Thursday, your three")).firstMatch.frame
        print("pro: close \(close.integral) title \(title.integral) yearly \(yearly.integral) facts \(first.integral) \(second.integral) not now \(notNow.frame.integral)")
        XCTAssertGreaterThanOrEqual(title.minY, close.maxY, "the title is under the close button")
        XCTAssertLessThanOrEqual(title.minY, close.maxY + 32, "the title starts \(Int(title.minY - close.maxY)) pt under the close button")
        XCTAssertLessThan(yearly.maxY, first.minY, "the prices come before the facts")
        XCTAssertFalse(second.isEmpty, "no second fact")
        XCTAssertLessThanOrEqual(second.maxY, notNow.frame.minY - 24, "the second fact is not clear above Not now")
    }
}
