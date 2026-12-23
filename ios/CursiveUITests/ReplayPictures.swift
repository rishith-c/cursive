import XCTest

/// Pictures of a finished outing at 0, 25, 50, 75 and 100 percent of its height line, for looking at: a hike that starts
/// before sunrise and an evening ride, at normal and at the largest text. TEST_RUNNER_PICTURES is the folder they go to.
@MainActor final class ReplayPictures: XCTestCase {
    func testPictures() throws {
        guard let folder = ProcessInfo.processInfo.environment["PICTURES"] else { throw XCTSkip("set TEST_RUNNER_PICTURES") }
        for (outing, clock) in [("dawn", "9:10"), ("rode", "16:50")] {
            for size in ["normal", "largest"] {
                let app = XCUIApplication()
                app.launchArguments = ["-outing", outing, "-clock", clock, "-photofixture"] + (size == "largest" ? LargestTextTests.largest : [])
                app.launch()
                XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Your route on the land'")).firstMatch.waitForExistence(timeout: 60), "no land")
                sleep(2)
                func shot(_ name: String) throws { try XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appending(path: "\(outing)-\(size)-\(name).png")) }
                try shot("top")
                let line = app.descendants(matching: .any)["heightLine"].firstMatch
                XCTAssertTrue(line.waitForExistence(timeout: 5))
                for _ in 0..<8 where line.frame.maxY > app.frame.height * 0.8 {
                    let from = app.coordinate(withNormalizedOffset: .init(dx: 0.03, dy: 0.7))
                    from.press(forDuration: 0.05, thenDragTo: from.withOffset(.init(dx: 0, dy: -160)), withVelocity: .slow, thenHoldForDuration: 0.2)
                }
                for (name, x) in [("000", 0.0), ("025", 0.25), ("050", 0.5), ("075", 0.75), ("100", 1.0)] {
                    line.coordinate(withNormalizedOffset: .init(dx: x < 0.5 ? x + 0.3 : x - 0.3, dy: 0.5)).press(forDuration: 0.05, thenDragTo: line.coordinate(withNormalizedOffset: .init(dx: x, dy: 0.5)), withVelocity: .default, thenHoldForDuration: 0.2)
                    sleep(3)
                    try shot(name)
                }
                // The whole screen, at the same places: opened by its button, stopped, then along the route by VoiceOver's step.
                app.buttons["play"].firstMatch.tap(); sleep(1)
                for name in ["a", "b", "c", "d", "e"] { try shot("open-\(name)"); usleep(2_200_000) }
                sleep(4); try shot("open-end")
                app.terminate()
            }
        }
    }

    /// Play on the whole screen, for a screen recording; with `MOVIE=all` a turn, the way back and a slide too.
    func testMovie() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["MOVIE"] != nil, "for a recording")
        let app = XCUIApplication(); app.launchArguments = ["-outing", "dawn", "-clock", "9:10", "-photofixture", "-flight"]; app.launch()
        let land = app.descendants(matching: .any)["land"].firstMatch, line = app.descendants(matching: .any)["heightLine"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 60)); sleep(5)
        app.buttons["play"].firstMatch.tap(); sleep(17)
        guard ProcessInfo.processInfo.environment["MOVIE"] == "all" else { return }
        let on = { (e: XCUIElement, x: Double, y: Double) in e.coordinate(withNormalizedOffset: .init(dx: x, dy: y)) }
        on(land, 0.2, 0.72).press(forDuration: 0.05, thenDragTo: on(land, 0.8, 0.7), withVelocity: 260, thenHoldForDuration: 0); sleep(2)
        app.buttons["Close"].firstMatch.tap(); sleep(2)
        on(line, 0.97, 0.5).press(forDuration: 0.1, thenDragTo: on(line, 0.02, 0.5), withVelocity: 180, thenHoldForDuration: 0.3)
        on(line, 0.02, 0.5).press(forDuration: 0.1, thenDragTo: on(line, 1, 0.5), withVelocity: 90, thenHoldForDuration: 0.3); sleep(2)
    }
}
