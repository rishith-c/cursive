import XCTest

/// What the tests about plans share: the start, a tab by its name, a plan's line, and waiting for something to come true.
@MainActor enum Trip {
    /// Fixed places and a made-up sky, so nothing waits for the network.
    static let places = ["-noaccount", "-osmfixture", "-peaks", "-skyfixture", "good"]
    /// A plan made on the spot for tomorrow's good morning, with a drive of 68 minutes, and its ticket opened.
    static let ticket = ["-noaccount", "-osmfixture", "-peaks", "-skyfixture", "good", "-pro", "-open", "A peak above the clouds", "-drive", "68", "-screen", "ticket"]

    static func open(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = args; app.launch(); return app
    }
    /// A tab by its name, which goes on when something is new there: "Plans, new invitation".
    static func tab(_ app: XCUIApplication, _ name: String) {
        let b = app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", name, name + ",")).firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 60), "no \(name) tab"); b.tap()
    }
    /// A plan on Plans, which is read as one: its place, then when.
    static func line(_ app: XCUIApplication, _ place: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", place)).firstMatch }
    static func text(_ app: XCUIApplication, _ start: String) -> XCUIElement { app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }
    /// Waits until something about an element is so: "isHittable == true".
    static func until(_ e: XCUIElement, _ what: String, _ seconds: Double = 5) -> Bool {
        XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: what), object: e)], timeout: seconds) == .completed
    }
    /// Scrolls until all of it stands above the bar at the foot.
    static func lift(_ e: XCUIElement, over bar: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<14 where !(e.exists && e.frame.maxY <= bar.frame.minY) { app.swipeUp(velocity: .slow) }
    }
    static func weekday(_ ahead: Int) -> String { Calendar.current.date(byAdding: .day, value: ahead, to: .now)!.formatted(.dateTime.weekday(.wide)) }
    /// "10:25 AM" somewhere in it, in minutes.
    static func minutes(_ s: String) -> Int? {
        guard let m = s.replacingOccurrences(of: "\u{202F}", with: " ").firstMatch(of: /(\d+):(\d\d) ([AP])M/) else { return nil }
        return Int(m.1)! % 12 * 60 + Int(m.2)! + (m.3 == "P" ? 720 : 0)
    }
}

/// Audit finding 2: the Plans tab never showed a plan. Every plan is there once, the next one says how long it is until
/// then, the last one can be brought clear of the bar, and a plan made on this phone is still there after a new start.
@MainActor final class PlansTabTests: XCTestCase {
    private func shoot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }

    /// Three plans at other places and days, once each. Only the next one, which leads the page, counts down.
    func testThreeDifferentPlans() {
        let app = Trip.open(Trip.places + ["-pro", "-planfixture"]); Trip.tab(app, "Plans")
        let names = ["East Peak", "Mount Davidson", "Rodeo Beach"]
        XCTAssertTrue(Trip.line(app, names[0]).waitForExistence(timeout: 10), "no plan on Plans")
        for name in names { XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).count, 1, "\(name) is not there once") }
        let whens = names.map { Trip.line(app, $0).label.replacingOccurrences(of: $0, with: "") }
        XCTAssertEqual(Set(whens).count, 3, "two plans say the same time: \(whens)")
        XCTAssertLessThan(Trip.line(app, names[0]).frame.minY, Trip.line(app, names[1]).frame.minY, "the next one does not lead")
        let left = app.staticTexts.matching(identifier: "countdown")
        XCTAssertEqual(left.count, 1, "one plan counts down, the next")
        XCTAssertTrue(left.firstMatch.label.hasPrefix("in "), "the countdown reads \(left.firstMatch.label)"); shoot("Plans fixture")
        // The last one is not left under the bar, whose names are whole targets.
        let bar = app.otherElements["tabBar"].firstMatch; Trip.lift(Trip.line(app, names[2]), over: bar, in: app)
        XCTAssertLessThanOrEqual(Trip.line(app, names[2]).frame.maxY, bar.frame.minY, "the last plan stays under the bar")
        for name in ["Home", "Plans", "You"] {
            let f = app.buttons[name].firstMatch.frame
            XCTAssertGreaterThanOrEqual(f.height, 44, name); XCTAssertGreaterThanOrEqual(f.width, 44, name)
        }
    }

    func testAMadePlanShowsAndOpens() {
        let make = Trip.open(Trip.ticket), name = make.staticTexts["ticketName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 60), "no plan was made")
        // The wish picks its place by the hour's sky, so it is read off the ticket.
        let place = name.label; make.terminate()

        let app = Trip.open(Trip.places + ["-pro", "-tab", "Plans"]), line = Trip.line(app, place)
        XCTAssertTrue(line.waitForExistence(timeout: 60), "\(place), the plan's place, is not on Plans")
        let left = app.staticTexts["countdown"].firstMatch
        XCTAssertTrue(left.exists, "no countdown"); XCTAssertTrue(left.label.hasPrefix("in "), "the countdown reads \(left.label)"); shoot("Plans with a plan")
        Trip.lift(line, over: app.otherElements["tabBar"].firstMatch, in: app); line.tap()
        let opened = app.staticTexts["ticketName"].firstMatch
        XCTAssertTrue(opened.waitForExistence(timeout: 10), "a tap did not open the plan"); XCTAssertEqual(opened.label, place)
    }

    /// Nothing planned: the page says so and leads to a place.
    func testNoPlans() {
        let app = Trip.open(Trip.places + ["-pro", "-noplans", "-tab", "Plans"])
        XCTAssertTrue(app.staticTexts["No plans yet"].firstMatch.waitForExistence(timeout: 60), "an empty page says nothing"); shoot("No plans")
        let find = app.buttons["Find a place"].firstMatch
        XCTAssertGreaterThanOrEqual(find.frame.height, 44); find.tap()
        XCTAssertTrue(app.buttons["search"].firstMatch.waitForExistence(timeout: 10), "it does not lead to the places")
    }
}
