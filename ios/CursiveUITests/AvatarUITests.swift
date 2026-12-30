import XCTest

/// Your avatar, your QR code and the page of a friend's link, with the invented people of `-social` and a drawn oval in
/// place of the camera. Each step keeps a picture.
@MainActor final class AvatarUITests: XCTestCase {
    private func start(_ more: [String]) -> XCUIApplication {
        continueAfterFailure = false
        return Trip.open(["-osmfixture", "-peaks", "-skyfixture", "good", "-planfixture", "-pro", "-social", "-tab", "You"] + more)
    }
    private func keep(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func there(_ app: XCUIApplication, _ label: String, _ wait: Double = 20) -> XCUIElement {
        let e = app.descendants(matching: .any)[label].firstMatch; XCTAssertTrue(e.waitForExistence(timeout: wait), "no \(label)"); return e
    }

    /// The scan goes round by itself, shows what came of it, and one press makes it the picture on the profile.
    func testAScanBecomesTheAvatar() {
        let app = start(["-screen", "avatar", "-face"])
        there(app, "Your avatar", 60).tap(); keep("avatar"); app.buttons["Scan your face"].firstMatch.tap()
        _ = there(app, "Use a photo instead"); keep("scan")
        _ = there(app, "Choose a look", 30); keep("looks")
        let use = app.buttons["Use this avatar"].firstMatch; XCTAssertTrue(Trip.until(use, "isEnabled == true"), "nothing to use"); use.tap()
        XCTAssertTrue(app.staticTexts["Choose a look"].waitForNonExistence(timeout: 10), "it is not kept")
    }
    /// Without a camera a sentence says so, and the two other ways are there.
    func testNoCamera() {
        let app = start(["-screen", "scan", "-nocamera"])
        _ = there(app, "Cursive cannot use the camera.", 60); keep("no camera")
        XCTAssertTrue(app.buttons["Choose a photo"].firstMatch.exists); app.buttons["Use your own letters"].firstMatch.tap()
        _ = there(app, "Your letters"); keep("letters"); XCTAssertTrue(app.buttons["Use letters"].firstMatch.isEnabled, "their own letters are there already")
    }
    /// Your code, and a friend's: what is read opens their page, and only their button asks them.
    func testACodeIsReadAndNothingIsAddedByItself() {
        let app = start(["-screen", "code", "-face"])
        _ = there(app, "Your QR code", 60); XCTAssertTrue(app.staticTexts["@sam"].firstMatch.exists); XCTAssertTrue(app.buttons["shareCode"].firstMatch.exists); keep("code")
        app.buttons["Scan"].firstMatch.tap(); _ = there(app, "Point at a friend’s code"); keep("reader")
        _ = there(app, "Lena Ruiz"); let add = app.buttons["Add friend"].firstMatch; XCTAssertTrue(add.waitForExistence(timeout: 5)); keep("person"); add.tap()
        _ = there(app, "Asked"); XCTAssertFalse(add.exists); keep("asked")
    }
    /// Somebody who asked you is answered, a friend is a friend, and a name nobody has says so.
    func testWhoTheyAreAlready() {
        for (name, says, button) in [("noor", "Noor Haddad asked to be friends", "Accept"), ("mayalin", "You are friends", "Done"), ("sam", "This is you", "Done"), ("nobody", "Nobody has that username.", "Done")] {
            let app = start(["-screen", "addfriend", "-friend", name])
            _ = there(app, says, 60); XCTAssertTrue(app.buttons[button].firstMatch.exists, "\(name): no \(button)"); keep(name); app.terminate()
        }
    }
}
