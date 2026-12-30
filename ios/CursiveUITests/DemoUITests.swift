import XCTest

/// The demo, for whoever wants to know what they would pay for, opened from the prices: it plays by itself in twenty
/// seconds, goes on and back with a tap, stops when it is told to, lets a finger take the walk, and leaves the prices as they
/// were. "Demo" is on the screen all the time, nothing else opens, and iOS asks for nothing. The way there from the first
/// screen and from the prices of the way in is in `FirstRunTests`. Pictures go to TEST_RUNNER_SHOTS.
@MainActor final class DemoUITests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func shot(_ name: String) {
        let s = XCUIScreen.main.screenshot(), a = XCTAttachment(screenshot: s); a.name = name; a.lifetime = .keepAlways; add(a)
        guard let folder = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? s.pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
    }
    /// The hour and the sentence, as VoiceOver reads them.
    static func words(_ app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)["demoWords"].firstMatch }
    static func said(_ app: XCUIApplication) -> String { words(app).label.replacingOccurrences(of: "\u{202f}", with: " ") }
    static func on(_ app: XCUIApplication) { app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.4)).tap() }
    static func back(_ app: XCUIApplication) { app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.4)).tap() }
    /// Its own title: the link in the prices under it is called the same.
    private func named(_ app: XCUIApplication) -> Bool { app.descendants(matching: .any)["demo"].staticTexts["Demo"].firstMatch.exists }

    private func open(_ args: [String] = []) -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["-doorless", "-noaccount", "-osmfixture", "-peaks", "-skyfixture", "good", "-screen", "pro", "-notpro"] + args; app.launch()
        XCTAssertTrue(app.staticTexts["prices"].firstMatch.waitForExistence(timeout: 30), "no prices")
        // Chosen before, to see that it is still chosen after.
        let month = app.buttons["plan.monthly"].firstMatch
        for _ in 0..<8 where !month.isHittable { app.swipeUp(velocity: .slow) }
        month.tap()
        let see = app.buttons["seeDemo"].firstMatch   // under the plans, at the foot of the page
        for _ in 0..<8 where !see.isHittable { app.swipeUp(velocity: .slow) }
        see.tap()
        XCTAssertTrue(Self.words(app).waitForExistence(timeout: 10), "no demo")
        return app
    }
    private func atThePrices(_ app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["prices"].firstMatch.waitForExistence(timeout: 5), "not back at the prices")
        XCTAssertTrue(Self.words(app).waitForNonExistence(timeout: 3), "the demo is still there")
        XCTAssertTrue(app.buttons["plan.monthly"].firstMatch.isSelected, "another plan is chosen now")
    }

    func testItPlaysByItself() {
        let app = open()
        let story = ["Demo, step 1 of 5. 7:00 PM. Sunrise looks good. Leave by 5:10 AM.", "Demo, step 2 of 5. 7:06 PM. Maya’s in. “I’ll bring coffee.”",
                     "Demo, step 3 of 5. 5:10 AM. Time to leave. Feels like 46°.", "Demo, step 4 of 5. 7:11 AM. At the lookout.", "Demo, step 5 of 5. 7:21 AM. You beat sunrise by 10 minutes."]
        for (i, line) in story.enumerated() {
            // Every question to the page holds it up for a moment, and the demo's clock with it: few of them, and no limit
            // of time here. That it takes twenty seconds is in DemoTests.
            for _ in 0..<30 where Self.said(app) != line { moment(0.4) }
            XCTAssertEqual(Self.said(app), line); XCTAssertTrue(named(app), "it does not say that it is a demo")
            shot("demo-\(i + 1)")
        }
        let end = app.descendants(matching: .any)["demo"].buttons["See prices"].firstMatch
        for _ in 0..<20 where !end.exists { moment(1) }
        XCTAssertTrue(end.exists, "no way on at its end")
        XCTAssertTrue(app.buttons["Replay"].exists); XCTAssertTrue(named(app)); shot("demo-6-end")
        XCTAssertFalse(XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch.exists, "iOS asks something")
        // Pressed where a finger would: while the cloud drifts, iOS's own look at what stands there is sometimes an old one.
        end.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); atThePrices(app); shot("demo-7-prices")
        XCTAssertFalse(app.descendants(matching: .any)["tabBar"].firstMatch.isHittable, "the app is open")
    }

    func testByHand() {
        let app = open()
        app.buttons["Pause"].tap(); let first = Self.said(app); moment(4)
        XCTAssertEqual(Self.said(app), first, "it goes on while it is paused")
        Self.on(app); Self.on(app); XCTAssertTrue(Self.said(app).hasPrefix("Demo, step 3 of 5. 5:10 AM."), Self.said(app))
        Self.back(app); XCTAssertTrue(Self.said(app).hasPrefix("Demo, step 2 of 5. 7:06 PM."), Self.said(app))
        Self.on(app); Self.on(app); XCTAssertEqual(Self.said(app), "Demo, step 4 of 5. 6:59 AM. 0.4 mi to the lookout.")
        // The walk goes where the finger takes it, and a tap on it is not a tap on the story.
        let walk = app.descendants(matching: .any)["demoWalk"].firstMatch
        func at(_ x: Double) -> XCUICoordinate { walk.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)) }
        at(0.05).press(forDuration: 0.05, thenDragTo: at(0.6)); moment(); shot("demo-walk")
        XCTAssertEqual(Self.said(app), "Demo, step 4 of 5. 7:06 AM. 0.2 mi to the lookout.")
        at(0.9).tap(); XCTAssertTrue(Self.said(app).hasPrefix("Demo, step 4 of 5."), "a tap on the walk went on")
        app.buttons["Resume"].tap(); XCTAssertTrue(app.buttons["Replay"].waitForExistence(timeout: 12), "it does not go on from there")
        app.buttons["Replay"].tap(); XCTAssertTrue(Self.said(app).hasPrefix("Demo, step 1 of 5."), Self.said(app))
        app.buttons["Close"].firstMatch.tap(); atThePrices(app)
        // Opened again it starts at the beginning.
        app.buttons["seeDemo"].firstMatch.tap(); XCTAssertTrue(Self.words(app).waitForExistence(timeout: 5)); XCTAssertTrue(Self.said(app).hasPrefix("Demo, step 1 of 5."))
        // Left for another app, it waits.
        XCUIDevice.shared.press(.home); moment(); app.activate()
        XCTAssertTrue(app.buttons["Resume"].waitForExistence(timeout: 5), "it went on while nobody was looking")
    }

    /// Nothing cut, covered or off the screen at the largest text, at any of its moments.
    func testLargestText() {
        continueAfterFailure = true
        let app = open(LargestTextTests.largest); app.buttons["Pause"].tap()
        var clocks: Set<Int> = [], problems: [String] = []
        for step in 1...5 {
            XCTAssertTrue(Self.said(app).hasPrefix("Demo, step \(step) of 5."), Self.said(app)); moment()
            let picture = XCUIScreen.main.screenshot(); shot("demo-large-\(step)"); clocks.insert(Int(Self.words(app).frame.minY))
            problems += LargestTextTests.problems(app, picture, step: 0).map { "step \(step): \($0)" }
            if step < 5 { Self.on(app) }
        }
        XCTAssertEqual(clocks.count, 1, "the clock moved: \(clocks)"); XCTAssertEqual(problems, [])
        let end = app.descendants(matching: .any)["demo"].buttons["See prices"].firstMatch
        for _ in 0..<4 where !end.isHittable { app.swipeUp(velocity: .slow) }
        end.tap(); XCTAssertTrue(app.staticTexts["prices"].firstMatch.waitForExistence(timeout: 5))
    }

    /// With VoiceOver on it waits to be told, a step at a time.
    func testReadAloud() {
        let app = open(["-voiceover"]); moment(5)
        XCTAssertTrue(Self.said(app).hasPrefix("Demo, step 1 of 5."), "it went on by itself")
        for step in 2...5 { app.buttons["Next"].tap(); XCTAssertTrue(Self.said(app).hasPrefix("Demo, step \(step) of 5."), Self.said(app)) }
        XCTAssertTrue(app.descendants(matching: .any)["demo"].buttons["See prices"].firstMatch.waitForExistence(timeout: 3))
    }
}
