import XCTest

/// Friends, an invitation and the chat, with the invented people of `-social`, and signing in with `-signin` (no server
/// for either). Each step keeps a picture.
@MainActor final class SocialUITests: XCTestCase {
    private func start(_ more: [String]) -> XCUIApplication {
        continueAfterFailure = false
        return Trip.open(["-osmfixture", "-peaks", "-skyfixture", "good", "-planfixture", "-pro"] + more)
    }
    private func keep(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func invitation(_ app: XCUIApplication) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS 'Maya invites you'")).firstMatch }
    private func any(_ app: XCUIApplication, _ label: String) -> XCUIElement { app.descendants(matching: .any)[label].firstMatch }
    /// Types into a field by its name, once it is there.
    private func type(_ app: XCUIApplication, _ field: String, _ words: String) {
        let f = app.textFields[field].firstMatch; XCTAssertTrue(f.waitForExistence(timeout: 20), "no field \(field)"); XCTAssertTrue(Trip.until(f, "isHittable == true")); f.tap(); f.typeText(words)
    }
    /// An emailed code typed by hand: it can be longer than six, so they say that it is all.
    private func emailed(_ app: XCUIApplication, _ code: String) {
        type(app, "Code", code); let go = app.buttons["Continue"].firstMatch; XCTAssertTrue(Trip.until(go, "isEnabled == true"), "the whole code, and no way on"); go.tap()
    }
    /// Down a page to something further on it.
    private func reach(_ app: XCUIApplication, _ e: XCUIElement) -> XCUIElement {
        XCTAssertTrue(e.waitForExistence(timeout: 10), "\(e) is not there"); for _ in 0..<8 where !e.isHittable { app.swipeUp(velocity: .slow) }
        return e
    }

    // MARK: Plans and the chat

    /// From Plans into the chat, whose new message is counted until it is read; what is written stands in sight at once; and
    /// a long press on someone's words can report them or block who said it.
    func testChat() {
        let app = start(["-social", "-tab", "Plans"]), line = app.buttons["chatLine"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 60), "no way to the chat on Plans"); keep("plans")
        XCTAssertEqual(line.label, "Chat, 1 new"); XCTAssertGreaterThanOrEqual(min(line.frame.width, line.frame.height), 44); line.tap()
        XCTAssertTrue(any(app, "Maya Lin: We might stand right above it").waitForExistence(timeout: 10), "no words of the others"); keep("chat")
        let send = app.buttons["Send"].firstMatch; XCTAssertFalse(send.isEnabled, "nothing can be sent")
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Message' AND (elementType == 49 OR elementType == 52)")).firstMatch
        field.tap(); field.typeText("See you at the trailhead"); keep("typing"); XCTAssertTrue(send.isEnabled); send.tap()
        let said = any(app, "You: See you at the trailhead")
        XCTAssertTrue(said.waitForExistence(timeout: 5)); XCTAssertTrue(Trip.until(said, "isHittable == true"), "the new message is out of sight"); keep("sent")
        any(app, "Maya Lin: I can. Be ready at 5:40").press(forDuration: 0.8)
        XCTAssertTrue(app.buttons["Report message"].waitForExistence(timeout: 5), "it cannot be reported"); XCTAssertTrue(app.buttons["Block Maya Lin"].exists); keep("report")
        app.buttons["Report message"].firstMatch.tap(); let ok = app.alerts.buttons["OK"].firstMatch
        XCTAssertTrue(ok.waitForExistence(timeout: 5), "nothing says that it was sent"); ok.tap()
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(Trip.until(line, "label == 'Chat'"), "read, and still counted as new: \(line.label)")
    }
    /// A dot at Plans says on the first page that someone asked you along, until it is answered.
    func testTheDotAtPlans() {
        let app = start(["-social"]), dot = app.buttons["Plans, new invitation"].firstMatch
        XCTAssertTrue(dot.waitForExistence(timeout: 60), "the first page does not say so"); keep("dot"); dot.tap()
        let yes = app.buttons["I’m in"].firstMatch; XCTAssertTrue(yes.waitForExistence(timeout: 10)); keep("invited"); yes.tap()
        XCTAssertTrue(dot.waitForNonExistence(timeout: 5)); XCTAssertTrue(app.buttons["Plans"].firstMatch.exists); keep("answered")
    }
    /// Said yes to, an invitation is a plan like the others, and its page has the answer and the way to change it.
    func testAnswer() {
        let app = start(["-social", "-tab", "Plans"]), ask = invitation(app)
        XCTAssertTrue(ask.waitForExistence(timeout: 60), "no invitation"); XCTAssertTrue(ask.label.contains("Rodeo Beach"), ask.label)
        for answer in ["I’m in", "Can’t"] { XCTAssertGreaterThanOrEqual(app.buttons[answer].firstMatch.frame.height, 44, answer) }
        let bar = app.otherElements["tabBar"].firstMatch, yes = app.buttons["I’m in"].firstMatch; Trip.lift(yes, over: bar, in: app); yes.tap()
        XCTAssertTrue(ask.waitForNonExistence(timeout: 5), "it still asks")
        let line = Trip.line(app, "Rodeo Beach"); XCTAssertTrue(line.waitForExistence(timeout: 5), "it is not among the plans"); Trip.lift(line, over: bar, in: app); line.tap()
        XCTAssertTrue(app.staticTexts["ticketName"].firstMatch.waitForExistence(timeout: 10)); XCTAssertTrue(app.buttons["I’m in"].firstMatch.isSelected, "the answer is not kept"); keep("ticket")
    }
    /// An invitation's link while another sheet is open: it is still opened, then or when that sheet is closed.
    func testLinkOverASheet() {
        let app = start(["-social", "-tab", "Plans"]), code = app.buttons["Enter invite code"].firstMatch, asks = app.staticTexts["The host will see your name and photo."].firstMatch
        XCTAssertTrue(code.waitForExistence(timeout: 60)); code.tap()
        XCTAssertTrue(app.buttons["Open"].firstMatch.waitForExistence(timeout: 10)); keep("code sheet")
        app.open(URL(string: "cursive://join/zzzzzzzzzzzz")!); let atOnce = asks.waitForExistence(timeout: 5); keep("link over the sheet")
        if !atOnce { app.swipeDown(velocity: .fast) }
        XCTAssertTrue(asks.waitForExistence(timeout: 10), "the link was lost")
        XCTAssertFalse(app.textFields["Link or code"].exists, "there is nothing to type"); app.buttons["Open"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["This invitation is over, or the link was changed."].firstMatch.waitForExistence(timeout: 10)); XCTAssertTrue(app.textFields["Link or code"].exists, "no way to put in another")
    }
    /// A link alone tells its sender nothing: who is signed in is asked first.
    func testALinkAsksFirst() {
        let app = start(["-social"]); XCTAssertTrue(app.buttons["Plans, new invitation"].firstMatch.waitForExistence(timeout: 60)); app.open(URL(string: "cursive://join/abcdefghijkm")!)
        XCTAssertTrue(app.staticTexts["The host will see your name and photo."].waitForExistence(timeout: 10)); keep("link"); XCTAssertFalse(app.staticTexts["Maya invites you"].exists, "opened by itself")
        app.buttons["Open"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["Maya invites you"].waitForExistence(timeout: 10)); keep("link opened")
    }

    // MARK: The lock

    /// The iPhone's lock is the only one: its line is no switch, and opens the way to it.
    func testTheIPhonesLock() {
        let app = start(["-social", "-asksby", "face", "-tab", "You", "-screen", "security"]), line = app.buttons["Require Face ID"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 60), "no way to the lock"); keep("security")
        XCTAssertEqual(app.switches.allElementsBoundByIndex.map(\.label).filter { $0.contains("Face ID") }, [], "a second lock"); line.tap()
        for s in ["Hold the Cursive icon on the Home Screen", "Tap “Require Face ID”", "Tap it once more to confirm"] { XCTAssertTrue(app.staticTexts[s].firstMatch.waitForExistence(timeout: 5), s) }
        keep("the way to the lock"); app.buttons["Close"].firstMatch.tap(); XCTAssertTrue(Trip.until(line, "isHittable == true"), "it does not close")
    }
    /// Whoever had Cursive's own lock on: the app is open, and says once where the lock went.
    func testTheFormerLock() {
        let app = start(["-social", "-faceLock", "YES", "-asksby", "finger"]), gone = app.staticTexts["The lock inside Cursive is gone. Use your iPhone’s instead."].firstMatch
        XCTAssertTrue(gone.waitForExistence(timeout: 60), "nothing says that the lock is gone"); XCTAssertTrue(app.staticTexts["Require Touch ID"].firstMatch.exists); keep("the lock is gone")
        app.buttons["Close"].firstMatch.tap(); XCTAssertTrue(gone.waitForNonExistence(timeout: 5)); XCTAssertFalse(gone.waitForExistence(timeout: 5), "said twice")
        XCTAssertTrue(app.otherElements["tabBar"].firstMatch.exists, "the app is not open")
    }

    // MARK: Friends and the profile

    /// Who asks can be told no, and beside every friend stand the ways out.
    func testFriends() {
        let app = start(["-social"]); Trip.tab(app, "You")
        let friends = app.buttons["Friends"].firstMatch; XCTAssertTrue(friends.waitForExistence(timeout: 10)); friends.tap()
        let accept = app.buttons["Accept Noor Haddad"].firstMatch, no = app.buttons["Say no to Noor Haddad"].firstMatch
        XCTAssertTrue(accept.waitForExistence(timeout: 10), "who asks is not there"); keep("friends")
        XCTAssertTrue(Trip.line(app, "Noor Haddad").label.contains("@noor"), "a name anybody can take, and no username")
        for b in [accept, no] { XCTAssertGreaterThanOrEqual(b.frame.height, 44, b.label) }
        app.buttons["More for Maya Lin"].firstMatch.tap(); XCTAssertTrue(app.buttons["Block"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Report"].exists); XCTAssertTrue(app.buttons["Remove friend"].exists); keep("friend choices")
        app.buttons["Remove friend"].firstMatch.tap(); XCTAssertTrue(app.buttons["More for Maya Lin"].waitForNonExistence(timeout: 5), "removed, and still there")
        XCTAssertTrue(app.buttons["More for Eli Park"].exists, "another friend went too")
        no.tap(); XCTAssertTrue(accept.waitForNonExistence(timeout: 5), "told no, and still asking")
    }
    /// A friend's own page: who they are, the plans you share, and the ways out.
    func testFriendPage() {
        let app = start(["-social", "-tab", "You", "-screen", "friends"]), maya = Trip.line(app, "Maya Lin")
        XCTAssertTrue(maya.waitForExistence(timeout: 60), "no friends"); maya.tap()
        XCTAssertTrue(app.buttons["Remove friend"].waitForExistence(timeout: 5)); keep("friend")
        XCTAssertTrue(Trip.line(app, "East Peak").exists, "the plan you share is not there")
        reach(app, app.buttons["Report"].firstMatch).tap(); XCTAssertTrue(app.buttons["Their photo"].waitForExistence(timeout: 5)); app.buttons["Their photo"].tap()
        XCTAssertTrue(app.staticTexts["Thank you. Your report was sent."].waitForExistence(timeout: 5))
        reach(app, app.buttons["Block"].firstMatch).tap(); let sure = app.buttons["Block Maya Lin"].firstMatch; XCTAssertTrue(sure.waitForExistence(timeout: 5), "it does not ask"); sure.tap()
        XCTAssertTrue(app.buttons["Remove friend"].waitForNonExistence(timeout: 5), "the page of someone blocked stays"); XCTAssertFalse(maya.exists, "blocked, and still a friend")
    }
    /// The profile and changing it. The town is only looked at: its list comes from Apple's maps.
    func testProfile() {
        let app = start(["-social", "-tab", "You", "-screen", "profile"])
        XCTAssertTrue(app.staticTexts["Sam Ortiz"].firstMatch.waitForExistence(timeout: 60)); keep("profile")
        app.buttons["Edit profile"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["Your profile"].waitForExistence(timeout: 5)); XCTAssertTrue(app.buttons["Add a photo"].exists)
        XCTAssertTrue(app.textFields["townField"].firstMatch.exists, "nowhere to say where home is")
        let name = app.textFields["Name"].firstMatch; name.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5)); name.typeText(" Vega"); keep("edit"); app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Sam Ortiz Vega"].firstMatch.waitForExistence(timeout: 5), "the new name is not shown")
    }
    /// Where you are signed in, a copy of your data, and signing out, which leads back to the door.
    func testSecurity() {
        let app = start(["-social", "-account", "-tab", "You", "-screen", "profile"])
        let row = app.buttons["Account and security"].firstMatch; XCTAssertTrue(row.waitForExistence(timeout: 60)); reach(app, row).tap()
        XCTAssertTrue(app.staticTexts["Where you are signed in"].waitForExistence(timeout: 5)); keep("security")
        XCTAssertTrue(app.staticTexts["This phone"].waitForExistence(timeout: 5), "this phone is not named")
        reach(app, app.buttons["Get a copy of your data"].firstMatch).tap(); XCTAssertTrue(app.buttons["Save or send the file"].waitForExistence(timeout: 5), "no copy"); keep("security below")
        XCTAssertTrue(app.buttons["Delete your account"].exists, "the account cannot be deleted")
        reach(app, app.buttons["Sign out"].firstMatch).tap()
        XCTAssertTrue(app.staticTexts["Sign in to Cursive"].waitForExistence(timeout: 10), "signed out, and not back at the door")
    }

    // MARK: Signing in

    /// From nobody to a name: an email that is not one, a wrong code, the right one, then the name page.
    func testSignIn() {
        let app = start(["-signin", "-tab", "You", "-screen", "friends"])
        let open = app.buttons["Sign in"].firstMatch; XCTAssertTrue(open.waitForExistence(timeout: 60)); open.tap()
        let send = app.buttons["Email me a code"].firstMatch; XCTAssertTrue(send.waitForExistence(timeout: 10)); XCTAssertFalse(send.isEnabled)
        XCTAssertTrue(app.staticTexts["Go with friends"].exists); XCTAssertTrue(Trip.until(app.buttons["Continue with Google"].firstMatch, "isHittable == true")); keep("door")
        type(app, "Email", "ana@example"); XCTAssertFalse(send.isEnabled, "that is no address")
        app.textFields["Email"].typeText(".com"); XCTAssertTrue(send.isEnabled); keep("email"); send.tap()
        type(app, "Code", "00000"); XCTAssertFalse(app.buttons["Continue"].firstMatch.isEnabled, "five digits are no code"); emailed(app, "0"); XCTAssertTrue(app.staticTexts["That code is wrong or too old."].waitForExistence(timeout: 5)); keep("wrong")
        emailed(app, "123456")
        XCTAssertTrue(app.staticTexts["What’s your name?"].waitForExistence(timeout: 5)); keep("name")
        type(app, "Name", "Ana Ruiz"); app.buttons["Continue"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["@anaruiz"].waitForExistence(timeout: 5), "signed in, and Friends does not know who"); keep("in")
    }
    /// A new person with an invitation signs in first, then says a name; the username follows it.
    func testIntroduction() {
        let app = start(["-signin", "-tab", "Plans"]), code = app.buttons["Enter invite code"].firstMatch; XCTAssertTrue(code.waitForExistence(timeout: 60)); code.tap()
        type(app, "Link or code", "aB3_defghi-1"); keep("join"); app.buttons["Open"].firstMatch.tap()
        type(app, "Email", "sam@example.com"); app.buttons["Email me a code"].firstMatch.tap(); emailed(app, "123456"); type(app, "Name", "Sam Ortiz")
        XCTAssertTrue(Trip.until(app.textFields["Username"].firstMatch, "value == 'samortiz'"), "the username does not follow the name"); keep("introduction")
    }
    /// The app waits for an account: the door, a code, a name, then the app.
    func testDoor() {
        let app = start(["-signin", "-account"])
        XCTAssertTrue(app.staticTexts["Sign in to Cursive"].waitForExistence(timeout: 30)); XCTAssertFalse(app.buttons["Not now"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["tabBar"].firstMatch.exists, "the app is open behind the door")
        for way in ["Continue with Apple", "Continue with Google"] { let b = app.buttons[way].firstMatch; XCTAssertTrue(b.isHittable, way); XCTAssertGreaterThanOrEqual(b.frame.height, 44, way) }
        keep("gate"); type(app, "Email", "ana@example.com"); keep("door typing"); app.buttons["Email me a code"].firstMatch.tap(); emailed(app, "123456")
        XCTAssertTrue(app.staticTexts["What’s your name?"].waitForExistence(timeout: 5)); type(app, "Name", "Ana Ruiz"); keep("door name"); app.buttons["Continue"].firstMatch.tap()
        XCTAssertTrue(app.buttons["You"].firstMatch.waitForExistence(timeout: 20), "the app did not open"); XCTAssertFalse(app.staticTexts["Sign in to Cursive"].exists)
    }
    /// Someone with a second step: after the code from the email comes the one from their app. A wrong one leaves them there; a
    /// sign-in that has ended says so and goes back to the start, as starting over does.
    func testSecondCode() {
        let app = start(["-signin", "-account", "-second"]), send = app.buttons["Email me a code"].firstMatch; type(app, "Email", "ana@example.com"); send.tap(); emailed(app, "123456")
        let title = app.staticTexts["One more code"]; XCTAssertTrue(title.waitForExistence(timeout: 5), "no second code is asked for"); keep("second")
        XCTAssertTrue(app.staticTexts["Open your Passwords app and find the code for Cursive."].exists); XCTAssertFalse(app.buttons["Send another code"].exists, "no mail brings this one")
        type(app, "Code", "000000"); XCTAssertTrue(app.staticTexts["That code is wrong or too old."].waitForExistence(timeout: 5)); keep("second wrong"); XCTAssertTrue(title.exists, "one wrong code, and from the start again")
        // With no server this one stands for a sign-in that waited too long.
        type(app, "Code", "111111"); XCTAssertTrue(app.staticTexts["That took too long. Sign in again."].waitForExistence(timeout: 5), "nothing says why"); keep("second ended")
        XCTAssertTrue(send.waitForExistence(timeout: 5), "no way to sign in again"); XCTAssertTrue(title.waitForNonExistence(timeout: 5), "it goes on asking for a code that opens nothing")
        send.tap(); emailed(app, "123456"); XCTAssertTrue(title.waitForExistence(timeout: 5))
        app.buttons["Start over"].firstMatch.tap(); XCTAssertTrue(send.waitForExistence(timeout: 5), "no way back to the start")
        send.tap(); emailed(app, "123456"); XCTAssertTrue(title.waitForExistence(timeout: 5))
        type(app, "Code", "654321"); XCTAssertTrue(app.staticTexts["What’s your name?"].waitForExistence(timeout: 5), "both codes, and not in")
    }
    /// Turning the second step on, with a wrong code first, and off again.
    func testSecondStepOnAndOff() {
        let app = start(["-social", "-yesface", "-tab", "You", "-screen", "security"]), step = app.switches["Two-step sign-in"].firstMatch
        XCTAssertTrue(step.waitForExistence(timeout: 60), "it is not offered"); XCTAssertEqual(step.value as? String, "0"); keep("second off"); step.tap()
        let add = app.buttons["Add to Passwords"].firstMatch; XCTAssertTrue(add.waitForExistence(timeout: 5)); XCTAssertTrue(Trip.until(add, "isHittable == true")); keep("second begin"); add.tap()
        XCTAssertTrue(app.staticTexts["Type the code"].waitForExistence(timeout: 5)); XCTAssertTrue(app.descendants(matching: .any)["secondKey"].firstMatch.exists, "the key is not shown")
        app.buttons["Copy the key"].firstMatch.tap(); XCTAssertTrue(app.buttons["Copied"].firstMatch.waitForExistence(timeout: 5)); keep("second key")
        XCTAssertFalse(app.buttons["Turn on"].firstMatch.isEnabled, "on without a code")
        type(app, "Code", "000000"); XCTAssertTrue(app.staticTexts["That code is wrong or too old."].waitForExistence(timeout: 5)); keep("second typed")
        type(app, "Code", "654321"); XCTAssertTrue(step.waitForExistence(timeout: 5)); XCTAssertTrue(Trip.until(step, "value == '1'"), "the switch does not say it is on")
        XCTAssertTrue(app.staticTexts["There is no password. A new phone also needs a code from your Passwords app."].exists); keep("second on")
        XCTAssertTrue(Trip.until(step, "isHittable == true")); step.tap(); let off = app.buttons["Turn off"].firstMatch; XCTAssertTrue(off.waitForExistence(timeout: 5)); keep("second ending"); off.tap()
        XCTAssertTrue(Trip.until(step, "value == '0'"), "it stays on")
    }
    /// App Review's address asks for its password and sends nothing.
    func testReviewDoor() {
        let app = start(["-signin", "-account"]); type(app, "Email", "review@gocursive.vercel.app"); app.buttons["Continue"].firstMatch.tap()
        let word = app.secureTextFields["Password"].firstMatch; XCTAssertTrue(word.waitForExistence(timeout: 5)); XCTAssertFalse(app.buttons["Continue"].firstMatch.isEnabled); XCTAssertFalse(app.buttons["Send another code"].exists)
        word.tap(); word.typeText("x"); XCTAssertTrue(app.buttons["Continue"].firstMatch.isEnabled); keep("review door")
    }
    /// The words behind the door's links.
    func testDoorWords() {
        let app = start(["-signin", "-account"]); XCTAssertTrue(app.staticTexts["Sign in to Cursive"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.links["Terms"].exists); app.links["Privacy"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["Your account"].waitForExistence(timeout: 5), "no privacy words"); keep("privacy")
    }
}
