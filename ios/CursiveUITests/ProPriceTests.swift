import StoreKitTest
import XCTest

/// The Pro page with the App Store's test products (CursiveTests/Cursive.storekit): waiting without "Loading" or a dash,
/// then every price and the trial as the products say, at the normal and the largest text, with nothing cut or covered.
@MainActor final class ProPriceTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = true }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }

    func testNormal() throws { try check("normal", []) }
    func testLargest() throws { try check("largest", LargestTextTests.largest) }

    private func check(_ size: String, _ args: [String]) throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "CursiveTests/Cursive.storekit")
        let session = try SKTestSession(contentsOf: file); session.resetToDefaultState(); session.clearTransactions(); session.disableDialogs = true
        let app = XCUIApplication(); app.launchArguments = ["-screen", "pro", "-notpro", "-slowstore"] + args; app.launch()
        let location = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow While Using App"].firstMatch
        if location.waitForExistence(timeout: 3) { location.tap(); app.terminate(); app.launch() }
        XCTAssertTrue(app.staticTexts["Cursive Pro"].firstMatch.waitForExistence(timeout: 120), "no Pro page")
        shot("pro \(size) waiting")
        let main = app.descendants(matching: .any)["actionMain"].firstMatch
        XCTAssertEqual(main.label, "Getting the prices")
        let before = app.staticTexts["Sky alerts for all your places"].firstMatch.frame.minY
        sleep(3); shot("pro \(size) waiting words")
        // On a simulator's first launch the test App Store starts late: Try again must then get the prices.
        let start = app.buttons["Start 7 days free"].firstMatch, again = app.buttons["Try again"].firstMatch
        if !start.waitForExistence(timeout: 25), again.exists { shot("pro \(size) no prices"); again.tap() }
        XCTAssertTrue(start.waitForExistence(timeout: 40), "the prices did not arrive")
        sleep(1); print("pro \(size): facts at \(before), then \(app.staticTexts["Sky alerts for all your places"].firstMatch.frame.minY)")
        XCTAssertTrue(app.staticTexts["$29.99"].exists); XCTAssertTrue(app.staticTexts["$4.99"].exists)
        let scroll = app.scrollViews.firstMatch
        var problems: [String] = []
        for step in 0..<14 {
            let picture = XCUIScreen.main.screenshot()
            shot("pro \(size) \(step)"); 
            // Once scrolled, the pinned title stands on paper: a price passing behind it is hidden, not under it.
            problems += LargestTextTests.problems(app, picture, step: step).filter { step == 0 || !$0.contains("'Cursive Pro'") }
            let last = app.buttons["Privacy"].firstMatch
            if last.isHittable, last.frame.maxY <= app.otherElements["actionBar"].firstMatch.frame.minY - 24 { break }
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.7))
            start.press(forDuration: 0.01, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -300))); sleep(1)
        }
        XCTAssertLessThanOrEqual(app.buttons["Privacy"].firstMatch.frame.maxY, app.otherElements["actionBar"].firstMatch.frame.minY - 24, "the last row ends under the bar")
        XCTAssertEqual(problems, [])
    }
}
