import XCTest

/// The plan's page once its forecast has turned bad (`-tripfixture`, `-skyfixture trip`). Each step keeps a picture.
@MainActor final class TripWatchUITests: XCTestCase {
    private func keep(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func open(_ more: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-osmfixture", "-tripfixture", "-skyfixture", "trip", "-social", "-nowatched"] + more
        app.launch()
        let plans = app.buttons["Plans"].firstMatch; XCTAssertTrue(plans.waitForExistence(timeout: 120)); plans.tap()
        let row = app.staticTexts["East Peak"].firstMatch; XCTAssertTrue(row.waitForExistence(timeout: 10)); row.tap()
        XCTAssertTrue(app.staticTexts["tripNews"].waitForExistence(timeout: 20), "the change is not said")
        sleep(3)
        return app
    }
    private var move: NSPredicate { NSPredicate(format: "label BEGINSWITH 'Move to '") }
    private var upsell: String { "Get told, and see a better time, with Pro" }

    func testProHost() {
        let app = open(["-pro"]); keep("pro host")
        XCTAssertTrue(app.staticTexts["tripNews"].label.contains("looks better"))
        let button = app.buttons.matching(move).firstMatch; XCTAssertTrue(button.exists); XCTAssertFalse(app.buttons[upsell].exists)
        button.tap()
        XCTAssertTrue(app.staticTexts["tripNews"].waitForNonExistence(timeout: 10), "moved to a good hour, nothing left to say"); sleep(2); keep("pro host moved")
    }
    func testFreeHost() {
        let app = open(["-notpro"]); keep("free host")
        XCTAssertFalse(app.staticTexts["tripNews"].label.contains("looks better")); XCTAssertFalse(app.buttons.matching(move).firstMatch.exists)
        app.buttons[upsell].tap()
        XCTAssertTrue(app.staticTexts["Cursive Pro"].waitForExistence(timeout: 20)); keep("free host paywall")
    }
    func testGuest() {
        let app = open(["-pro", "-tripguest"]); keep("guest")
        XCTAssertFalse(app.buttons.matching(move).firstMatch.exists, "a guest can move it")
    }
    func testLargestText() {
        let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        for (name, args) in [("largest pro", ["-pro"]), ("largest free", ["-notpro"])] {
            let app = open(args + large); keep(name)
            // Down to the whole of what can be tapped, and a picture at each step.
            let last = args == ["-pro"] ? app.buttons.matching(move).firstMatch : app.buttons[upsell]
            let bar = app.buttons["Go"].firstMatch
            for step in 1...6 where !(last.exists && last.frame.maxY < bar.frame.minY) {
                app.swipeUp(velocity: .slow); sleep(1); keep("\(name) lower \(step)")
            }
            XCTAssertTrue(last.exists && last.frame.maxY < bar.frame.minY, "\(name): never clear of the bar")
            app.terminate()
        }
    }
}
