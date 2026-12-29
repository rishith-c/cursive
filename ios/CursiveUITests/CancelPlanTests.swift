import XCTest

/// Cancelling a plan, from its page and from its row in Plans, with the invented plans of `-planfixture` and the people of
/// `-social` (no server); and the line for one that a friend called off (`-calledoff`). Each step keeps a picture.
@MainActor final class CancelPlanTests: XCTestCase {
    private func start(_ more: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        return Trip.open(Trip.places + ["-planfixture", "-pro", "-tab", "Plans"] + more)
    }
    private func shoot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func row(_ app: XCUIApplication, _ place: String) -> XCUIElement {
        let row = Trip.line(app, place); XCTAssertTrue(row.waitForExistence(timeout: 60), "\(place) is not on Plans"); return row
    }
    private func ticket(_ app: XCUIApplication, _ place: String) {
        row(app, place).tap()
        XCTAssertTrue(app.staticTexts["ticketName"].firstMatch.waitForExistence(timeout: 10), "the ticket did not open")
        XCTAssertTrue(Trip.until(app.buttons["Go"].firstMatch, "isHittable == true"), "no Go")
    }
    private func onPlans(_ app: XCUIApplication) -> Bool { app.buttons["Enter invite code"].firstMatch.waitForExistence(timeout: 10) }
    /// The question is up when its last answer can be tapped.
    private func asked(_ app: XCUIApplication) -> XCUIElement {
        let stay = app.buttons["Keep it"].firstMatch
        XCTAssertTrue(stay.waitForExistence(timeout: 5), "it does not ask"); XCTAssertTrue(Trip.until(stay, "isHittable == true"), "the question cannot be answered"); return stay
    }
    /// The question's own "Cancel plan": of two, the one that is not the page's, which stood at `page` before it asked.
    private func yes(_ app: XCUIApplication, page: CGRect = .zero) -> XCUIElement {
        func off(_ e: XCUIElement) -> CGFloat { abs(e.frame.midY - page.midY) + abs(e.frame.width - page.width) }
        let all = app.buttons.matching(NSPredicate(format: "label == 'Cancel plan'")).allElementsBoundByIndex
        return all.max { off($0) < off($1) } ?? app.buttons["Cancel plan"].firstMatch
    }

    /// Nobody was asked along: asked once and kept, then cancelled. The page closes, and only that plan has gone. The way to
    /// cancel stands at the foot at once, last of all, under Directions and Go.
    func testFromTheTicket() {
        let app = start(); ticket(app, "Mount Davidson"); shoot("the ticket")
        let cancel = app.buttons["Cancel plan"].firstMatch
        XCTAssertTrue(cancel.isHittable, "nowhere to cancel it"); XCTAssertGreaterThanOrEqual(cancel.frame.height, 44)
        XCTAssertGreaterThanOrEqual(cancel.frame.minY, app.buttons["Go"].firstMatch.frame.maxY - 1, "it is not the last thing on the ticket")
        let there = cancel.frame; cancel.tap(); let stay = asked(app); shoot("the question, alone")
        XCTAssertTrue(app.staticTexts["Cancel Mount Davidson on \(Trip.weekday(3))?"].exists)
        XCTAssertFalse(app.buttons["Cancel and tell them"].exists, "there is nobody to tell")
        stay.tap(); XCTAssertTrue(stay.waitForNonExistence(timeout: 5)); XCTAssertTrue(Trip.until(cancel, "isHittable == true"), "kept, and the page went")
        cancel.tap(); _ = asked(app); yes(app, page: there).tap()
        XCTAssertTrue(onPlans(app), "the page did not close"); XCTAssertTrue(Trip.line(app, "Mount Davidson").waitForNonExistence(timeout: 5), "Plans still lists it"); shoot("plans after")
        for name in ["East Peak", "Rodeo Beach"] { XCTAssertTrue(Trip.line(app, name).exists, "\(name) went with it") }
    }

    /// Two friends are in: what it means for them is said, then the words that it is off are ready to send, and once that
    /// is put away the plan and its chat are gone.
    func testTellingTheOthers() {
        let app = start(["-social"]); XCTAssertTrue(app.buttons["chatLine"].firstMatch.waitForExistence(timeout: 60)); ticket(app, "East Peak")
        app.buttons["Cancel plan"].firstMatch.tap(); _ = asked(app); shoot("the question, with friends")
        XCTAssertTrue(app.staticTexts["It goes for everyone you invited. They see it when they next open Cursive."].exists)
        app.buttons["Cancel and tell them"].firstMatch.tap()
        let sheet = app.otherElements["ActivityListView"].firstMatch; XCTAssertTrue(sheet.waitForExistence(timeout: 15), "no words to send")
        XCTAssertTrue(Trip.until(sheet, "isHittable == true")); shoot("tell them")
        // Put away with its own button where it has one, else pulled down.
        let close = app.buttons.matching(NSPredicate(format: "label == 'Close' OR identifier == 'header.closeButton'")).firstMatch
        if close.waitForExistence(timeout: 3) { close.tap() } else { let top = sheet.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)); top.press(forDuration: 0.05, thenDragTo: top.withOffset(CGVector(dx: 0, dy: 700))) }
        XCTAssertTrue(onPlans(app), "the page did not close"); XCTAssertTrue(Trip.line(app, "East Peak").waitForNonExistence(timeout: 5), "Plans still lists it"); shoot("plans after telling")
        XCTAssertFalse(app.buttons["chatLine"].exists, "its chat is still there")
        XCTAssertTrue(Trip.line(app, "Mount Davidson").exists)
    }

    /// A long press on a row asks the same.
    func testFromItsRow() {
        let app = start(); let beach = row(app, "Rodeo Beach"); Trip.lift(beach, over: app.otherElements["tabBar"].firstMatch, in: app); beach.press(forDuration: 1.2)
        let item = app.buttons["Cancel plan"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "a long press offers nothing"); shoot("long press")
        item.tap(); _ = asked(app); shoot("the question over the list")
        XCTAssertTrue(app.staticTexts["Cancel Rodeo Beach on \(Trip.weekday(6))?"].exists)
        yes(app).tap(); XCTAssertTrue(Trip.line(app, "Rodeo Beach").waitForNonExistence(timeout: 5), "Plans still lists it"); shoot("the list after")
        for name in ["East Peak", "Mount Davidson"] { XCTAssertTrue(Trip.line(app, name).exists, "\(name) went with it") }
    }

    /// A friend's plan is left with the answers: neither its row nor its page offers to cancel it.
    func testAFriendsPlanIsNotYoursToCancel() {
        let app = start(["-social", "-tripguest"]); row(app, "East Peak").press(forDuration: 1.2)
        XCTAssertFalse(app.buttons["Cancel plan"].waitForExistence(timeout: 2)); shoot("long press on a friend's")
        // With nothing to offer, a long press is a tap.
        let name = app.staticTexts["ticketName"].firstMatch
        if !name.waitForExistence(timeout: 3) { row(app, "East Peak").tap(); XCTAssertTrue(name.waitForExistence(timeout: 10), "the ticket did not open") }
        let no = app.buttons["Can’t"].firstMatch; XCTAssertTrue(no.waitForExistence(timeout: 5), "no way out of it"); XCTAssertGreaterThanOrEqual(no.frame.height, 44)
        for _ in 0..<3 { app.swipeUp() }
        shoot("the end of a friend's ticket"); XCTAssertFalse(app.buttons["Cancel plan"].exists)
    }

    /// One that its host called off is said once, over the plans, until it has been read.
    func testCalledOff() {
        let app = start(["-social", "-calledoff"]), off = app.staticTexts["Mount Diablo on \(Trip.weekday(4)) is off."].firstMatch, ok = app.buttons["OK"].firstMatch
        XCTAssertTrue(off.waitForExistence(timeout: 60)); shoot("called off")
        XCTAssertLessThan(off.frame.maxY, row(app, "East Peak").frame.minY, "it is not at the top")
        XCTAssertGreaterThanOrEqual(ok.frame.height, 44); XCTAssertGreaterThanOrEqual(ok.frame.width, 44)
        ok.tap(); XCTAssertTrue(off.waitForNonExistence(timeout: 5)); XCTAssertTrue(Trip.line(app, "East Peak").exists)
    }

    /// At the largest text the words, OK, the last button of the ticket and the question are whole and can be tapped. There
    /// the way to cancel is the last thing on the page: the foot has no room for it.
    func testLargestText() {
        let app = start(["-social", "-calledoff", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let ok = app.buttons["OK"].firstMatch, off = app.staticTexts["Mount Diablo on \(Trip.weekday(4)) is off."].firstMatch
        XCTAssertTrue(ok.waitForExistence(timeout: 60)); shoot("largest called off")
        XCTAssertGreaterThanOrEqual(ok.frame.minY, off.frame.maxY - 1, "OK stands beside the words and narrows them"); ok.tap()
        let east = row(app, "East Peak"); Trip.lift(east, over: app.otherElements["tabBar"].firstMatch, in: app); ticket(app, "East Peak")
        let cancel = app.buttons["Cancel plan"].firstMatch, bar = app.buttons["Go"].firstMatch
        for _ in 0..<20 where !(cancel.exists && cancel.frame.maxY <= bar.frame.minY) { app.swipeUp() }
        shoot("largest ticket end"); XCTAssertTrue(cancel.isHittable, "it stays under the bar"); cancel.tap()
        _ = asked(app); shoot("largest question")
    }
}
