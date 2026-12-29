import XCTest

/// Looking a place up by name, from Home to its page and back (Mario, 2026-12-29: "allow to search places up in cursive").
/// The names come from Apple's maps and our own server, so these need a network.
@MainActor final class SearchUITests: XCTestCase {
    private func shoot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func open(_ more: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        // Not on the fixed places: with those the search asks nobody else.
        app.launchArguments = ["-noaccount", "-skyfixture", "good", "-pro"] + more
        app.launch()
        let pill = app.buttons["search"].firstMatch
        XCTAssertTrue(pill.waitForExistence(timeout: 60), "no way to search on Home"); pill.tap()
        XCTAssertTrue(app.textFields["searchField"].waitForExistence(timeout: 5), "no field")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the keyboard did not come")
        return app
    }
    private func type(_ app: XCUIApplication, _ words: String) {
        let clear = app.buttons["clear"].firstMatch
        if clear.exists { clear.tap() }
        app.textFields["searchField"].typeText(words)
    }

    func testAPlaceByItsName() {
        let app = open()
        XCTAssertGreaterThanOrEqual(app.buttons.matching(identifier: "idea").count, 3, "nothing to start with")
        type(app, "half dome")
        let hit = app.buttons.matching(identifier: "hit").firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: 15), "Half Dome was not found")
        XCTAssertTrue(hit.label.contains("Half Dome"), hit.label)
        shoot("half dome")
        hit.tap()
        XCTAssertTrue(app.staticTexts["Half Dome"].firstMatch.waitForExistence(timeout: 15), "its page did not open")
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 20))
        // The way there is several hours by car: the walk at its end was once taken for the drive, and it said one minute.
        let drive = app.buttons["Drive"].firstMatch
        XCTAssertTrue(drive.waitForExistence(timeout: 20))
        expectation(for: NSPredicate(format: "value CONTAINS 'h'"), evaluatedWith: drive); waitForExpectations(timeout: 25)
        shoot("the place")
        // Either maps app can show the way.
        app.buttons["Directions"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Apple Maps"].firstMatch.waitForExistence(timeout: 5)); XCTAssertTrue(app.buttons["Google Maps"].firstMatch.exists)
        shoot("directions")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
        app.buttons["Back"].firstMatch.tap()
        // Back in the list with the words still there; afterwards it is among the recent ones.
        XCTAssertTrue(app.buttons["clear"].firstMatch.waitForExistence(timeout: 8)); XCTAssertEqual(app.textFields["searchField"].value as? String, "half dome")
        app.buttons["clear"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(identifier: "recent").firstMatch.waitForExistence(timeout: 5), "it was not kept"); shoot("recent")
        app.buttons["cancelSearch"].firstMatch.tap()
        XCTAssertTrue(app.buttons["search"].firstMatch.waitForExistence(timeout: 5), "Cancel did not lead home")
        XCTAssertFalse(app.keyboards.firstMatch.exists)
    }

    func testAWishInPlainWords() {
        let app = open()
        type(app, "quiet lake near tahoe")
        let wish = app.buttons["wish"].firstMatch
        XCTAssertTrue(wish.waitForExistence(timeout: 10), "the sentence was not understood")
        XCTAssertTrue(wish.label.localizedCaseInsensitiveContains("lake"), wish.label)
        _ = app.buttons.matching(identifier: "answer").firstMatch.waitForExistence(timeout: 20)
        shoot("a wish")
        app.typeText("\n")
        XCTAssertTrue(app.buttons.matching(identifier: "resultRow").firstMatch.waitForExistence(timeout: 40), "no places for it")
        shoot("its places")
    }

    func testAWorkoutInWords() {
        let app = open()
        type(app, "3 mile run")
        let row = app.buttons["wish"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10)); XCTAssertTrue(row.label.contains("3"), row.label)
        row.tap()
        XCTAssertTrue(app.buttons["Start"].firstMatch.waitForExistence(timeout: 15), "the run did not open"); shoot("a run")
    }

    /// Going out, not eating out: no kitchens and shops in the list (Mario, 2026-12-29).
    func testOnlyPlacesToGoOut() {
        let app = open()
        for words in ["pizza", "starbucks"] {
            type(app, words); sleep(4)
            let hits = app.buttons.matching(identifier: "hit").allElementsBoundByIndex.map(\.label)
            for h in hits { XCTAssertNil(h.range(of: "\\b(pizza|pizzeria|restaurant|coffee|starbucks|kitchen|grill)\\b", options: [.regularExpression, .caseInsensitive]), h) }
        }
        type(app, "qwrtzp")
        XCTAssertTrue(app.staticTexts["No place by that name"].firstMatch.waitForExistence(timeout: 12)); shoot("nothing")
    }

    func testAFarPlaceHasItsOwnClock() {
        let app = open()
        type(app, "mount fuji")
        let hit = app.buttons.matching(NSPredicate(format: "identifier == 'hit' AND label CONTAINS 'Japan'")).firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: 15), "Mount Fuji was not found"); hit.tap()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 25))
        XCTAssertTrue(app.staticTexts["localTime"].firstMatch.waitForExistence(timeout: 10), "whose time is it?")
        // In December the sun rises there before seven and sets before five.
        let light = app.buttons.matching(NSPredicate(format: "label IN {'Sunset', 'Sunrise'}")).firstMatch
        XCTAssertTrue(light.waitForExistence(timeout: 10))
        let hour = Int((light.value as? String ?? "").prefix { $0 != ":" }) ?? 0
        XCTAssertTrue((4...7).contains(hour), "\(light.label) \(light.value ?? "")")
        shoot("mount fuji")
    }
}
