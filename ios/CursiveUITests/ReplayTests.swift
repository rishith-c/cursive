import XCTest

/// Moving through a finished outing with real touches. The outing is made up; the land needs the network once.
@MainActor final class ReplayTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }
    private var app: XCUIApplication!
    private var land: XCUIElement { app.descendants(matching: .any)["land"].firstMatch }
    private var line: XCUIElement { app.descendants(matching: .any)["heightLine"].firstMatch }
    private var spot: String { app.staticTexts["spot"].firstMatch.label }
    private func at(_ x: Double, _ y: Double) -> XCUICoordinate { land.coordinate(withNormalizedOffset: .init(dx: x, dy: y)) }
    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func open(_ outing: String = "dawn", _ more: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-outing", outing, "-clock", "9:10", "-photofixture"] + more
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Your route on the land'")).firstMatch.waitForExistence(timeout: 60), "no land")
        sleep(1)
    }
    private func slide(to x: Double, from: Double = 0.5) {
        line.coordinate(withNormalizedOffset: .init(dx: from, dy: 0.5)).press(forDuration: 0.05, thenDragTo: line.coordinate(withNormalizedOffset: .init(dx: x, dy: 0.5)))
    }

    /// The height line and the route move the same place; letting go keeps it; the far end is the whole outing again.
    func testSlide() {
        open()
        let end = spot
        slide(to: 0.3); sleep(2)
        let there = spot
        XCTAssertNotEqual(there, end); XCTAssertEqual(land.value as? String, there)
        sleep(2); XCTAssertEqual(spot, there, "letting go lost the place"); shot("on the way")
        // On the land itself, from the marker, which is in the middle of the view.
        at(0.49, 0.57).press(forDuration: 0.05, thenDragTo: at(0.56, 0.44)); sleep(2)
        let further = spot
        XCTAssertNotEqual(further, there, "the finger on the route did nothing"); shot("along the route")
        slide(to: 1, from: 0.6); sleep(2)
        XCTAssertEqual(spot, end); shot("whole")
    }

    /// What `-flight` tells: how the camera looks, how far it is from the marker and from the end of the way, the marker,
    /// whether the finer ground is there, and how far the land is open to the whole screen.
    private struct Flight { var yaw = 0.0, pitch = 0.0, far = 0.0, s = 0.0, moves = 0.0, end = 0.0, fine = 0.0, open = 0.0 }
    private var flight: Flight {
        let n = ((land.value as? String) ?? "").split(separator: " ").compactMap { Double($0) }
        XCTAssertEqual(n.count, 8, "\(land.value ?? "")")
        return n.count == 8 ? Flight(yaw: n[0], pitch: n[1], far: n[2], s: n[3], moves: n[4], end: n[5], fine: n[6], open: n[7]) : Flight()
    }
    /// Nothing is measured before the finer ground is there and everything rests.
    @discardableResult private func ready() -> Flight {
        for _ in 0..<80 { let f = flight; if f.fine == 1, f.moves == 0 { return f }; usleep(500_000) }
        XCTFail("no finer ground, or it never rests"); return flight
    }

    /// One finger turns the land with momentum, a double tap shows it whole, two bring it nearer and open it to the whole
    /// screen; none of them moves through the outing. Thrown down it closes, and the page is as it was.
    func testHoldTheLand() {
        open("dawn", ["-flight"])
        let first = ready(), title = app.staticTexts["dayAndKind"].firstMatch.frame
        for x in [1.0, 0.4] {
            if x < 1 { slide(to: x); sleep(1); XCTAssertLessThan(ready().far, first.far * 0.8) }
            let rest = flight
            at(0.85, 0.7).press(forDuration: 0.05, thenDragTo: at(0.5, 0.7)); sleep(1)
            let turned = ready()
            XCTAssertGreaterThan(abs(turned.yaw - rest.yaw), 0.4, "one finger did not turn it"); XCTAssertEqual(turned.s, rest.s, accuracy: 0.01); shot("turned \(x)")
            at(0.93, 0.4).press(forDuration: 0.05, thenDragTo: at(0.93, 0.75), withVelocity: .slow, thenHoldForDuration: 0.2); sleep(1)
            XCTAssertGreaterThan(ready().pitch, turned.pitch + 0.1, "up and down does not tilt it"); XCTAssertEqual(flight.open, 0); shot("tilted \(x)")
            at(0.12, 0.5).doubleTap(); sleep(1)
            XCTAssertEqual(ready().end, first.end, accuracy: 1)
            let before = flight
            land.pinch(withScale: 2, velocity: 1.5); sleep(1)
            let near = ready()
            XCTAssertEqual(near.open, 1, "a pinch did not open it"); XCTAssertLessThan(near.far, before.far * 0.75, "a pinch did not bring it nearer"); XCTAssertEqual(near.s, rest.s, accuracy: 0.01, "a pinch moved the marker"); shot("near \(x)")
            XCTAssertFalse(app.buttons["actionMain"].firstMatch.isHittable, "the page is still there"); XCTAssertTrue(app.staticTexts["spotOpen"].firstMatch.isHittable)
            at(0.9, 0.35).press(forDuration: 0.05, thenDragTo: at(0.9, 0.5), withVelocity: .slow, thenHoldForDuration: 0.2); sleep(1)
            XCTAssertEqual(ready().open, 1, "tilting it closed it")
            // Thrown down, then by its button.
            if x < 1 { app.buttons["Close"].firstMatch.tap() } else { at(0.9, 0.3).press(forDuration: 0.02, thenDragTo: at(0.9, 0.62), withVelocity: 2200, thenHoldForDuration: 0) }
            sleep(1); let back = ready()
            XCTAssertEqual(back.open, 0, "it did not close"); XCTAssertEqual(back.s, rest.s, accuracy: 0.01); XCTAssertEqual(app.staticTexts["dayAndKind"].firstMatch.frame, title, "the page moved")
            at(0.12, 0.5).doubleTap(); sleep(1)
            let whole = ready()
            XCTAssertEqual(whole.yaw.truncatingRemainder(dividingBy: 2 * .pi), first.yaw.truncatingRemainder(dividingBy: 2 * .pi), accuracy: 0.02); XCTAssertEqual(whole.end, first.end, accuracy: 1)
            shot("whole again \(x)")
        }
    }

    /// Opens to the whole screen and plays through; stops for a finger and the button, goes on from there, and rests at the
    /// whole view, still open. Nothing the finger does ends the replay.
    func testPlay() {
        open("day", ["-flight"])
        let first = ready(), play = app.buttons["play"].firstMatch
        XCTAssertEqual(play.label, "Play the outing"); XCTAssertGreaterThanOrEqual(play.frame.width, 44)
        play.tap(); sleep(3)
        XCTAssertEqual(play.label, "Pause"); XCTAssertEqual(flight.open, 1); shot("playing")
        at(0.9, 0.7).press(forDuration: 0.05, thenDragTo: at(0.7, 0.7)); sleep(1)
        let there = ready()
        XCTAssertEqual(play.label, "Play the outing", "a touch did not take over"); XCTAssertTrue(there.s > 5 && there.s < 290, "\(there.s)"); XCTAssertEqual(there.open, 1, "a touch ended the replay")
        shot("taken over"); XCTAssertFalse(play.frame.intersects(app.staticTexts["spotOpen"].firstMatch.frame))
        play.tap(); sleep(2); play.tap(); sleep(1)
        XCTAssertGreaterThan(ready().s, there.s, "it did not go on from the place"); XCTAssertEqual(play.label, "Play the outing")
        play.tap()
        let ended = NSPredicate(format: "label == 'Play the outing'")
        XCTAssertEqual(XCTWaiter.wait(for: [expectation(for: ended, evaluatedWith: play)], timeout: 25), .completed, "it never ends"); sleep(1)
        XCTAssertEqual(ready().s, first.s, accuracy: 0.01); XCTAssertEqual(flight.open, 1); shot("ended")
        app.buttons["Close"].firstMatch.tap(); sleep(1)
        XCTAssertEqual(ready().far, first.far, accuracy: 1); XCTAssertEqual(flight.open, 0); shot("closed")
    }

    /// The page scrolls under the land, also from a finger that starts on the height line and goes up; neither moves the
    /// marker. A slide to the right does not leave the page.
    func testThePageStillScrolls() {
        open("dawn", ["-flight"])
        let first = ready(), title = app.staticTexts["dayAndKind"].firstMatch, top = title.frame.minY
        line.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.6)).press(forDuration: 0.03, thenDragTo: line.coordinate(withNormalizedOffset: .init(dx: 0.52, dy: -2.2)))
        sleep(1)
        XCTAssertLessThan(title.frame.minY, top - 60, "the page did not scroll from the height line"); XCTAssertEqual(flight.s, first.s, accuracy: 0.01, "scrolling moved the marker")
        shot("scrolled")
    }

    /// Opened from History, where a swipe to the right goes back: neither from the land nor from the height line.
    func testASlideToTheRightStaysOnThePage() {
        app = XCUIApplication(); app.launchArguments = ["-outing", "history", "-clock", "9:10"]; app.launch()
        let row = app.buttons.matching(identifier: "outing").element(boundBy: 0)
        XCTAssertTrue(row.waitForExistence(timeout: 20)); OutingTests.tap(row, in: app)
        XCTAssertTrue(line.waitForExistence(timeout: 10)); sleep(4)
        slide(to: 0.2); slide(to: 0.8, from: 0.2); sleep(1)
        XCTAssertTrue(line.exists, "a slide on the height line left the page"); let there = spot
        at(0.62, 0.75).press(forDuration: 0.05, thenDragTo: at(0.95, 0.75)); sleep(2)
        XCTAssertTrue(line.exists, "turning the land left the page"); XCTAssertEqual(spot, there); shot("from History")
    }

    /// The film: its page, a cancel halfway that leaves the page as it was, then a whole one that goes to the share sheet.
    func testFilm() {
        open()
        let save = app.buttons["Save film"].firstMatch
        for _ in 0..<6 where !(save.exists && save.isHittable && save.frame.maxY < app.buttons["View history"].firstMatch.frame.minY - 60) { app.swipeUp() }
        save.tap()
        let last = app.images["The end of the film"].firstMatch, go = app.buttons["actionMain"].firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 30), "no picture of the film"); shot("film page")
        go.tap()
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 10)); shot("being made"); cancel.tap()
        XCTAssertTrue(go.waitForExistence(timeout: 10), "cancel did not come back"); XCTAssertEqual(go.label, "Save film")
        go.tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].firstMatch.waitForExistence(timeout: 240), "no share sheet"); sleep(2); shot("shared")
    }
}
