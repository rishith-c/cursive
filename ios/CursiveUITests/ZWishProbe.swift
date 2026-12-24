import XCTest
@MainActor final class ZWishProbe: XCTestCase {
    func testWishes() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PROBE"] == "1")
        let app = XCUIApplication()
        app.launchArguments += ["-noaccount"]; app.launch()
        XCTAssertTrue(app.staticTexts["Today's gem"].firstMatch.waitForExistence(timeout: 120))
        sleep(10)
        let words = ["Above the clouds","A peak for sunset","Sunset at a lookout","A quiet beach","Sunrise by the ocean","A waterfall","Somewhere nobody goes","Easy and pretty"]
        print("WISHES " + words.filter { app.buttons[$0].firstMatch.exists }.joined(separator: " | "))
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = "top"; a.lifetime = .keepAlways; add(a)
        for i in 0..<3 { app.swipeUp(); sleep(2); let b = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); b.name = "down\(i)"; b.lifetime = .keepAlways; add(b) }
    }
}
