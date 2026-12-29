import XCTest

/// Audit finding 33: Join on the friends' line of the first page did nothing unless their place was one of your own cards.
/// That line is gone; a friend's plan is an invitation on Plans. A tap on it opens that plan, and from there its place.
@MainActor final class JoinTests: XCTestCase {
    func testAnInvitationOpensItsPlanAndItsPlace() {
        let app = Trip.open(Trip.places + ["-pro", "-planfixture", "-social", "-tab", "Plans"])
        let ask = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Maya invites you'")).firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 60), "no invitation on Plans")
        Trip.lift(ask, over: app.otherElements["tabBar"].firstMatch, in: app); XCTAssertTrue(ask.label.contains("Rodeo Beach"), ask.label); ask.tap()
        let name = app.staticTexts["ticketName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 10), "the invitation did not open"); XCTAssertEqual(name.label, "Rodeo Beach")
        for answer in ["I’m in", "Maybe", "Can’t"] { XCTAssertGreaterThanOrEqual(app.buttons[answer].firstMatch.frame.height, 44, "\(answer) is no target") }
        app.buttons["About Rodeo Beach"].firstMatch.tap()
        let shown = app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 10)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "the invitation's place"; shot.lifetime = .keepAlways; add(shot)
        XCTAssertTrue(shown, "its place did not open"); XCTAssertTrue(app.staticTexts["Rodeo Beach"].firstMatch.exists, "another place opened")
    }
}
