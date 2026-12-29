import XCTest

/// Moving through a finished outing with real touches. The outing is made up. What touches the land itself needs Apple's
/// pictures of it, once, and is skipped without them.
@MainActor final class ReplayTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }
    private var app: XCUIApplication!
    private var land: XCUIElement { app.descendants(matching: .any)["world"].firstMatch }
    private var line: XCUIElement { app.descendants(matching: .any)["heightLine"].firstMatch }
    private var spot: String { app.staticTexts["spot"].firstMatch.label }
    private func at(_ x: Double, _ y: Double) -> XCUICoordinate { land.coordinate(withNormalizedOffset: .init(dx: x, dy: y)) }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func open(_ outing: String = "dawn") {
        app = Trip.open(["-noaccount", "-outing", outing, "-clock", "9:10", "-photofixture"])
        XCTAssertTrue(land.waitForExistence(timeout: 30), "no land"); XCTAssertEqual(land.label, "Your route on a map of the land")
        XCTAssertTrue(app.staticTexts["spot"].firstMatch.waitForExistence(timeout: 5))
    }
    private func slide(to x: Double, from: Double = 0.5) {
        line.coordinate(withNormalizedOffset: .init(dx: from, dy: 0.5)).press(forDuration: 0.05, thenDragTo: line.coordinate(withNormalizedOffset: .init(dx: x, dy: 0.5)))
    }
    /// Whether the land shows this place too. Without its pictures it says so after it.
    private func shows(_ place: String) -> Bool { (land.value as? String)?.hasPrefix(place) == true }

    /// The height line and the route move the same place; letting go keeps it; the far end is the whole outing again.
    func testSlide() throws {
        open()
        let end = spot
        // The pictures are there once a hand can turn the land; then back to the whole way. The page itself stays where it was.
        let back = try OutingTests.turn(app, at: 0.6, sign: "Back to the whole way")
        XCTAssertEqual(spot, end, "turning the land moved through the outing"); back.tap()
        OutingTests.show(app.staticTexts["spot"].firstMatch, in: app)
        slide(to: 0.3)
        let there = spot
        XCTAssertNotEqual(there, end); XCTAssertTrue(shows(there), "the land and the height line show two places"); shot("on the way")
        // The land goes behind the marker, which then stands in the middle of the view: a finger on it goes along the way.
        sleep(2); XCTAssertEqual(spot, there, "letting go lost the place")
        at(0.54, 0.36).press(forDuration: 0.05, thenDragTo: at(0.61, 0.16))
        XCTAssertNotEqual(spot, there, "the finger on the route did nothing"); XCTAssertTrue(shows(spot)); shot("along the route")
        slide(to: 1, from: 0.6)
        XCTAssertEqual(spot, end); shot("whole")
    }

    /// Play opens the whole screen and goes along the way. A hand on the land stops it where it is, the button goes on from
    /// there, and at the end it rests on the whole way, still open. Closed, the page is as it was.
    func testPlay() throws {
        open("day")
        let end = spot, play = app.buttons["play"].firstMatch, words = app.staticTexts["spotOpen"].firstMatch
        try OutingTests.turn(app, at: 0.6, sign: "Back to the whole way").tap()
        XCTAssertEqual(play.label, "Play the outing"); XCTAssertGreaterThanOrEqual(min(play.frame.width, play.frame.height), 44)
        play.tap()
        XCTAssertTrue(words.waitForExistence(timeout: 5), "it does not open the whole screen")
        XCTAssertTrue(Trip.until(play, "label == 'Pause'"), "it does not play"); shot("playing")
        XCTAssertFalse(play.frame.intersects(words.frame), "the button lies on the words")
        _ = try OutingTests.turn(app, at: 0.5, sign: "Back to the whole way")
        XCTAssertTrue(Trip.until(play, "label == 'Play the outing'", 2), "a hand did not take over"); shot("taken over")
        let there = words.label
        XCTAssertNotEqual(there, end, "it was over before the hand came: nothing was tested")
        play.tap()
        XCTAssertTrue(Trip.until(play, "label == 'Pause'")); XCTAssertTrue(Trip.until(words, "label != '\(there)'"), "it did not go on")
        XCTAssertTrue(Trip.until(play, "label == 'Play the outing'", 20), "it never ends")
        XCTAssertEqual(words.label, end, "it does not end at the end"); XCTAssertTrue(app.buttons["Close"].firstMatch.exists, "the end closed it"); shot("ended")
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["summary"].firstMatch.waitForExistence(timeout: 5)); XCTAssertEqual(spot, end); shot("closed")
    }

    /// The page scrolls also from a finger that starts on the height line and goes up, and that moves no marker.
    func testThePageStillScrolls() {
        open()
        OutingTests.show(app.staticTexts["spot"].firstMatch, in: app)
        let before = spot, name = app.staticTexts["dayAndKind"].firstMatch, top = name.frame.minY
        line.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.6)).press(forDuration: 0.03, thenDragTo: line.coordinate(withNormalizedOffset: .init(dx: 0.52, dy: -2.2)))
        // Its end comes after 55 points.
        XCTAssertLessThan(name.frame.minY, top - 40, "the page did not scroll from the height line"); XCTAssertEqual(spot, before, "scrolling moved the marker")
        shot("scrolled")
    }

    /// Opened from History, where a swipe to the right goes back: neither from the land nor from the height line.
    func testASlideToTheRightStaysOnThePage() {
        app = Trip.open(["-noaccount", "-outing", "history", "-clock", "9:10"])
        let row = app.buttons["outing"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20)); row.tap()
        XCTAssertTrue(line.waitForExistence(timeout: 10)); OutingTests.show(app.staticTexts["spot"].firstMatch, in: app)
        slide(to: 0.2); slide(to: 0.8, from: 0.2)
        XCTAssertTrue(line.isHittable, "a slide on the height line left the page")
        at(0.62, 0.6).press(forDuration: 0.05, thenDragTo: at(0.95, 0.6))
        XCTAssertFalse(app.staticTexts["History"].waitForExistence(timeout: 1.5), "turning the land left the page"); XCTAssertTrue(line.isHittable); shot("from History")
    }

    /// The film's page. It is made from the heights of the land, which come over the network once.
    private func film() throws -> XCUIElement {
        open()
        let row = app.buttons["Save film"].firstMatch
        OutingTests.show(row, in: app); row.tap()
        let last = app.images["The end of the film"].firstMatch, trouble = app.staticTexts["trouble"].firstMatch
        for _ in 0..<20 where !last.waitForExistence(timeout: 1) { if trouble.exists { throw XCTSkip(trouble.label) } }
        XCTAssertTrue(last.exists, "no picture of the film"); shot("film page")
        return app.buttons.matching(NSPredicate(format: "identifier == 'actionMain' AND label == 'Save film'")).firstMatch
    }
    /// Cancelled halfway, the page is as it was.
    func testFilm() throws {
        let go = try film()
        go.tap()
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 10)); shot("being made"); cancel.tap()
        XCTAssertTrue(go.waitForExistence(timeout: 10), "cancel did not come back"); XCTAssertTrue(go.isEnabled)
    }
    /// A whole one goes to the share sheet. That takes minutes on a simulator, so it runs only when asked: TEST_RUNNER_FILM=1.
    func testAWholeFilm() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["FILM"] == "1", "set TEST_RUNNER_FILM=1")
        try film().tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].firstMatch.waitForExistence(timeout: 240), "no share sheet"); shot("shared")
    }
}
