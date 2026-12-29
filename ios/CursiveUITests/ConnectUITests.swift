import XCTest

/// "Apple Health and Watch" in Settings: how each of the two stands, the one thing to do next, and the workouts that can
/// come in. Health and the watch are made up by switches (`-health`, `-watch`), so iOS is never asked and nothing real is read.
@MainActor final class ConnectUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    /// `-places 0` keeps everything in a store that is thrown away.
    private func open(health: [String], watch: String = "none", _ args: [String] = ["-tab", "You", "-screen", "connect"]) -> XCUIApplication {
        let app = Trip.open(FloatingBarTests.set + ["-places", "0", "-health"] + health + ["-watch", watch] + args)
        if args.contains("connect") { XCTAssertTrue(app.staticTexts["Connect"].firstMatch.waitForExistence(timeout: 20), "the page did not open") }
        return app
    }
    /// A name and its state are read as one: "Apple Health, Not connected".
    private func stands(_ app: XCUIApplication, _ name: String, _ state: String) {
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "\(name), \(state)")).firstMatch.waitForExistence(timeout: 10), "\(name) does not say: \(state)")
    }
    private func says(_ app: XCUIApplication, _ words: String) -> Bool { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch.exists }
    private func plug(_ app: XCUIApplication) -> XCUIElement { app.buttons["plug"].firstMatch }

    /// Reached as somebody does, by its row in Settings.
    func testSettingsLeadsHere() {
        let app = open(health: ["connected"], ["-tab", "You", "-screen", "settings"]), row = app.buttons["connectRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "no row in Settings")
        for _ in 0..<4 where !row.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertGreaterThanOrEqual(row.frame.height, 44); row.tap(); stands(app, "Apple Health", "Connected")
    }

    // MARK: Apple Health

    func testHealthNotAsked() {
        let app = open(health: ["notasked"]); stands(app, "Apple Health", "Not connected"); picture("not asked")
        XCTAssertEqual(plug(app).label, "Connect"); XCTAssertGreaterThanOrEqual(plug(app).frame.height, 44); XCTAssertTrue(plug(app).isHittable)
        XCTAssertTrue(says(app, "Heart rate is read while you move")); XCTAssertTrue(says(app, "We never see any of it"))
        XCTAssertFalse(XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch.exists, "iOS asks before the tap")
    }
    /// Refused, only the Health app can change it: the way there is said, and nothing is promised that does not happen.
    func testHealthRefused() {
        let app = open(health: ["refused"]); stands(app, "Apple Health", "Off"); picture("refused")
        XCTAssertEqual(plug(app).label, "Open Health"); XCTAssertTrue(says(app, "Health, your picture, Apps, Cursive"), "not said where to turn it on")
        XCTAssertFalse(says(app, "Outings are saved as workouts"), "it says that outings are saved, and they are not")
    }
    func testHealthConnected() {
        let app = open(health: ["connected"]); stands(app, "Apple Health", "Connected"); picture("connected")
        XCTAssertFalse(plug(app).exists, "something is left to do"); XCTAssertTrue(says(app, "Outings are saved as workouts"))
    }
    /// Where there is no Health nothing is said about what it would do.
    func testNoHealth() {
        let app = open(health: ["none"]); stands(app, "Apple Health", "Not on this device")
        XCTAssertFalse(plug(app).exists); XCTAssertFalse(says(app, "Outings are saved as workouts")); XCTAssertFalse(says(app, "Heart rate is read"))
    }

    /// The workouts from before: how many there are, nothing before "Add all", then all of them are in.
    func testWorkoutsComeIn() {
        let app = open(health: ["found", "40"]), row = app.buttons["bringIn"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "nothing says that there are workouts"); XCTAssertTrue(row.label.contains("40 workouts found"), row.label); row.tap()
        XCTAssertTrue(app.staticTexts["40 workouts found"].firstMatch.waitForExistence(timeout: 5)); picture("found")
        // By sport, and together they are all of them.
        let sports = ["Run", "Hike", "Ride", "Walk"].map { name in app.descendants(matching: .any).matching(NSPredicate(format: "label MATCHES %@", name + ", \\d+")).firstMatch }
        XCTAssertEqual(sports.compactMap { $0.exists ? Int($0.label.components(separatedBy: ", ")[1]) : nil }.reduce(0, +), 40, "the sports do not add up")
        app.buttons["Not now"].firstMatch.tap(); XCTAssertTrue(row.waitForExistence(timeout: 5)); XCTAssertTrue(row.label.contains("40 workouts found"), "Not now brought some in")
        row.tap(); app.buttons["Add all"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["40 workouts added"].firstMatch.waitForExistence(timeout: 20), "they did not come in"); picture("added")
        app.buttons["Done"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["Connect"].firstMatch.waitForExistence(timeout: 5)); XCTAssertFalse(says(app, "40 workouts found"), "the same ones are offered again")
    }

    // MARK: The watch

    func testNoWatch() {
        let app = open(health: ["connected"]); stands(app, "Apple Watch", "No watch paired")
        XCTAssertFalse(app.switches["watchAlong"].exists); XCTAssertFalse(says(app, "GPS and heart rate from your wrist"), "it tells about a watch nobody has")
    }
    func testWatchWithoutCursive() {
        let app = open(health: ["connected"], watch: "missing"); stands(app, "Apple Watch", "Not installed"); picture("watch missing")
        XCTAssertEqual(plug(app).label, "Install on your watch"); XCTAssertFalse(app.switches["watchAlong"].exists, "a watch without Cursive cannot start along")
    }
    func testWatchReady() {
        let app = open(health: ["connected"], watch: "ready"); stands(app, "Apple Watch", "Connected"); picture("watch ready")
        XCTAssertFalse(plug(app).exists); XCTAssertTrue(says(app, "GPS and heart rate from your wrist")); XCTAssertTrue(app.switches["watchAlong"].firstMatch.exists, "no switch for the watch")
    }
    func testWatchJoined() { let app = open(health: ["connected"], watch: "joined"); stands(app, "Apple Watch", "Connected") }
    func testWatchLost() { let app = open(health: ["connected"], watch: "lost"); stands(app, "Apple Watch", "Not reachable"); XCTAssertFalse(plug(app).exists, "a button that cannot help") }

    /// The sign beside Start and the switch on the page are one setting, which is kept. It ends as it began.
    func testTheWatchStartsAlong() {
        func start() -> XCUIApplication {
            let app = open(health: ["connected"], watch: "ready", ["-tab", "Home"]), button = app.buttons["startWorkout"].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 20)); button.tap(); XCTAssertTrue(app.buttons["startAlong"].firstMatch.waitForExistence(timeout: 10), "no watch beside Start"); return app
        }
        var app = start()
        let sign = app.buttons["startAlong"].firstMatch, go = app.buttons["Start"].firstMatch, was = sign.value as? String ?? "", other = was == "On" ? "Off" : "On"
        XCTAssertTrue(["On", "Off"].contains(was), was); XCTAssertGreaterThanOrEqual(min(sign.frame.width, sign.frame.height), 44)
        XCTAssertEqual(sign.frame.midY, go.frame.midY, accuracy: 2, "it does not stand beside Start"); XCTAssertFalse(sign.frame.intersects(go.frame)); picture("beside Start")
        sign.tap(); XCTAssertTrue(Trip.until(sign, "value == '\(other)'"), "a tap changes nothing"); app.terminate()
        app = open(health: ["connected"], watch: "ready")
        let along = app.switches["watchAlong"].firstMatch, on = other == "On" ? "1" : "0"
        XCTAssertTrue(along.waitForExistence(timeout: 10)); XCTAssertEqual(along.value as? String, on, "the switch says something else than the sign")
        along.tap(); XCTAssertTrue(Trip.until(along, "value != '\(on)'"), "the switch does not turn")
    }
    /// Without a watch that is ready there is only Start.
    func testOnlyStartWithoutAWatch() {
        let app = open(health: ["connected"], watch: "missing", ["-tab", "Home"]), button = app.buttons["startWorkout"].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20)); button.tap()
        XCTAssertTrue(app.buttons["Start"].firstMatch.waitForExistence(timeout: 10), "no Start"); XCTAssertFalse(app.buttons["startAlong"].exists)
    }

    // MARK: The largest text

    func testLargestToDo() { largest(health: "notasked", watch: "missing") }
    func testLargestRefused() { largest(health: "refused", watch: "ready") }
    private func largest(health: String, watch: String) {
        continueAfterFailure = true
        let app = open(health: [health], watch: watch, ["-tab", "You", "-screen", "connect"] + LargestTextTests.largest), last = app.descendants(matching: .any)["We never see any of it"].firstMatch
        var problems: [String] = []
        for step in 0..<8 {
            moment(0.5); picture("\(health) \(watch) \(step)"); problems += LargestTextTests.problems(app, XCUIScreen.main.screenshot(), step: step)
            if last.exists, last.frame.maxY < app.windows.firstMatch.frame.maxY - 20 { break }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.7))
            from.press(forDuration: 0.01, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -400)), withVelocity: .fast, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(last.exists && last.frame.maxY < app.windows.firstMatch.frame.maxY, "the last line cannot be reached"); XCTAssertEqual(Set(problems), [])
    }
}
