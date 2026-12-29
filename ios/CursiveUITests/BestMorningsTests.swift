import XCTest

/// Best mornings on the debug fixture: from Home, near you, in another town, a far morning planned to the end, nothing good, no
/// forecast, and at the largest text. Everybody sees every morning: the one that was free and the rest "for members" are gone.
@MainActor final class BestMorningsUITests: XCTestCase {
    private func open(_ mode: String = "near", _ args: [String] = ["-screen", "mornings"]) -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = FloatingBarTests.set + ["-mornings", mode, "-clock", "16:00"] + args; app.launch(); return app
    }
    private func label(_ e: XCUIElement, _ format: String, _ value: String, within: Double = 10) {
        expectation(for: NSPredicate(format: "label \(format) %@", value), evaluatedWith: e); waitForExpectations(timeout: within)
    }
    /// So many days from today, as the page writes its days: "Wed 30".
    private func date(_ days: Int) -> Date { Calendar.current.date(byAdding: .day, value: days, to: .now)! }
    private func disc(_ app: XCUIApplication, _ days: Int) -> XCUIElement {
        app.buttons.matching(identifier: "day").matching(NSPredicate(format: "label BEGINSWITH %@", date(days).formatted(.dateTime.weekday(.abbreviated).day()) + ",")).firstMatch
    }

    /// The best one large, the days under it change it, and its heading leads to all of them.
    func testHomeLeadsToThem() {
        let app = open("near", []), morning = app.buttons["morning"].firstMatch
        XCTAssertTrue(morning.waitForExistence(timeout: 30), "no morning on Home")
        XCTAssertTrue(morning.label.hasPrefix("East Peak"), morning.label); XCTAssertTrue(morning.label.contains("Fog likely below"), morning.label)
        let other = app.buttons.matching(identifier: "day").matching(NSPredicate(format: "label CONTAINS 'Mount Diablo'")).firstMatch
        XCTAssertTrue(other.exists, "Mount Diablo's day is not in the row"); other.tap()
        label(morning, "BEGINSWITH", "Mount Diablo")
        XCTAssertTrue(other.isSelected, "the day touched is not marked"); picture("another day on Home")
        app.buttons["allMornings"].firstMatch.tap()
        XCTAssertTrue(app.buttons["morningFirst"].firstMatch.waitForExistence(timeout: 10), "the heading leads nowhere")
    }

    /// A swipe across the picture brings the next day, a swipe back the one before, and the day in the row goes along.
    func testASwipeTurnsTheDay() {
        let app = open("near", []), morning = app.buttons["morning"].firstMatch
        XCTAssertTrue(morning.waitForExistence(timeout: 30), "no morning on Home")
        let days = app.buttons.matching(identifier: "day"), first = morning.label
        let chosen = { days.allElementsBoundByIndex.firstIndex { $0.isSelected } }
        let begin = try! XCTUnwrap(chosen(), "no day is marked")
        func swipe(_ from: Double, _ to: Double) {
            app.coordinate(withNormalizedOffset: CGVector(dx: from, dy: 0.26)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: to, dy: 0.26)))
        }
        swipe(0.85, 0.2); label(morning, "!=", first); XCTAssertEqual(chosen(), begin + 1, "not the day after"); picture("the next day")
        swipe(0.2, 0.85); label(morning, "==", first); XCTAssertEqual(chosen(), begin, "not back again")
        // Up and down it is still the page that moves.
        app.swipeUp(); XCTAssertEqual(morning.label, first)
    }

    func testNobodySeesLess() {
        let app = open("near", ["-screen", "mornings", "-notpro"])
        XCTAssertTrue(app.buttons["morningFirst"].firstMatch.waitForExistence(timeout: 30), "no mornings")
        XCTAssertGreaterThanOrEqual(app.buttons.matching(identifier: "day").count, 9, "days are missing")
        XCTAssertTrue(app.buttons["morningRow"].firstMatch.exists, "only one morning of the day")
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'for members'")).firstMatch.exists)
    }

    /// The towns come from Apple's maps, so this one needs a network; what is found there is made up.
    func testAnotherTown() throws {
        let app = open(), town = app.buttons["town"].firstMatch
        XCTAssertTrue(app.buttons["morningFirst"].firstMatch.waitForExistence(timeout: 30), "no mornings"); town.tap()
        let field = app.textFields["townField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no field for a town")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the field is not ready"); field.typeText("Denver")
        let denver = app.buttons.matching(identifier: "town").matching(NSPredicate(format: "label BEGINSWITH 'Denver, '")).firstMatch
        if !denver.waitForExistence(timeout: 10) { try XCTSkipIf(app.staticTexts["No connection. Try again when you’re online."].exists, "no network"); return XCTFail("Denver is not offered") }
        denver.tap()
        let first = app.buttons["morningFirst"].firstMatch
        label(first, "BEGINSWITH", "Green Mountain"); picture("Denver")
        XCTAssertEqual(town.label, "Denver"); XCTAssertTrue(app.staticTexts["Denver time"].exists, "nothing says whose clock it is")
    }

    func testARowOpensItsPlace() {
        let app = open(), row = app.buttons.matching(identifier: "morningRow").matching(NSPredicate(format: "label CONTAINS 'Mount Davidson'")).firstMatch
        XCTAssertTrue(app.buttons["morningFirst"].firstMatch.waitForExistence(timeout: 30), "no mornings")
        for _ in 0..<4 where !(row.exists && row.isHittable) { app.swipeUp() }
        row.tap()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 10), "no place page"); picture("the place")
        XCTAssertTrue(app.staticTexts["Mount Davidson"].firstMatch.exists, "another place opened")
    }

    /// A morning six days ahead can be planned: the place, the light of the day, the plan and the ticket are all for that day and hour.
    func testAFarMorningIsPlanned() {
        continueAfterFailure = false
        let app = open(), first = app.buttons["morningFirst"].firstMatch, day = date(6).formatted(.dateTime.weekday(.wide))
        XCTAssertTrue(first.waitForExistence(timeout: 30), "no mornings")
        disc(app, 6).tap(); label(first, "BEGINSWITH", "Muir Beach Overlook"); first.tap()
        let light = app.buttons["daylight"].firstMatch
        XCTAssertTrue(light.waitForExistence(timeout: 10), "no place page")
        XCTAssertTrue(light.label.hasPrefix(day + ", "), "the place is for \(light.label), not \(day)")
        // "Monday, 7:25 AM": iOS writes a narrow space before AM, the light of the day a common one.
        let hour = light.label.components(separatedBy: ", ")[1].replacingOccurrences(of: "\u{202F}", with: " ")
        light.tap()
        let clock = app.staticTexts["frostCaption"].firstMatch
        XCTAssertTrue(clock.waitForExistence(timeout: 10), "no light of the day"); label(clock, "==", hour); picture("its light")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", day + ",")).firstMatch.isSelected, "\(day) is not the day chosen")
        app.buttons["Use this time"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 10)); app.buttons["Plan it"].firstMatch.tap()
        let time = app.buttons["planTime"].firstMatch
        XCTAssertTrue(time.waitForExistence(timeout: 10), "the plan did not open")
        XCTAssertTrue(time.label.replacingOccurrences(of: "\u{202F}", with: " ").hasPrefix("\(day), \(hour)"), "the plan is for \(time.label)")
        app.buttons["Make plan"].firstMatch.tap()
        let when = app.staticTexts["ticketWhen"].firstMatch
        XCTAssertTrue(when.waitForExistence(timeout: 20), "no ticket"); picture("its ticket")
        XCTAssertTrue(when.label.hasPrefix(day), "the ticket is for \(when.label)")
    }

    /// Cloud every day: Home says it is the least cloudy one, and no day promises more than that.
    func testNothingGood() {
        let app = open("cloudy", []), morning = app.buttons["morning"].firstMatch
        XCTAssertTrue(morning.waitForExistence(timeout: 30), "nothing on Home"); XCTAssertTrue(morning.label.contains("Least cloudy"), morning.label)
        app.buttons["allMornings"].firstMatch.tap()
        XCTAssertTrue(app.buttons["morningFirst"].firstMatch.waitForExistence(timeout: 10), "the page is empty"); picture("cloudy")
        for l in app.buttons.matching(identifier: "day").allElementsBoundByIndex.map(\.label) {
            XCTAssertFalse(["Fog likely below", "Colorful sky possible", "Clear sky"].contains { l.contains($0) }, "a cloudy day promises: \(l)")
        }
        app.buttons["Sunrise"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["nothing"].firstMatch.waitForExistence(timeout: 5), "nothing says that no sunrise stands out")
    }

    func testNoForecast() {
        let app = open("nosky")
        XCTAssertTrue(app.staticTexts["morningsStopped"].firstMatch.waitForExistence(timeout: 30), "nothing says what is wrong")
        let again = app.buttons["Try again"].firstMatch
        XCTAssertTrue(again.exists, "no way to try again"); XCTAssertGreaterThanOrEqual(again.frame.height, 43.9); picture("no forecast")
        again.tap()
        XCTAssertTrue(app.staticTexts["morningsStopped"].firstMatch.waitForExistence(timeout: 10), "after another try the page says nothing")
    }

    /// The days stay side by side and scroll, every word whole, and the first morning can still be opened. (Edges and targets
    /// at this size: `LayoutTests.test06MorningsLargest`.)
    func testLargestText() {
        let app = open("near", ["-screen", "mornings"] + LayoutTests.largest), first = app.buttons["morningFirst"].firstMatch
        XCTAssertTrue(app.buttons["day"].firstMatch.waitForExistence(timeout: 30), "no days")
        let days = app.buttons.matching(identifier: "day").allElementsBoundByIndex.prefix(2).map(\.frame)
        XCTAssertEqual(days[0].minY, days[1].minY, accuracy: 1); XCTAssertGreaterThan(days[0].width, 100, "a day's name is squeezed"); picture("largest")
        for _ in 0..<8 where !(first.exists && first.isHittable && first.frame.maxY < app.windows.firstMatch.frame.maxY) { app.swipeUp(velocity: .slow) }
        picture("largest, the first one"); first.tap()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 10), "it does not open")
    }
}
