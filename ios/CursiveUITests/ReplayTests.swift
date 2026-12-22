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

    /// What `-flight` tells: how the camera looks, how far it is from the marker and from the end of the way, and the marker.
    private struct Flight { var yaw = 0.0, pitch = 0.0, far = 0.0, s = 0.0, moves = 0.0, end = 0.0 }
    private var flight: Flight {
        let n = ((land.value as? String) ?? "").split(separator: " ").compactMap { Double($0) }
        XCTAssertEqual(n.count, 6, "\(land.value ?? "")")
        return n.count == 6 ? Flight(yaw: n[0], pitch: n[1], far: n[2], s: n[3], moves: n[4], end: n[5]) : Flight()
    }

    /// One finger turns the land with momentum, two bring it nearer, a double tap shows it whole, and none of them moves
    /// through the outing; also on the way, where the line fills more of the view.
    func testHoldTheLand() {
        open("dawn", ["-flight"])
        let first = flight
        for x in [1.0, 0.4] {
            if x < 1 { slide(to: x); sleep(3); XCTAssertEqual(flight.moves, 0, "still drawing at rest"); XCTAssertLessThan(flight.far, first.far * 0.8) }
            let rest = flight
            at(0.85, 0.85).press(forDuration: 0.05, thenDragTo: at(0.5, 0.85)); sleep(2)
            let turned = flight
            XCTAssertGreaterThan(abs(turned.yaw - rest.yaw), 0.4, "one finger did not turn it"); XCTAssertEqual(turned.s, rest.s, accuracy: 0.01); shot("turned \(x)")
            at(0.9, 0.5).press(forDuration: 0.05, thenDragTo: at(0.9, 0.85)); sleep(2)
            XCTAssertGreaterThan(flight.pitch, turned.pitch + 0.1, "up and down does not tilt it"); shot("tilted \(x)")
            let before = flight
            land.pinch(withScale: 2, velocity: 1.5); sleep(2)
            XCTAssertLessThan(flight.far, before.far * 0.75, "a pinch did not bring it nearer"); XCTAssertEqual(flight.s, rest.s, accuracy: 0.01, "a pinch moved the marker"); shot("near \(x)")
            land.pinch(withScale: 0.4, velocity: -1.5); sleep(2)
            XCTAssertGreaterThan(flight.far, before.far * 0.8)
            at(0.2, 0.8).doubleTap(); sleep(3)
            let back = flight
            XCTAssertEqual(back.yaw.truncatingRemainder(dividingBy: 2 * .pi), first.yaw.truncatingRemainder(dividingBy: 2 * .pi), accuracy: 0.02); XCTAssertEqual(back.end, first.end, accuracy: 1); XCTAssertEqual(back.s, rest.s, accuracy: 0.01); XCTAssertEqual(back.moves, 0)
            shot("whole again \(x)")
        }
    }

    /// Plays through, stops for the finger and the button, goes on from there, and comes to rest at the whole view.
    func testPlay() {
        open("day", ["-flight"])
        let first = flight, play = app.buttons["play"].firstMatch
        XCTAssertEqual(play.label, "Play the outing"); XCTAssertGreaterThanOrEqual(play.frame.width, 44)
        play.tap(); sleep(3)
        XCTAssertEqual(play.label, "Pause"); shot("playing")
        at(0.85, 0.85).press(forDuration: 0.05, thenDragTo: at(0.6, 0.85)); sleep(2)
        let there = flight
        XCTAssertEqual(play.label, "Play the outing", "a touch did not take over"); XCTAssertTrue(there.s > 5 && there.s < 290, "\(there.s)"); XCTAssertEqual(there.moves, 0)
        shot("taken over"); XCTAssertFalse(play.frame.intersects(app.staticTexts["East Peak"].firstMatch.frame))
        play.tap(); sleep(2); play.tap(); sleep(2)
        let on = flight
        XCTAssertGreaterThan(on.s, there.s, "it did not go on from the place"); XCTAssertEqual(play.label, "Play the outing")
        play.tap(); slide(to: 0.2); sleep(2)
        XCTAssertEqual(play.label, "Play the outing"); XCTAssertEqual(flight.s, 60, accuracy: 15)
        play.tap()
        XCTAssertTrue(app.buttons["Play the outing"].firstMatch.waitForExistence(timeout: 20), "it never ends"); sleep(3)
        XCTAssertEqual(flight.s, first.s, accuracy: 0.01); XCTAssertEqual(flight.far, first.far, accuracy: 8, "not whole again; finer ground may have come in since"); XCTAssertEqual(flight.moves, 0)
    }

    /// The page scrolls under the land, also from a finger that starts on the height line and goes up; neither moves the
    /// marker. A slide to the right does not leave the page.
    func testThePageStillScrolls() {
        open("dawn", ["-flight"])
        let first = flight, title = app.staticTexts["East Peak"].firstMatch, top = title.frame.minY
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
        at(0.62, 0.8).press(forDuration: 0.05, thenDragTo: at(0.95, 0.8)); sleep(2)
        XCTAssertTrue(line.exists, "turning the land left the page"); XCTAssertEqual(spot, there); shot("from History")
    }
}
