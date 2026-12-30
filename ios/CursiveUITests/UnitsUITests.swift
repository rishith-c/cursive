import XCTest

/// Units and Siri, the two rows of Settings: a tap on the other unit counts at once, one button goes back to what the phone's
/// region has, and the page about Siri says what to say.
@MainActor final class UnitsUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }

    func testAChoiceCountsAtOnceAndGoesBack() {
        let app = Trip.open(["-outing", "you", "-pro", "-screen", "settings"]), row = app.buttons["unitsRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 30), "no Units in Settings"); OutingTests.tap(row, in: app)
        let miles = app.buttons["miles"].firstMatch, kilometers = app.buttons["kilometers"].firstMatch, region = app.buttons["Use region settings"].firstMatch
        XCTAssertTrue(miles.waitForExistence(timeout: 10), "the page did not open")
        // One stopped in the middle can have left its choice on this phone.
        if region.isEnabled { region.tap(); XCTAssertTrue(Trip.until(region, "isEnabled == false")) }
        let own = miles.isSelected ? miles : kilometers, other = miles.isSelected ? kilometers : miles
        XCTAssertTrue(own.isSelected); XCTAssertFalse(other.isSelected); shot("Units of the region")
        other.tap()
        XCTAssertTrue(Trip.until(other, "isSelected == true"), "the tap did not count"); XCTAssertFalse(own.isSelected); XCTAssertTrue(region.isEnabled); shot("Units chosen")
        app.buttons["Back"].firstMatch.tap()
        let name = other.identifier == "miles" ? "Miles" : "Kilometers"
        XCTAssertTrue(Trip.until(row, "label CONTAINS '\(name)'"), "Settings still says \(row.label)")
        OutingTests.tap(row, in: app)
        XCTAssertTrue(Trip.until(region, "isHittable == true")); region.tap()
        XCTAssertTrue(Trip.until(own, "isSelected == true"), "the region's unit did not come back"); XCTAssertFalse(region.isEnabled)
    }

    func testSiriSaysWhatToSay() {
        let app = Trip.open(["-outing", "you", "-pro", "-screen", "siri"]), first = OutingTests.any(app, "siriFirst")
        XCTAssertTrue(first.waitForExistence(timeout: 30), "the page did not open"); XCTAssertEqual(first.label, "“Hey Siri, start a Cursive workout.”")
        for words in ["Start a walk in Cursive.", "Pause my Cursive workout.", "Resume my Cursive workout."] { XCTAssertTrue(app.staticTexts[words].firstMatch.exists, "no “\(words)”") }
        XCTAssertTrue(app.buttons["Open Shortcuts"].firstMatch.isHittable); shot("Siri")
    }
}
