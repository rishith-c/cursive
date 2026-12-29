import XCTest

/// The plan keeps the wish (coordinator's photos, a97094c): "a peak above the clouds" with the good hour tomorrow at 8:00 gives
/// a plan for tomorrow at 8:00, whatever the clock says today, whether the forecast and the drive come at once or late.
/// Real taps: Use this time as soon as it is there, then Plan it, then Make plan.
@MainActor final class WishTimeTests: XCTestCase {
    private func run(clock: String, slow: Int) {
        let app = XCUIApplication()
        app.launchArguments = ["-doorless", "-noaccount", "-pro", "-open", "a peak above the clouds", "-osmfixture", "-peaks", "-skyfixed", "-drive", "72", "-clock", clock, "-slow", "\(slow)", "-screen", "sky"]
        app.launch()
        let use = app.buttons["Use this time"].firstMatch
        XCTAssertTrue(use.waitForExistence(timeout: 30), "no light of the day"); use.tap()
        // The place now speaks of that time. iOS may write a narrow space before AM.
        let wish = NSPredicate(format: "label BEGINSWITH 'Tomorrow, 8:00'")
        let light = app.buttons["daylight"].firstMatch
        XCTAssertTrue(light.waitForExistence(timeout: 10), "not back on the place")
        expectation(for: wish, evaluatedWith: light); waitForExpectations(timeout: 10)
        XCTAssertTrue(light.label.contains("Fog likely below"), "the fog of that very time is forgotten: \(light.label)")
        app.buttons["Plan it"].firstMatch.tap()
        let time = app.buttons["planTime"].firstMatch
        XCTAssertTrue(time.waitForExistence(timeout: 10), "the plan did not open")
        XCTAssertTrue(wish.evaluate(with: time), "the plan opens on \(time.label)")
        // After the forecast and the drive have come it still keeps the wish.
        XCTAssertFalse(app.staticTexts["moved"].waitForExistence(timeout: Double(slow + 3)), "moved off the wish")
        XCTAssertFalse(app.staticTexts["late"].exists)
        XCTAssertTrue(wish.evaluate(with: time), "it went to \(time.label)"); picture("the plan at \(clock), slow \(slow)")
        app.buttons["Make plan"].firstMatch.tap()
        let when = app.staticTexts["ticketWhen"].firstMatch
        XCTAssertTrue(when.waitForExistence(timeout: 20), "no plan made"); picture("the ticket at \(clock), slow \(slow)")
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: .now)!.formatted(.dateTime.weekday(.wide))
        XCTAssertTrue(when.label.hasPrefix(tomorrow), "the plan is for \(when.label), not \(tomorrow)")
    }

    /// The light of the day opens on the time the place's page names, also when that is no sunrise above the clouds. The page
    /// said "Saturday, 5:02 PM" and the light opened on this afternoon.
    func testTheLightOpensOnTheTimeOfThePage() {
        let app = XCUIApplication()
        app.launchArguments = ["-doorless", "-noaccount", "-pro", "-open", "a peak for sunset", "-osmfixture", "-peaks", "-skyfixture", "good", "-drive", "40", "-clock", "13:10", "-screen", "place"]
        app.launch()
        let named = app.staticTexts["trailWhen"].firstMatch, row = app.buttons["daylight"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30), "no place")
        // "Tomorrow, 4:58 PM, …": its time, as soon as the forecast has chosen the day.
        let time = { (s: String) in s.replacingOccurrences(of: "\u{202F}", with: " ").firstMatch(of: /[0-9]+:[0-9]+ [AP]M/).map { String($0.output) } }
        sleep(4)
        let said = time(named.exists ? named.label : row.label)
        XCTAssertNotNil(said, row.label); picture("the time of the page")
        row.tap()
        let clock = app.staticTexts["frostCaption"].firstMatch
        XCTAssertTrue(clock.waitForExistence(timeout: 10), "no light of the day"); sleep(2); picture("the light of that time")
        XCTAssertEqual(time(clock.label), said, "the light opens on another time than \(row.label)")
        // Every day of the forecast can be chosen: the page may say that the day after next is better.
        let days = app.buttons.matching(identifier: "lightDay")
        XCTAssertGreaterThanOrEqual(days.count, 4, "only \(days.count) days"); XCTAssertEqual(days.matching(NSPredicate(format: "selected == true")).count, 1)
        days.element(boundBy: 3).tap(); sleep(1)
        XCTAssertTrue(days.element(boundBy: 3).isSelected, "the day was not taken"); picture("another day")
        app.buttons["Back"].firstMatch.tap()
        // The sign of the sunset opens on the sunset.
        let sign = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sunset'")).firstMatch
        XCTAssertTrue(sign.waitForExistence(timeout: 10)); let set = time("\(sign.label) \(sign.value as? String ?? "")"); XCTAssertNotNil(set); sign.tap()
        XCTAssertTrue(clock.waitForExistence(timeout: 10)); sleep(2)
        XCTAssertEqual(time(clock.label), set)
    }

    func testMorningFast() { run(clock: "8:53", slow: 0) }
    func testAfternoonSlow() { run(clock: "15:40", slow: 6) }
    func testAfternoonFast() { run(clock: "15:40", slow: 0) }
    func testEveningSlow() { run(clock: "21:00", slow: 6) }
}
