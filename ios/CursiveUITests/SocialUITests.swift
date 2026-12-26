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
        app.descendants(matching: .any)["Maya Lin: I can. Be ready at 5:40"].firstMatch.press(forDuration: 0.8)
        XCTAssertTrue(app.buttons["Report message"].waitForExistence(timeout: 5)); XCTAssertTrue(app.buttons["Block Maya Lin"].exists); keep("report")
    }
    /// From nobody to a name: an email that is not one, a wrong code, the right one, then the name page.
    func testSignIn() {
        let app = start(["-signin"]); tab(app, "You")
        let friends = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Friends'")).firstMatch; XCTAssertTrue(friends.waitForExistence(timeout: 10)); friends.tap()
        let open = app.buttons["Sign in"].firstMatch; XCTAssertTrue(open.waitForExistence(timeout: 10)); open.tap()
        let send = app.buttons["Email me a code"]; XCTAssertTrue(send.waitForExistence(timeout: 10)); XCTAssertFalse(send.isEnabled)
        XCTAssertTrue(app.buttons["Continue with Google"].isHittable); sleep(1); keep("door")
        let email = app.textFields["Email"]; email.tap(); email.typeText("ana@example"); XCTAssertFalse(send.isEnabled)
        email.typeText(".com"); XCTAssertTrue(send.isEnabled); keep("email"); send.tap()
        let code = app.textFields["Code"]; XCTAssertTrue(code.waitForExistence(timeout: 10)); sleep(1); keep("code")
        code.typeText("000000"); XCTAssertTrue(app.staticTexts["That code is wrong or too old."].waitForExistence(timeout: 5)); keep("wrong")
        code.tap(); code.typeText("123456")
        XCTAssertTrue(app.staticTexts["What’s your name?"].waitForExistence(timeout: 5)); sleep(1); keep("name")
        app.typeText("Ana Ruiz"); app.buttons["Continue"].tap()
        XCTAssertTrue(app.staticTexts["You are @anaruiz"].waitForExistence(timeout: 5) || app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'You are @ana'")).firstMatch.exists); keep("in")
    }
    /// App Review's address asks for its password and sends nothing.
    func testReviewDoor() {
        let app = start(["-signin", "-account"])
        let email = app.textFields["Email"]; XCTAssertTrue(email.waitForExistence(timeout: 20)); email.tap(); email.typeText("review@gocursive.vercel.app"); app.buttons["Continue"].tap()
        let word = app.secureTextFields["Password"]; XCTAssertTrue(word.waitForExistence(timeout: 5)); XCTAssertFalse(app.buttons["Continue"].isEnabled); XCTAssertFalse(app.buttons["Send another code"].exists)
        word.tap(); word.typeText("x"); XCTAssertTrue(app.buttons["Continue"].isEnabled); sleep(1); keep("review door")
    }
    /// The app waits for an account: the door, a code, a name, then the app.
    func testDoor() {
        let app = start(["-signin", "-account"])
        XCTAssertTrue(app.staticTexts["Sign in to Cursive"].waitForExistence(timeout: 20)); XCTAssertFalse(app.buttons["Not now"].exists); XCTAssertFalse(app.buttons["Discover"].exists)
        XCTAssertTrue(app.buttons["Continue with Apple"].isHittable)
        XCTAssertTrue(app.buttons["Continue with Google"].isHittable); sleep(3); keep("gate")
        let email = app.textFields["Email"]; email.tap(); sleep(1); keep("door typing"); email.typeText("ana@example.com"); app.buttons["Email me a code"].tap()
        let code = app.textFields["Code"]; XCTAssertTrue(code.waitForExistence(timeout: 10)); sleep(1); keep("door code"); code.typeText("123456")
        XCTAssertTrue(app.staticTexts["What’s your name?"].waitForExistence(timeout: 5)); app.typeText("Ana Ruiz"); sleep(1); keep("door name early"); sleep(4); keep("door name"); app.buttons["Continue"].tap()
        XCTAssertTrue(app.buttons["You"].firstMatch.waitForExistence(timeout: 10)); XCTAssertFalse(app.staticTexts["Sign in to Cursive"].exists)
    }
    /// The profile, changing it, the security page, and signing out, which leads back to the door.
    func testProfileAndSecurity() {
        let app = start(["-social", "-account"]); tab(app, "You"); sleep(1); keep("you")
        app.buttons["profile"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["Sam Ortiz"].firstMatch.waitForExistence(timeout: 5)); sleep(1); keep("profile")
        app.buttons["Edit profile"].tap(); XCTAssertTrue(app.staticTexts["Your profile"].waitForExistence(timeout: 5)); XCTAssertTrue(app.buttons["Add a photo"].exists)
        let home = app.textFields["Home area, seen by friends"]; home.tap(); home.typeText("Oakland"); keep("edit"); app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["@sam · Oakland"].waitForExistence(timeout: 5))
        app.buttons["Account and security"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["Where you are signed in"].waitForExistence(timeout: 5)); sleep(1); keep("security")
        XCTAssertTrue(app.staticTexts["This phone"].exists)
        app.swipeUp(); sleep(1); keep("security below")
        app.buttons["Get a copy of your data"].tap(); XCTAssertTrue(app.buttons["Save or send the file"].waitForExistence(timeout: 5))
        app.buttons["Sign out"].firstMatch.exists ? () : app.swipeUp()
        app.buttons.matching(NSPredicate(format: "label == 'Sign out'")).allElementsBoundByIndex.last!.tap()
        XCTAssertTrue(app.staticTexts["Sign in to Cursive"].waitForExistence(timeout: 10))
    }
    /// A friend's own page: who they are, the plans you share, and the ways out; and the words behind the door's links.
    func testFriendPageAndWords() {
        let app = start(["-social", "-account"]); tab(app, "You"); app.buttons["profile"].firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Friends'")).firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Maya Lin'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Remove friend"].waitForExistence(timeout: 5)); sleep(1); keep("friend")
        app.buttons["Report"].tap(); XCTAssertTrue(app.buttons["Their photo"].waitForExistence(timeout: 5)); app.buttons["Their photo"].tap()
        XCTAssertTrue(app.staticTexts["Thank you. Your report was sent."].waitForExistence(timeout: 5))
        app.buttons["Block"].tap(); app.buttons["Block Maya Lin"].tap(); XCTAssertTrue(app.buttons["Remove friend"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Maya Lin"].exists)
    }
    func testDoorWords() {
        let app = start(["-signin", "-account"]); XCTAssertTrue(app.staticTexts["Sign in to Cursive"].waitForExistence(timeout: 20))
        app.links["Privacy"].tap(); XCTAssertTrue(app.staticTexts["Your account"].waitForExistence(timeout: 5)); sleep(1); keep("privacy")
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
    /// A new person with an invitation signs in first, then says a name; the username follows it.
    func testIntroduction() {
        let app = start(["-signin"]); tab(app, "Plans"); app.buttons["Join with a code"].firstMatch.tap()
        let code = app.textFields["Link or code"]; XCTAssertTrue(code.waitForExistence(timeout: 10)); keep("join")
        code.tap(); code.typeText("aB3_defghi-1"); app.buttons["Open"].firstMatch.tap()
        let email = app.textFields["Email"]; XCTAssertTrue(email.waitForExistence(timeout: 10)); email.tap(); email.typeText("sam@example.com"); app.buttons["Email me a code"].tap()
        let six = app.textFields["Code"]; XCTAssertTrue(six.waitForExistence(timeout: 10)); sleep(1); six.typeText("123456")
        let name = app.textFields["Name"]; XCTAssertTrue(name.waitForExistence(timeout: 10)); sleep(1); name.tap(); name.typeText("Sam Ortiz")
        XCTAssertEqual(app.textFields["Username"].value as? String, "samortiz"); sleep(1); keep("introduction")
    }
}
