import XCTest

/// The plan keeps the wish (coordinator's photos, a97094c): "a peak above the clouds" with the good hour tomorrow at 8:00
/// gives a plan for tomorrow, whatever the clock says today, whether the forecast and drive come at once or late.
/// Real taps: Use this time as soon as it is there, then hold Make the plan.
@MainActor final class WishTimeTests: XCTestCase {
    private func shoot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }

    private func run(clock: String, slow: Int) {
        let app = XCUIApplication()
        app.launchArguments = ["-open", "a peak above the clouds", "-osmfixture", "-peaks", "-skyfixed", "-drive", "72", "-clock", clock, "-slow", "\(slow)", "-screen", "sky"]
        app.launch()
        let use = app.buttons["Use this time"].firstMatch
        XCTAssertTrue(use.waitForExistence(timeout: 120), "no sky screen")
        use.tap()
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: .now)!.formatted(.dateTime.weekday(.wide))
        let time = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", tomorrow)).firstMatch
        XCTAssertTrue(time.waitForExistence(timeout: 10), "the builder is not on \(tomorrow) at \(clock), slow \(slow)")
        XCTAssertTrue(time.label.contains("8:00"), time.label)
        // After the forecast and the drive have come, it still keeps the wish.
        sleep(UInt32(slow + 3))
        XCTAssertTrue(time.exists && time.label.contains("8:00"), "moved off the wish at \(clock), slow \(slow)")
        XCTAssertFalse(app.staticTexts["moved"].exists)
        shoot("builder \(clock) slow \(slow)")
        let make = app.buttons["Make the plan"].firstMatch
        XCTAssertTrue(make.waitForExistence(timeout: 5))
        make.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Invite friends"].firstMatch.waitForExistence(timeout: 60) || app.buttons["Send"].firstMatch.waitForExistence(timeout: 5), "no plan made")
        if app.buttons["Ticket"].firstMatch.exists { app.buttons["Ticket"].firstMatch.tap() }
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", tomorrow)).firstMatch.waitForExistence(timeout: 10), "the plan is not for \(tomorrow)")
        shoot("plan \(clock) slow \(slow)")
    }

    func testMorningFast() { run(clock: "8:53", slow: 0) }
    func testAfternoonSlow() { run(clock: "15:40", slow: 6) }
    func testAfternoonFast() { run(clock: "15:40", slow: 0) }
    func testEveningSlow() { run(clock: "21:00", slow: 6) }
}
