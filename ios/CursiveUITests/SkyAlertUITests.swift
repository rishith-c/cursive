import StoreKitTest
import XCTest

/// docs/brief-v1.md 5B on the simulator: the switch, iOS's question, a real message on the Lock Screen, and the plan it
/// opens in an app that is not running. Needs notifications not yet asked: uninstall the app before the run. The two tests
/// that wait for a real message take over a minute.
@MainActor final class SkyAlertUITests: XCTestCase {
    private let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private let place = ["-open", "A peak above the clouds", "-osmfixture", "-peaks", "-skyfixture", "tomorrow", "-clock", "16:00", "-drive", "68", "-notpro", "-nowatched"]
    override func setUp() async throws { continueAfterFailure = false }

    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    /// Answers iOS's own questions; true when one about notifications was answered.
    @discardableResult private func answer(_ notifications: String, wait: Double = 5) -> Bool {
        let ask = home.alerts.containing(NSPredicate(format: "label CONTAINS 'Notifications'")).firstMatch
        guard ask.waitForExistence(timeout: wait) else { return false }
        shot("asked"); ask.buttons[notifications].firstMatch.tap(); return true
    }
    private func open(_ args: [String]) -> XCUIApplication {
        let app = Trip.open(["-doorless", "-noaccount"] + args), location = home.buttons["Allow While Using App"].firstMatch
        if location.waitForExistence(timeout: 3) { location.tap() }
        return app
    }
    /// The switch on a place's page, brought clear of the foot.
    private func theSwitch(_ app: XCUIApplication) -> XCUIElement {
        let s = app.switches["skySwitch"].firstMatch
        XCTAssertTrue(s.waitForExistence(timeout: 60), "no switch on the place page")
        Trip.lift(s, over: app.otherElements["actionBar"].firstMatch, in: app); return s
    }
    private func value(_ s: XCUIElement, _ is_: String, _ seconds: Double = 5) -> Bool { Trip.until(s, "value == '\(is_)'", seconds) }
    /// Lines that end a page are read again at each step down it; whatever is cut, covered or runs out is a problem.
    private func look(_ app: XCUIApplication, _ name: String, until done: () -> Bool) -> [String] {
        var problems: [String] = []
        for step in 0..<14 {
            sleep(1)   // the page comes to rest
            let picture = XCUIScreen.main.screenshot(); shot("\(name) \(step)"); problems += LargestTextTests.problems(app, picture, step: step)
            if done() { return problems }
            let start = app.scrollViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.7))
            start.press(forDuration: 0.01, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -300)))
        }
        return problems + ["the end of the page never came clear"]
    }

    // MARK: A real message

    /// Before the tests that allow notifications too: tests go by their names, and iOS asks only once.
    func testAMessageComesAndOpensItsPlan() {
        let app = open(place + ["-screen", "place", "-alertsoon", "30"]), s = theSwitch(app)
        XCTAssertFalse(home.alerts.firstMatch.exists, "iOS asked before the tap"); shot("switch off")
        XCTAssertEqual(s.value as? String, "0"); XCTAssertTrue(s.label.contains("At 7 PM the evening before, if it looks good"), "nothing says what it does: \(s.label)"); s.tap()
        XCTAssertTrue(answer("Allow", wait: 30), "iOS did not ask")
        XCTAssertTrue(value(s, "1"), "the switch is not on"); XCTAssertTrue(Trip.until(s, "label CONTAINS 'At 7 PM'"), "nothing says what happens next: \(s.label)"); shot("switch on")
        app.terminate()
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
        let note = home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'East Peak, tomorrow'")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 60), "no message came"); shot("lock screen as it came")
        // Woken, so the clock and the message's age are now's: at rest the always-on screen is drawn minutes ahead. iOS may
        // by then have folded the message into "1 Notification" at the foot.
        XCUIDevice.shared.press(.home); sleep(1)
        if !note.isHittable { home.staticTexts["1 Notification"].firstMatch.tap(); XCTAssertTrue(Trip.until(note, "isHittable == true")) }
        shot("lock screen")
        let said = note.label.replacingOccurrences(of: "\u{202F}", with: " ")
        XCTAssertFalse(said.contains(" ago"), "an old message: \(said)"); XCTAssertTrue(said.contains("Fog below, clear above. Leave by "), said)
        XCTAssertEqual(app.state, .notRunning, "the app was still running")
        note.tap()
        let open = home.buttons["Open"].firstMatch; if open.waitForExistence(timeout: 2) { open.tap() }
        let name = app.staticTexts["ticketName"].firstMatch, when = app.staticTexts["ticketWhen"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 60), "the tap did not open a plan"); shot("plan"); XCTAssertEqual(name.label, "East Peak")
        // The ticket is for tomorrow, as the message says, and gives its times.
        XCTAssertTrue(when.label.hasPrefix(Trip.weekday(1)), "the ticket is not for tomorrow: \(when.label)")
        let leave = Trip.minutes(said.components(separatedBy: "Leave by ")[1]), at = Trip.minutes(said.components(separatedBy: "tomorrow ")[1])
        XCTAssertNotNil(leave, said); XCTAssertNotNil(at, said)
        XCTAssertEqual(Trip.minutes(Trip.text(app, "Leave ").label), leave, "another time to leave than the message said")
        // The hour stands beside the day, or is the light's own: the page names the sun for a time within its two minutes.
        let signs = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH 'AM' AND NOT label BEGINSWITH 'Leave ' AND NOT label BEGINSWITH 'Arrive '"))
        let lights = [when.label] + signs.allElementsBoundByIndex.map(\.label)
        XCTAssertTrue(lights.compactMap(Trip.minutes).contains { abs($0 - (at ?? -9)) <= 3 }, "the message's hour is not on the ticket: \(lights), \(said)")
        // The plan is kept, and closing it shows it on Plans.
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(Trip.line(app, "East Peak").waitForExistence(timeout: 10), "the plan is not on Plans"); shot("plans")
    }

    /// Thursday's message opens the weekend: one good place is one pick, never the same place again, and a line says that there
    /// is another one. The made-up week ends before the next message's weekend on a Friday and a Saturday.
    func testTheWeekend() throws {
        try XCTSkipIf([6, 7].contains(Calendar.current.component(.weekday, from: .now)), "the made-up week holds no whole weekend after next Thursday")
        // A purchase left by another test would make this phone a member's.
        try ProPriceTests.shop().clearTransactions()
        // Home first, so its places are kept for the weekend: two of them stand high enough for the fog.
        let first = open(["-osmfixture"]), near = first.descendants(matching: .any)["nearby"].firstMatch
        XCTAssertTrue(first.buttons["search"].firstMatch.waitForExistence(timeout: 60))
        for _ in 0..<4 where !near.waitForExistence(timeout: 5) { first.swipeUp() }
        XCTAssertTrue(near.exists, "Home has no places"); first.terminate()
        var args = place; args[args.firstIndex(of: "tomorrow")!] = "weekend"
        let app = open(args + ["-screen", "place", "-alertsoon", "15"]), s = theSwitch(app)
        s.tap(); answer("Allow"); XCTAssertTrue(value(s, "1"), "the switch is not on"); sleep(2)   // the messages are being written
        app.terminate()
        let note = home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'East Peak, Saturday'")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 40), "no weekend message"); shot("weekend message"); note.tap()
        XCTAssertTrue(app.staticTexts["This weekend"].firstMatch.waitForExistence(timeout: 60)); shot("weekend")
        sleep(1)   // the page has risen: only what is seen counts, not Home or Plans under it
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'East Peak'")).allElementsBoundByIndex.filter(\.isHittable).count, 1, "one place more than once")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'One more this weekend'")).firstMatch.exists, "the nearby pick is not offered")
        Trip.line(app, "East Peak").tap()
        XCTAssertTrue(app.staticTexts["ticketName"].firstMatch.waitForExistence(timeout: 20), "the pick has no plan")
    }

    // MARK: The weekend's page

    /// The weekend page with `n` places: nothing is cut or covered down to its last line, `last`.
    private func weekend(_ n: Int, _ who: String, largest: Bool = false, lead: String = "East Peak", last: String) -> XCUIApplication {
        let app = open(["-osmfixture", "-weekend", "\(n)", who] + (largest ? LargestTextTests.largest : []))
        let title = app.staticTexts["This weekend"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 60), "no weekend page")
        XCTAssertTrue(Trip.line(app, lead).exists, "\(lead) does not lead")
        // Its photo can be a dark wood.
        sleep(2); let reads = Drawn(app, "weekend title \(n)", in: self).reads(title.frame); XCTAssertGreaterThanOrEqual(reads, 4.5, "the title reads at \(reads):1 on its photo")
        let end = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", last)).firstMatch; XCTAssertTrue(end.exists, "no '\(last)'")
        let foot = app.windows.firstMatch.frame.maxY - 24
        XCTAssertEqual(look(app, "weekend \(n) \(who)\(largest ? " largest" : "")") { end.frame.maxY <= foot }, [])
        return app
    }
    func testThreePlaces() {
        let app = weekend(3, "-pro", last: "Battery Spencer")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Just '")).firstMatch.exists, "three are not few")
        Trip.line(app, "Muir Beach").tap(); let name = app.staticTexts["ticketName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 20), "the second pick has no plan"); XCTAssertEqual(name.label, "Muir Beach")
    }
    func testThreePlacesAtTheLargestText() { _ = weekend(3, "-pro", largest: true, last: "Battery Spencer") }
    /// A good Friday told with them comes first and is not counted with the weekend's.
    func testAFridayBeforeThem() { _ = weekend(4, "-pro", lead: "Mount Diablo", last: "Battery Spencer") }
    func testJustTwo() { _ = weekend(2, "-pro", last: "Just two this weekend") }
    func testJustOne() { XCTAssertFalse(weekend(1, "-notpro", last: "Just one this weekend").buttons.matching(NSPredicate(format: "label CONTAINS 'See membership'")).firstMatch.exists, "a membership is offered for nothing") }
    /// Without a membership the best one is shown, and one line says how many more there are and leads to the prices.
    func testTheOthersAreForMembers() {
        let app = weekend(3, "-notpro", last: "Two more this weekend")
        for name in ["Muir Beach", "Battery Spencer"] { XCTAssertFalse(Trip.line(app, name).exists, "\(name) is given away") }
        let more = Trip.line(app, "Two more this weekend"); XCTAssertTrue(more.label.contains("See membership"), more.label); XCTAssertGreaterThanOrEqual(more.frame.height, 44); more.tap()
        XCTAssertTrue(app.staticTexts["prices"].firstMatch.waitForExistence(timeout: 10), "it does not lead to the prices")
    }
    func testTheOthersAreForMembersAtTheLargestText() { _ = weekend(3, "-notpro", largest: true, last: "Two more this weekend") }

    // MARK: The place's page

    /// The place page down to its switch: nothing cut or covered, and the switch clear of the foot.
    private func placePage(_ name: String, _ extra: [String]) {
        let app = open(place + ["-screen", "place"] + extra), s = app.switches["skySwitch"].firstMatch
        XCTAssertTrue(s.waitForExistence(timeout: 60), "no switch"); XCTAssertGreaterThanOrEqual(s.frame.height, 44)
        let foot = app.otherElements["actionBar"].firstMatch.frame.minY
        XCTAssertEqual(look(app, "place \(name)") { s.frame.maxY <= foot }, [])
    }
    func testThePlacePage() { placePage("normal", []) }
    func testThePlacePageAtTheLargestText() { placePage("largest", LargestTextTests.largest) }

    /// Who took the photo and where to report a mistake stand behind the small mark, clear of the name, and nowhere on the
    /// page; whose data the place is stands there too, and in one small line at the page's foot.
    func testThePlacesMark() {
        let app = open(place + ["-screen", "place"]), mark = app.buttons["creditMark"].firstMatch
        XCTAssertTrue(mark.waitForExistence(timeout: 60), "no mark"); shot("mark")
        // "About this photo"; before the photo has come, "About this place".
        XCTAssertTrue(mark.label.hasPrefix("About this"), "read as the photo it stands on: \(mark.label)")
        XCTAssertGreaterThanOrEqual(min(mark.frame.width, mark.frame.height), 43.5)
        let name = app.staticTexts["East Peak"].firstMatch; XCTAssertTrue(name.exists); XCTAssertFalse(mark.frame.intersects(name.frame), "the mark stands on the name")
        for s in ["Photo:", "CC BY", "Report a problem"] {
            XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch.exists, "'\(s)' stands on the page")
        }
        XCTAssertTrue(app.descendants(matching: .any)["© OpenStreetMap"].firstMatch.exists, "the page does not say whose places these are")
        mark.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Report a problem with this place"].firstMatch.waitForExistence(timeout: 10), "the mark opens nothing"); shot("mark opened")
        XCTAssertTrue(app.descendants(matching: .any)["Place data © OpenStreetMap contributors"].firstMatch.exists)
    }

    /// Without a membership one place is watched: the second one shows the prices, and its switch stays off.
    func testTheSecondPlaceShowsThePrices() {
        let app = open(place + ["-screen", "results"]), rows = app.buttons.matching(identifier: "resultRow")
        XCTAssertTrue(rows.element(boundBy: 1).waitForExistence(timeout: 60), "no two answers")
        rows.element(boundBy: 0).tap(); let one = theSwitch(app)
        // When to go and its light come first; then the switch.
        XCTAssertGreaterThan(one.frame.minY, app.buttons["daylight"].firstMatch.frame.minY)
        one.tap(); answer("Allow"); XCTAssertTrue(value(one, "1"), "the first place is not watched")
        app.buttons["Back"].firstMatch.tap()
        let second = rows.element(boundBy: 1); XCTAssertTrue(Trip.until(second, "exists == true"))
        for _ in 0..<4 where !second.isHittable { app.swipeUp(velocity: .slow) }
        second.tap(); let two = theSwitch(app); two.tap()
        XCTAssertTrue(app.staticTexts["prices"].firstMatch.waitForExistence(timeout: 10), "the second place did not show the prices"); shot("second place")
        app.buttons["notNow"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["prices"].firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(value(two, "0"), "it is on without a membership")
    }

    // MARK: Settings

    /// Every saved place has its switch in Settings, under Sky alerts (they stood on Saved before).
    private func saved(_ name: String, _ screen: String, _ extra: [String]) {
        let app = open(["-osmfixture", "-places", "2", "-notpro", "-nowatched", "-skyfixture", "tomorrow", "-tab", "You", "-screen", screen] + extra)
        if screen == "settings" {
            let row = app.buttons["Sky alerts"].firstMatch; XCTAssertTrue(row.waitForExistence(timeout: 60), "no Sky alerts in Settings"); XCTAssertGreaterThanOrEqual(row.frame.height, 44)
            for _ in 0..<5 where !row.isHittable { app.swipeUp(velocity: .slow) }
            row.tap()
        }
        let all = app.switches.matching(identifier: "skySwitch"), one = all.element(boundBy: 0), two = all.element(boundBy: 1)
        XCTAssertTrue(two.waitForExistence(timeout: 60), "not a switch for each saved place"); XCTAssertEqual(all.count, 2); shot("alerts \(name)")
        for s in [one, two] { XCTAssertGreaterThanOrEqual(s.frame.height, 44) }
        for place in ["East Peak", "Mount Davidson"] { XCTAssertTrue(app.switches.matching(NSPredicate(format: "label CONTAINS %@", place)).firstMatch.exists, "no switch is named \(place)") }
        one.tap(); answer("Allow"); XCTAssertTrue(value(one, "1"), "the first place is not watched"); shot("alerts \(name) one on")
        for _ in 0..<6 where !two.isHittable { app.swipeUp(velocity: .slow) }
        two.tap()
        XCTAssertTrue(app.staticTexts["prices"].firstMatch.waitForExistence(timeout: 10), "the second place did not show the prices")
        app.buttons["notNow"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["prices"].firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(value(two, "0"), "it is on without a membership")
    }
    func testSaved() { saved("normal", "settings", []) }
    func testSavedAtTheLargestText() { saved("largest", "alerts", LargestTextTests.largest) }

    /// Set TEST_RUNNER_REFUSE=1 and uninstall the app first: iOS asks only once.
    func testRefused() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["REFUSE"] == "1", "set TEST_RUNNER_REFUSE=1")
        let app = open(place + ["-screen", "place"]), s = theSwitch(app); s.tap()
        XCTAssertTrue(answer("Don’t Allow", wait: 30), "iOS did not ask")
        XCTAssertTrue(app.staticTexts["skyRefused"].waitForExistence(timeout: 5), "nothing says notifications are off")
        XCTAssertTrue(value(s, "0"), "it is on, and no message can come")
        let settings = app.buttons["Open Settings"].firstMatch; Trip.lift(settings, over: app.otherElements["actionBar"].firstMatch, in: app); shot("refused")
        XCTAssertTrue(settings.isHittable, "no way to Settings")
    }
}
