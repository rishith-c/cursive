import XCTest

/// Friends, an invitation and the chat, with the invented people of `-social` (no server). Each step keeps a picture.
@MainActor final class SocialUITests: XCTestCase {
    private func start(_ more: [String] = []) -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["-osmfixture", "-planfixture", "-notpro"] + more; app.launch(); return app
    }
    private func keep(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func tab(_ app: XCUIApplication, _ name: String) { let b = app.buttons[name].firstMatch; XCTAssertTrue(b.waitForExistence(timeout: 30)); b.tap() }

    func testChat() {
        let app = start(["-social"]); tab(app, "Plans")
        XCTAssertTrue(app.staticTexts["Maya Lin asked you along"].waitForExistence(timeout: 10)); sleep(1); keep("plans")
        let line = app.buttons["chatLine"].firstMatch; XCTAssertTrue(line.exists); line.tap()
        XCTAssertTrue(app.staticTexts["We might stand right above it"].waitForExistence(timeout: 10) || app.otherElements["Maya Lin: We might stand right above it"].exists); sleep(1); keep("chat")
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Message' AND (elementType == 49 OR elementType == 52)")).firstMatch
        field.tap(); field.typeText("See you at the trailhead"); keep("typing")
        app.buttons["Send"].tap()
        let said = app.descendants(matching: .any)["You: See you at the trailhead"].firstMatch
        XCTAssertTrue(said.waitForExistence(timeout: 5)); XCTAssertTrue(said.isHittable, "the new message is out of sight"); sleep(1); keep("sent")
        app.descendants(matching: .any)["Maya Lin: I can, be ready at 5:40"].firstMatch.press(forDuration: 0.8)
        XCTAssertTrue(app.buttons["Report message"].waitForExistence(timeout: 5)); XCTAssertTrue(app.buttons["Block Maya Lin"].exists); keep("report")
    }
    /// The invitation shows on Discover too, and Answer opens it.
    func testAnswerFromDiscover() {
        let app = start(["-social"])
        let answer = app.buttons["Answer"].firstMatch; XCTAssertTrue(answer.waitForExistence(timeout: 120)); sleep(1); keep("discover line"); answer.tap()
        let yes = app.buttons["I’m in"].firstMatch; XCTAssertTrue(yes.waitForExistence(timeout: 10)); sleep(1); keep("invited"); yes.tap()
        XCTAssertTrue(yes.isSelected); app.buttons["Done"].firstMatch.tap(); XCTAssertTrue(answer.waitForNonExistence(timeout: 5))
    }
    /// An invitation's link while another sheet is open: it is still opened, then or when that sheet is closed.
    func testLinkOverASheet() {
        let app = start(["-social"])
        XCTAssertTrue(app.buttons["Answer"].firstMatch.waitForExistence(timeout: 120))
        app.buttons["Plans"].firstMatch.tap(); app.buttons["Join with a code"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Open"].firstMatch.waitForExistence(timeout: 10)); keep("code sheet")
        app.open(URL(string: "cursive://join/zzzzzzzzzzzz")!); sleep(3); keep("link over the sheet")
        if !app.staticTexts["This invitation is over, or the link was changed."].firstMatch.exists { app.swipeDown(velocity: .fast); sleep(2); keep("after closing it") }
        XCTAssertTrue(app.staticTexts["This invitation is over, or the link was changed."].firstMatch.waitForExistence(timeout: 5), "the link was lost")
    }
    func testAnswer() {
        let app = start(["-social"]); tab(app, "Plans")
        let yes = app.buttons["I’m in"].firstMatch; XCTAssertTrue(yes.waitForExistence(timeout: 10)); yes.tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: app.staticTexts["Maya Lin asked you along"]); waitForExpectations(timeout: 5)
        app.staticTexts["East Peak"].firstMatch.tap(); sleep(3); keep("ticket"); app.swipeUp(); sleep(1); keep("ticket lower")
    }
    func testFriends() {
        let app = start(["-social"]); tab(app, "You"); sleep(1); keep("you")
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Friends'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Accept Noor Haddad"].waitForExistence(timeout: 10)); sleep(1); keep("friends")
        app.buttons["More for Maya Lin"].tap(); XCTAssertTrue(app.buttons["Block"].waitForExistence(timeout: 5)); keep("friend choices")
    }
    /// A new person: the name is asked, the username follows it, and with no way to sign in the page says so.
    func testIntroduction() {
        let app = start(); tab(app, "Plans"); app.buttons["Join with a code"].firstMatch.tap()
        let code = app.textFields["Link or code"]; XCTAssertTrue(code.waitForExistence(timeout: 10)); keep("join")
        code.tap(); code.typeText("aB3_defghi-1"); app.buttons["Open"].firstMatch.tap()
        let name = app.textFields["Name"]; XCTAssertTrue(name.waitForExistence(timeout: 10)); name.tap(); name.typeText("Sam Ortiz")
        XCTAssertEqual(app.textFields["Username"].value as? String, "samortiz"); sleep(1); keep("introduction")
    }
}
