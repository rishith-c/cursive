import CoreLocation
import XCTest

/// The page a workout is set up on, opened by the round Start beside the tabs: a sport and an amount are set and kept, a
/// ready one shows its steps before it starts, a loop is found, and Start counts down. The phone stands at the city hall of
/// San Francisco. What was set up stays on the simulator, so every test first chooses what it needs; what is recorded is
/// thrown away. Pictures go to TEST_RUNNER_SHOTS.
@MainActor final class WorkoutsUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func shot(_ name: String) {
        let s = XCUIScreen.main.screenshot(), a = XCTAttachment(screenshot: s); a.name = name; a.lifetime = .keepAlways; add(a)
        guard let folder = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? s.pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
    }
    private func open(_ more: [String] = []) -> XCUIApplication {
        OutingTests.stand()
        let app = Trip.open(Trip.places + ["-pro", "-places", "0", "-health", "connected"] + more)
        OutingTests.ready(app); setUp(app)
        return app
    }
    private func setUp(_ app: XCUIApplication) {
        let start = app.buttons["startWorkout"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10), "no Start beside the tabs"); start.tap()
        XCTAssertTrue(app.buttons["sport"].firstMatch.waitForExistence(timeout: 10), "the page did not open")
    }
    private func choose(_ words: String..., in app: XCUIApplication) {
        for word in words {
            let b = app.buttons[word].firstMatch
            XCTAssertTrue(b.waitForExistence(timeout: 5), "no \(word)"); b.tap()
            XCTAssertTrue(Trip.until(b, "isSelected == true", 2), "\(word) is not chosen")
        }
    }
    private func amount(_ app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)["amount"].firstMatch }
    /// "3 miles" is 3, wherever the simulator lives.
    private func number(_ app: XCUIApplication) -> Double {
        (amount(app).value as? String).flatMap { $0.split(separator: " ").first }.flatMap { Double($0) } ?? -1
    }
    private func ready(_ name: String, _ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier == 'readyMade' AND label BEGINSWITH %@", name)).firstMatch
    }

    func testThePageOpens() {
        let app = open()
        for sport in ["Run", "Walk", "Hike", "Ride"] { XCTAssertTrue(app.buttons[sport].firstMatch.exists, "no \(sport)") }
        let start = OutingTests.sign(app), loop = app.buttons["Find a loop"].firstMatch
        choose("Run", "Open", in: app); shot("workouts-open")
        XCTAssertTrue(amount(app).waitForNonExistence(timeout: 2), "an open run has an amount"); XCTAssertFalse(loop.exists)
        XCTAssertTrue(app.switches["Spoken cues"].firstMatch.exists, "no Spoken cues"); XCTAssertTrue(start.isHittable, "no Start")
        choose("Distance", in: app); XCTAssertTrue(loop.waitForExistence(timeout: 2), "no loop for a distance"); shot("workouts-distance")
        choose("Time", in: app); XCTAssertTrue(loop.waitForNonExistence(timeout: 2), "a loop for a time"); shot("workouts-time")
        choose("Ride", "Distance", in: app); XCTAssertTrue(amount(app).exists); XCTAssertTrue(loop.waitForNonExistence(timeout: 2), "a loop for a ride")
        // Each is a target, and what is chosen first lies clear of the button.
        for b in ["Run", "Time", "Close"] {
            let f = app.buttons[b].firstMatch.frame
            XCTAssertGreaterThanOrEqual(min(f.width, f.height), 44, b); XCTAssertLessThanOrEqual(f.maxY, start.frame.minY, "\(b) is under Start")
        }
        XCTAssertGreaterThanOrEqual(start.frame.height, 44)
        app.buttons["Close"].firstMatch.tap(); XCTAssertTrue(app.buttons["startWorkout"].firstMatch.waitForExistence(timeout: 5), "Close does not close")
    }

    /// With a watch that is ready, a sign beside Start says whether it records along.
    func testTheWatchBesideStart() {
        let app = open(["-watch", "ready"]), along = app.buttons["startAlong"].firstMatch
        XCTAssertTrue(along.waitForExistence(timeout: 5), "no watch beside Start"); shot("workouts-watch")
        XCTAssertGreaterThanOrEqual(min(along.frame.width, along.frame.height), 44); XCTAssertFalse(along.frame.intersects(OutingTests.sign(app).frame))
        let was = along.value as? String
        along.tap(); XCTAssertTrue(Trip.until(along, "value != '\(was ?? "")'", 3), "a tap changes nothing")
        along.tap(); XCTAssertTrue(Trip.until(along, "value == '\(was ?? "")'", 3))
    }

    func testASportAndItsDistanceAreKept() {
        var app = open()
        choose("Hike", "Distance", in: app)
        let was = number(app); XCTAssertGreaterThan(was, 0)
        // To the right is more, to the left less, a step at a time.
        func drag(_ by: CGFloat) {
            let from = amount(app).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: by, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        let on = was > 50 ? CGFloat(-120) : 120
        drag(on); let far = number(app)
        XCTAssertTrue(on > 0 ? far > was : far < was, "the finger changed \(was) to \(far)"); XCTAssertEqual((far * 4).rounded(), far * 4, "\(far) is no whole step")
        drag(-60 * (on > 0 ? 1 : -1)); let now = number(app)
        XCTAssertTrue(on > 0 ? now < far : now > far, "and back changed \(far) to \(now)")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "a drag opened the keyboard")

        // Another sport has its own amount, and the first one is there again after it.
        choose("Walk", in: app); choose("Hike", in: app); XCTAssertEqual(number(app), now)
        app.terminate(); app = open()
        XCTAssertTrue(app.buttons["Hike"].firstMatch.isSelected, "the sport was forgotten"); XCTAssertTrue(app.buttons["Distance"].firstMatch.isSelected)
        XCTAssertEqual(number(app), now, "the distance was forgotten")
    }

    func testAnAmountIsTyped() {
        let app = open()
        choose("Run", "Distance", in: app)
        func type(_ text: String) {
            amount(app).tap(); XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "no keyboard")
            if !text.isEmpty { app.typeText(text) }
            shot("workouts-typing"); app.buttons["typed"].firstMatch.tap()
            XCTAssertTrue(amount(app).waitForExistence(timeout: 5)); XCTAssertTrue(OutingTests.sign(app).waitForExistence(timeout: 5), "Start did not come back")
        }
        type("4.5"); XCTAssertEqual(number(app), 4.5)
        type(""); XCTAssertEqual(number(app), 4.5, "nothing typed changed it")
        type("9999"); XCTAssertLessThanOrEqual(number(app), 160, "no limit")
        // Choosing something else ends the typing, and what was typed counts.
        amount(app).tap(); XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5)); app.typeText("3")
        choose("Time", in: app); XCTAssertFalse(app.keyboards.firstMatch.waitForExistence(timeout: 1), "the keyboard stays")
        choose("Distance", in: app); XCTAssertEqual(number(app), 3)
    }

    /// The ready ones of a sport stand on the page itself, no longer behind a line of their own.
    func testAReadyMadeOneShowsItsSteps() {
        let app = open()
        choose("Run", in: app)
        XCTAssertFalse(app.buttons["Ready-made workouts"].exists)
        for name in ["Run and walk", "Six pickups"] { XCTAssertTrue(ready(name, app).waitForExistence(timeout: 5), "no \(name)"); XCTAssertGreaterThanOrEqual(ready(name, app).frame.height, 44) }
        OutingTests.show(ready("Six pickups", app), in: app); ready("Six pickups", app).tap()
        let rounds = app.staticTexts["6 rounds"].firstMatch
        XCTAssertTrue(rounds.waitForExistence(timeout: 5), "no steps"); shot("workouts-steps")
        for step in ["Easy, 5 minutes", "Fast, 1 minute", "Easy, 1 minute"] { XCTAssertTrue(app.staticTexts[step].firstMatch.exists, "no \(step)") }
        // How often stands beside the pair that comes again, and only that.
        let fast = app.staticTexts["Fast, 1 minute"].firstMatch.frame, easy = app.staticTexts["Easy, 1 minute"].firstMatch.frame
        XCTAssertGreaterThanOrEqual(rounds.frame.midY, fast.minY); XCTAssertLessThanOrEqual(rounds.frame.midY, easy.maxY); XCTAssertGreaterThanOrEqual(rounds.frame.minX, fast.maxX)
        XCTAssertTrue(app.switches["Spoken cues"].firstMatch.exists); XCTAssertTrue(OutingTests.sign(app).isHittable, "no Start")
        app.buttons["Back"].firstMatch.tap(); XCTAssertTrue(ready("Six pickups", app).waitForExistence(timeout: 5))
        // One sport at a time.
        let ride = app.buttons["Ride"].firstMatch
        for _ in 0..<4 where !ride.isHittable { app.swipeDown() }
        choose("Ride", in: app); XCTAssertTrue(ready("Steady spin", app).waitForExistence(timeout: 3)); XCTAssertTrue(ready("Six pickups", app).waitForNonExistence(timeout: 3))
    }

    /// Cancel in the countdown records nothing, and what was set up is there again.
    func testStartCountsDown() {
        let app = open()
        choose("Walk", "Open", in: app)
        let count = app.staticTexts["countdown"].firstMatch
        OutingTests.start(app) { _ in count.exists }
        XCTAssertTrue(count.label.hasPrefix("Starting in"), count.label)
        app.buttons["Cancel"].firstMatch.tap()
        XCTAssertTrue(count.waitForNonExistence(timeout: 5), "Cancel does nothing")
        // It closes the whole cover, down to the tabs.
        if !app.buttons["sport"].firstMatch.exists { setUp(app) }
        XCTAssertTrue(app.buttons["Walk"].firstMatch.isSelected, "the page forgot what was set up"); XCTAssertTrue(app.buttons["Open"].firstMatch.isSelected)
        XCTAssertFalse(app.buttons["recording"].exists, "cancelled, and it records")
    }

    /// The countdown runs out and it records, as the sport that was chosen. Finished, Done leads to You.
    func testAWorkoutIsRecorded() {
        let app = open()
        choose("Walk", "Open", in: app)
        OutingTests.start(app)
        XCTAssertTrue(app.staticTexts["reading"].firstMatch.exists); shot("workouts-recording")
        OutingTests.finish(app)
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' walk'")).firstMatch.waitForExistence(timeout: 5), "another sport was recorded"); shot("workouts-finished")
        done.tap()
        XCTAssertTrue(app.buttons["goal"].firstMatch.waitForExistence(timeout: 10), "Done does not lead to You"); XCTAssertTrue(app.buttons["startWorkout"].firstMatch.exists)
    }

    /// Real ways from Apple Maps. Where it does not answer there is nothing to look at.
    func testALoopIsFound() throws {
        let app = open()
        choose("Run", "Distance", in: app)
        app.buttons["Find a loop"].firstMatch.tap()
        let start = OutingTests.sign(app)
        XCTAssertTrue(app.buttons["Back"].firstMatch.waitForExistence(timeout: 5), "the page did not open"); shot("workouts-looking")
        for _ in 0..<40 where !(start.exists && start.isEnabled) {
            if app.buttons["Try again"].exists { throw XCTSkip("Apple Maps did not answer") }
            usleep(500_000)
        }
        XCTAssertTrue(start.isEnabled, "no loop"); sleep(1); shot("workouts-loop-1")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH 'requested'")).firstMatch.exists)
        let which = app.staticTexts["which"].firstMatch, next = app.buttons["Next loop"].firstMatch
        for _ in 0..<10 where !(next.exists && next.isEnabled) { usleep(500_000) }
        if next.exists, next.isEnabled {
            let first = which.label; next.tap(); XCTAssertTrue(Trip.until(which, "NOT (label BEGINSWITH '\(first.prefix(1))')", 3), "the arrow does nothing"); shot("workouts-loop-2")
            // And back with a swipe over the words.
            which.swipeRight(); XCTAssertTrue(Trip.until(which, "label BEGINSWITH '\(first.prefix(1))'", 3), "the swipe does nothing")
        }
        if app.buttons["Turns"].exists {
            app.buttons["Turns"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["Turns"].firstMatch.waitForExistence(timeout: 5)); sleep(1); shot("workouts-turns")
            app.swipeDown(velocity: .fast); app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap(); sleep(1)
        }
        app.buttons["No route"].firstMatch.tap()
        XCTAssertTrue(app.buttons["sport"].firstMatch.waitForExistence(timeout: 5)); XCTAssertTrue(app.buttons["Distance"].firstMatch.isSelected, "the distance is gone")
    }

    /// At the largest text every line can be read and reached, on the page and on the steps of a ready one.
    func testLargestText() {
        continueAfterFailure = true
        let app = open(LargestTextTests.largest)
        choose("Run", "Distance", in: app); shot("workouts-large")
        let wide = app.windows.firstMatch.frame.width
        for e in [amount(app), app.buttons["Find a loop"].firstMatch, app.buttons["Hike"].firstMatch] {
            XCTAssertGreaterThanOrEqual(e.frame.minX, 23, e.label); XCTAssertLessThanOrEqual(e.frame.maxX, wide - 23, e.label)
        }
        var problems: [String] = []
        func look(_ name: String, _ steps: Int) {
            for step in 0..<steps {
                let picture = XCUIScreen.main.screenshot(); shot("\(name)-\(step)")
                problems += LargestTextTests.problems(app, picture, step: step).map { "\(name) \(step): \($0)" }
                if step < steps - 1 { app.swipeUp(velocity: .slow) }
            }
        }
        look("workouts-large-page", 3)
        let row = ready("Six pickups", app)
        OutingTests.show(row, in: app); row.tap()
        XCTAssertTrue(app.staticTexts["6 rounds"].firstMatch.waitForExistence(timeout: 5)); look("workouts-large-steps", 3)
        XCTAssertEqual(NSOrderedSet(array: problems).array as? [String], [])
    }
}
