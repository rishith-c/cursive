import CoreLocation
import XCTest

/// An outing from its plan to its place in History: the clock, Back, an app killed in the middle, the land that is turned by
/// hand and follows again, and what the finished pages say. What is made here lives in a store that is thrown away.
@MainActor final class OutingTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    // MARK: What the other classes use too

    /// Fixed places, East Peak planned for tomorrow, an empty store, and Health that has been answered.
    static let planned = Trip.places + ["-pro", "-planfixture", "-places", "0", "-health", "connected"]
    /// San Francisco's city hall, 14 miles from East Peak.
    static func stand() { XCUIDevice.shared.location = XCUILocation(location: CLLocation(latitude: 37.7793, longitude: -122.4193)) }
    static func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// The app is there, and nothing an earlier test left behind asks to be saved.
    static func ready(_ app: XCUIApplication) {
        allowLocation(1)
        let bar = app.otherElements["tabBar"].firstMatch, left = app.alerts["Unfinished outing"].firstMatch, end = Date.now + 40
        while !bar.exists, !left.exists, Date.now < end {}
        if left.exists { left.buttons["Save"].tap(); XCTAssertTrue(left.waitForNonExistence(timeout: 5)) }
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "the app did not open")
    }
    /// From the plan for East Peak to its Start button.
    static func open(_ app: XCUIApplication, starts: Bool = true) {
        ready(app)
        Trip.tab(app, "Plans")
        let line = Trip.line(app, "East Peak")
        XCTAssertTrue(line.waitForExistence(timeout: 10), "no plan"); line.tap()
        let go = app.buttons["Go"].firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 10), "no ticket"); go.tap()
        if starts { XCTAssertTrue(sign(app).waitForExistence(timeout: 10), "no Start") }
    }
    /// Start, wherever it stands.
    static func sign(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier IN {'start', 'actionMain'} AND label ENDSWITH 'Start'")).firstMatch
    }
    /// Answers iOS's location question as a person would, if it is asked within so many seconds. Without this XCTest answers
    /// it by itself, and may refuse.
    static func allowLocation(_ wait: Double) {
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if ask.waitForExistence(timeout: wait), ask.buttons["Allow While Using App"].exists { ask.buttons["Allow While Using App"].tap() }
    }
    /// Taps Start and answers what iOS asks before the first recording, until something is there.
    static func start(_ app: XCUIApplication, until there: (XCUIApplication) -> Bool = { on($0) }) {
        sign(app).tap()
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch, end = Date.now + 20
        while !there(app), Date.now < end {
            if let yes = ["Allow While Using App", "Allow", "OK"].map({ ask.buttons[$0].firstMatch }).first(where: \.exists) { yes.tap() }
        }
        XCTAssertTrue(there(app), "nothing began")
    }
    /// Something is recorded: Pause stands there, or Finish once it rests, by hand or by standing still.
    static func on(_ app: XCUIApplication) -> Bool { app.buttons["Pause"].firstMatch.exists || app.buttons["finish"].firstMatch.exists }
    /// Pauses, and holds Finish, as a person does. A moving outing has no Finish.
    static func finish(_ app: XCUIApplication) {
        let hold = app.buttons["finish"].firstMatch
        if !hold.exists { app.buttons["Pause"].firstMatch.tap() }
        XCTAssertTrue(hold.waitForExistence(timeout: 5), "no Finish on a paused outing")
        hold.press(forDuration: 1.1)
    }
    /// Taps a row of a page with the floating bar: scrolls it clear of the bar first, as a person would. `isHittable` says
    /// yes also under the bar.
    static func tap(_ row: XCUIElement, in app: XCUIApplication) {
        let bar = app.otherElements["tabBar"].firstMatch
        for _ in 0..<6 where bar.exists && row.frame.maxY > bar.frame.minY { up(app) }
        XCTAssertFalse(bar.exists && row.frame.maxY > bar.frame.minY, "the row stays under the bar")
        row.tap()
    }
    /// Scrolls until it stands in the upper three quarters of the screen, above any button at the foot.
    static func show(_ e: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(e.waitForExistence(timeout: 10), "\(e) is not on the page")
        var was = CGFloat.infinity
        // At its end the page moves no more.
        while e.frame.maxY > app.frame.height * 0.76, e.frame.maxY < was - 2 { was = e.frame.maxY; up(app) }
    }
    private static func up(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.7)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)), withVelocity: .slow, thenHoldForDuration: 0.1)
    }
    /// Turns the land by hand until the sign to go back stands there. A hand moves it only once Apple's pictures have come,
    /// and those need the network once: without them there is nothing to turn.
    static func turn(_ app: XCUIApplication, at y: Double, sign: String) throws -> XCUIElement {
        let land = any(app, "world"), back = app.buttons[sign].firstMatch
        XCTAssertTrue(land.waitForExistence(timeout: 20), "no land")
        for _ in 0..<12 {
            land.coordinate(withNormalizedOffset: .init(dx: 0.9, dy: y)).press(forDuration: 0.05, thenDragTo: land.coordinate(withNormalizedOffset: .init(dx: 0.6, dy: y)))
            if back.waitForExistence(timeout: 1) { return back }
            if (land.value as? String)?.contains("needs a connection") == true { throw XCTSkip("the pictures of the land did not come") }
        }
        XCTFail("a hand does not turn the land"); return back
    }
    /// How much of the screen is orange, strong and between red and yellow: none of it may be. Every fourth pixel each way.
    static func orange(_ shot: XCUIScreenshot) -> Double {
        let cg = shot.image.cgImage!, w = cg.width / 4, h = cg.height / 4
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let c = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.interpolationQuality = .none; c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let n = stride(from: 0, to: bytes.count, by: 4).count { i in
            let r = Double(bytes[i]), g = Double(bytes[i + 1]), b = Double(bytes[i + 2])
            return r > 128 && r > g && g > b && (r - b) / r > 0.55 && (g - b) / (r - b) > 0.15 && (g - b) / (r - b) < 0.7
        }
        return Double(n) / Double(w * h)
    }

    // MARK: Its own

    private func shot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }
    private func ticket() -> XCUIApplication { let app = Trip.open(Self.planned); Self.open(app); return app }
    private func fixture(_ name: String, _ more: [String] = []) -> XCUIApplication { Trip.open(["-noaccount", "-outing", name, "-clock", "7:08"] + more) }
    /// The moving seconds the page shows.
    private func elapsed(_ app: XCUIApplication) -> Int {
        let time = Trip.text(app, "Moving time")
        XCTAssertTrue(time.waitForExistence(timeout: 5), "no moving time")
        return time.label.split(separator: " ").first { $0.contains(":") }.map { $0.split(separator: ":").reduce(0) { $0 * 60 + (Int($1) ?? 0) } } ?? -1
    }

    /// The clock runs from Start and not before, and leaving the page leaves the recording alone.
    func testTheClockAndBack() {
        Self.stand()
        let app = ticket()
        Thread.sleep(forTimeInterval: 10)   // someone reads the page before they start: the one wait that is the test
        Self.start(app)
        XCTAssertLessThan(elapsed(app), 8, "the clock ran before Start"); shot("recording")
        app.buttons["Back"].firstMatch.tap()
        let strip = app.buttons["recording"].firstMatch
        XCTAssertTrue(strip.waitForExistence(timeout: 10), "no way back to the recording"); shot("after Back")
        XCTAssertTrue(strip.label.contains("East Peak"), strip.label)
        XCTAssertTrue(app.buttons["Back"].firstMatch.isHittable, "the line covers the page's Back")
        XCTAssertGreaterThanOrEqual(strip.frame.height, 44)
        strip.tap()
        XCTAssertTrue(app.buttons["Splits and details"].firstMatch.waitForExistence(timeout: 10), "the line does not open the recording")
        XCTAssertTrue(Self.on(app), "Back threw the recording away"); XCTAssertGreaterThanOrEqual(elapsed(app), 1)
        Self.finish(app)
        XCTAssertTrue(app.staticTexts["notReached"].firstMatch.waitForExistence(timeout: 10))
    }

    /// Killed in the middle, as iOS or a crash would: the outing is offered, goes on, and is not offered again once finished.
    func testAKilledApp() {
        var app = Trip.open(["-noaccount", "-outing", "live", "-real"])
        XCTAssertTrue(app.buttons["Pause"].firstMatch.waitForExistence(timeout: 20), "nothing is recorded")
        let far = app.staticTexts["reading"].firstMatch.label
        app.terminate()

        // In the app's own store: an empty one has no outing to go on with.
        let again = Trip.places + ["-pro", "-health", "connected"]
        app = Trip.open(again)
        let alert = app.alerts["Unfinished outing"].firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30), "the outing was lost"); shot("offer")
        XCTAssertTrue(alert.buttons["Save"].exists)
        alert.buttons["Resume"].tap()
        XCTAssertTrue(app.buttons["Splits and details"].firstMatch.waitForExistence(timeout: 10), "Resume did not open the recording"); shot("resumed")
        XCTAssertEqual(app.staticTexts["reading"].firstMatch.label.prefix(3), far.prefix(3), "the way so far is gone")
        Self.finish(app)
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 10)); XCTAssertTrue(app.staticTexts["dayAndKind"].firstMatch.waitForExistence(timeout: 5)); done.tap()
        XCTAssertTrue(app.otherElements["tabBar"].firstMatch.waitForExistence(timeout: 10), "Done does not lead home")
        app.terminate(); app = Trip.open(again)
        XCTAssertTrue(app.otherElements["tabBar"].firstMatch.waitForExistence(timeout: 30))
        XCTAssertFalse(app.alerts["Unfinished outing"].waitForExistence(timeout: 3), "offered again after Finish")
    }

    /// On the way a hand turns the land. By itself it follows the person again after 14 seconds, also when one plain tap came
    /// after the turn: hands are busy out there. Looking back along the way is on the finished page, no longer here.
    func testTurningTheLandOnTheWay() throws {
        let app = fixture("live"), land = Self.any(app, "world")
        XCTAssertTrue(land.waitForExistence(timeout: 20)); XCTAssertEqual(land.label, "Your route on a map of the land")
        let back = try Self.turn(app, at: 0.5, sign: "Back to you")
        XCTAssertGreaterThanOrEqual(min(back.frame.width, back.frame.height), 44); shot("turned")
        XCTAssertFalse(app.buttons["Back to live"].exists, "turning the land looked back")
        // An orange way, four points wide, would be more than this.
        XCTAssertLessThan(Self.orange(XCUIScreen.main.screenshot()), 0.0015, "orange on the land")
        land.coordinate(withNormalizedOffset: .init(dx: 0.8, dy: 0.5)).tap()
        XCTAssertTrue(back.exists, "one tap already went back")
        XCTAssertTrue(back.waitForNonExistence(timeout: 18), "after a plain tap it never follows again"); shot("follows again")
    }

    /// Everything measured so far, from the button beside Pause.
    func testDetailsOnTheWay() {
        let app = fixture("live"), list = app.buttons["Splits and details"].firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 20))
        let pause = app.buttons["Pause"].firstMatch.frame
        XCTAssertGreaterThanOrEqual(min(pause.width, pause.height), 88, "Pause is small for a hand on the move")
        for b in [list, app.buttons["Spoken cues"].firstMatch] { XCTAssertGreaterThanOrEqual(min(b.frame.width, b.frame.height), 44, b.label) }
        XCTAssertTrue(app.staticTexts["cue"].firstMatch.label.hasPrefix("To the top"), "what is ahead: \(app.staticTexts["cue"].firstMatch.label)")
        list.tap()
        XCTAssertTrue(app.staticTexts["Hike details"].firstMatch.waitForExistence(timeout: 5)); shot("details")
        for name in ["Distance", "Moving time", "Elapsed", "Splits"] {
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch.exists, "no \(name)")
        }
    }

    /// Without a network the numbers and Pause are all there, and the page says why there is no land. Before, during and at
    /// rest nothing is orange: the way is sea glass and white.
    func testWithoutANetworkAndWithoutOrange() {
        for name in ["start", "paused", "live"] {
            let app = fixture(name, ["-offline"]), land = Self.any(app, "world")
            XCTAssertTrue(land.waitForExistence(timeout: 20), name)
            if name == "live" {
                XCTAssertTrue(Trip.until(land, "value CONTAINS 'needs a connection'", 20), "nothing says why there is no land")
                XCTAssertTrue(app.staticTexts["reading"].firstMatch.exists); XCTAssertTrue(app.buttons["Pause"].firstMatch.isHittable)
            }
            shot("offline \(name)")
            XCTAssertLessThan(Self.orange(XCUIScreen.main.screenshot()), 0.0005, "orange on \(name)")
        }
    }

    /// A run leads with its pace, a hike with how far it is.
    func testWhatLeads() {
        for (name, end) in [("run", "/mi now"), ("live", " mi")] {
            let app = fixture(name), big = app.staticTexts["reading"].firstMatch
            XCTAssertTrue(big.waitForExistence(timeout: 20))
            XCTAssertTrue(big.label.hasSuffix(end), "\(name) leads with \(big.label)"); shot("leads \(name)")
        }
    }

    /// Hike, run or ride is chosen in one tap, stays with the outing, and is kept for next time. Finish has to be held. Done
    /// leads to You, where History has it.
    func testARun() {
        Self.stand()
        var app = ticket()
        let run = app.buttons["Run"].firstMatch
        run.tap(); XCTAssertTrue(run.isSelected); shot("start a run")
        Self.start(app)
        if !app.buttons["finish"].firstMatch.exists { app.buttons["Pause"].firstMatch.tap() }
        let hold = app.buttons["finish"].firstMatch
        XCTAssertTrue(hold.waitForExistence(timeout: 5)); hold.tap()
        XCTAssertFalse(app.buttons["Done"].waitForExistence(timeout: 1.5), "one tap ended the outing"); XCTAssertTrue(app.buttons["Resume"].firstMatch.exists)
        Self.finish(app)
        let kind = app.staticTexts["dayAndKind"].firstMatch
        XCTAssertTrue(kind.waitForExistence(timeout: 10)); XCTAssertTrue(kind.label.hasSuffix("Run"), "the outing forgot that it was a run: \(kind.label)"); shot("finished run")
        app.buttons["Done"].firstMatch.tap()
        let history = Self.any(app, "history")
        XCTAssertTrue(history.waitForExistence(timeout: 10), "Done does not lead to You"); XCTAssertTrue(app.buttons["You"].firstMatch.isSelected)
        Self.tap(history, in: app)
        XCTAssertTrue(app.staticTexts["History"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["outing"].firstMatch.label.contains("East Peak"), "History does not have it"); shot("History")

        app.terminate(); app = ticket()
        XCTAssertTrue(app.buttons["Run"].firstMatch.isSelected, "the last choice was not kept")
        app.buttons["Hike"].firstMatch.tap(); XCTAssertTrue(app.buttons["Hike"].firstMatch.isSelected)
    }

    /// Through the whole app with a GPS that moves: 207 metres up to East Peak, a public summit, at nine a second.
    func testAWalkToThePlace() {
        func at(_ north: Double) { XCUIDevice.shared.location = XCUILocation(location: CLLocation(
            coordinate: .init(latitude: 37.9235 + north / 111_195, longitude: -122.5965), altitude: 700, horizontalAccuracy: 5, verticalAccuracy: 5, timestamp: .now)) }
        defer { Self.stand() }
        at(-212)
        let app = ticket()
        app.buttons["Hike"].firstMatch.tap()
        Self.start(app)
        let from = Date.now
        for k in 0...23 { at(-212 + Double(k) * 9); Thread.sleep(until: from + Double(k + 1)) }
        shot("at the place")
        Self.finish(app)
        XCTAssertTrue(app.buttons["Your stamp"].firstMatch.waitForExistence(timeout: 10), "reached the place, and no stamp"); shot("walked")
        let line = app.staticTexts["summary"].firstMatch.label
        XCTAssertTrue(["0.12 mi", "0.13 mi", "0.14 mi"].contains { line.hasPrefix($0) }, "207 m is 0.13 mi, not: \(line)")
        XCTAssertFalse(app.buttons["Your medal"].exists, "a medal for less than a kilometre")
        // Its stamp, all the way into the book on the You tab.
        let stamp = app.buttons["Your stamp"].firstMatch; Self.tap(stamp, in: app)
        let mark = app.buttons["postmark"].firstMatch
        XCTAssertTrue(mark.waitForExistence(timeout: 25), "no stamp was printed"); mark.press(forDuration: 1.2)
        app.buttons["Put it in my book"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Your book"].firstMatch.waitForExistence(timeout: 10), "the book did not open")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'stamp '")).firstMatch.waitForExistence(timeout: 5), "the stamp is not in the book")
        sleep(2); shot("in the book")
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Settings"].firstMatch.waitForExistence(timeout: 5), "Back from the book is not the You tab")
    }

    /// You opens History; History opens an outing; its height line and its route show the same place; deleting it is asked
    /// once more, and the list and the totals follow.
    func testHistory() {
        let app = fixture("you"), history = Self.any(app, "history")
        XCTAssertTrue(history.waitForExistence(timeout: 20)); shot("You")
        XCTAssertTrue(app.buttons["latestRoute"].firstMatch.label.contains("East Peak"))
        Self.tap(history, in: app)
        XCTAssertTrue(app.staticTexts["History"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(Self.any(app, "compare").label.contains("You’ve been here 3 times"), Self.any(app, "compare").label)
        let fastest = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Fastest East Peak hike' AND label CONTAINS '28:31'")).firstMatch
        XCTAssertTrue(fastest.waitForExistence(timeout: 10), "no record")
        app.buttons["Year"].firstMatch.tap()
        // The fixture's are 30, 17, 1 and 0 days old: early in a year some belong to the year before.
        let year = [30, 17, 1, 0].count { Calendar.current.isDate(Calendar.current.date(byAdding: .day, value: -$0, to: .now)!, equalTo: .now, toGranularity: .year) }
        let sums = app.staticTexts["sums"].firstMatch
        XCTAssertTrue(sums.label.hasPrefix("\(year) outing"), sums.label); shot("history")
        app.buttons["outing"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["summary"].firstMatch.waitForExistence(timeout: 10))
        let line = Self.any(app, "heightLine"), spot = app.staticTexts["spot"].firstMatch, end = spot.label
        Self.show(spot, in: app)
        line.coordinate(withNormalizedOffset: .init(dx: 0.9, dy: 0.5)).press(forDuration: 0.05, thenDragTo: line.coordinate(withNormalizedOffset: .init(dx: 0.45, dy: 0.5)))
        XCTAssertNotEqual(spot.label, end, "the height line shows no other place")
        // Without its pictures the land also says so, after the place.
        XCTAssertTrue((Self.any(app, "world").value as? String)?.hasPrefix(spot.label) == true, "the land and the height line show two places"); shot("an outing")
        let delete = app.buttons["Delete outing"].firstMatch
        Self.show(delete, in: app); delete.tap()
        let alert = app.alerts["Delete this outing?"].firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5)); XCTAssertTrue(alert.buttons["Keep it"].exists); shot("delete")
        alert.buttons["Delete"].tap()
        XCTAssertTrue(sums.waitForExistence(timeout: 5), "deleted, and its page stays")
        XCTAssertTrue(Trip.until(sums, "label BEGINSWITH '\(year - 1) outing' OR label BEGINSWITH 'No outings'"), sums.label)
    }

    /// Visits on one route: the difference is of the one chosen, and a split chosen is the place shown.
    func testCompareAndSplits() {
        var app = fixture("history")
        let compare = Self.any(app, "compare")
        Self.show(compare, in: app); compare.tap()
        let words = app.staticTexts["comparing"].firstMatch, versus = app.staticTexts["versus"].firstMatch
        XCTAssertTrue(words.waitForExistence(timeout: 10)); XCTAssertEqual(words.label, "3 hikes on the same 1.12 mi route")
        func visit(_ i: Int) -> XCUIElement { app.buttons.matching(identifier: "visit").element(boundBy: i) }
        XCTAssertTrue(visit(0).label.contains("Personal best"), visit(0).label); XCTAssertTrue(visit(2).label.contains("slower"), visit(2).label)
        XCTAssertTrue(visit(1).isSelected); let first = versus.label
        visit(2).tap()
        XCTAssertTrue(visit(2).isSelected); let second = versus.label
        XCTAssertNotEqual(first, second)
        visit(0).tap()
        XCTAssertEqual(versus.label, second, "the best keeps the visit it was set against"); shot("compare")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Splits of'")).firstMatch.tap()
        let rows = app.buttons.matching(identifier: "split"), spot = app.staticTexts["spot"].firstMatch
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(rows.element(boundBy: 1).isSelected); let there = spot.label
        rows.element(boundBy: 0).tap()
        XCTAssertTrue(rows.element(boundBy: 0).isSelected); XCTAssertNotEqual(spot.label, there); shot("splits")
        // The end of the height line belongs to the last split.
        let line = Self.any(app, "heightLine")
        line.coordinate(withNormalizedOffset: .init(dx: 0.3, dy: 0.5)).press(forDuration: 0.05, thenDragTo: line.coordinate(withNormalizedOffset: .init(dx: 0.98, dy: 0.5)))
        XCTAssertTrue(rows.element(boundBy: 1).isSelected)

        // Different routes are listed and never ranked.
        app = fixture("different")
        let apart = app.staticTexts["comparing"].firstMatch
        XCTAssertTrue(apart.waitForExistence(timeout: 20)); XCTAssertTrue(apart.label.hasPrefix("3 visits"), apart.label); shot("different routes")
        XCTAssertFalse(app.staticTexts["versus"].exists, "a difference between different routes")
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'slower' OR label CONTAINS 'Personal best' OR label CONTAINS ' gained'")).firstMatch.exists)
    }

    /// The phone's share sheet opens with the route in it, as a file that can be kept.
    func testShareRoute() {
        let app = fixture("finished"), share = app.buttons["Share route as GPX"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 20)); XCTAssertTrue(share.isHittable); share.tap()
        // It begins and ends at a door: without them is the first choice.
        let part = app.buttons["Hide start and end"].firstMatch, whole = app.buttons["Whole route"].firstMatch
        XCTAssertTrue(part.waitForExistence(timeout: 5), "it does not ask how much of it"); XCTAssertTrue(whole.exists); XCTAssertLessThan(part.frame.midY, whole.frame.midY); shot("how much"); part.tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].firstMatch.waitForExistence(timeout: 10), "no share sheet"); shot("share sheet")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Save to Files'")).firstMatch.waitForExistence(timeout: 10), "it holds no file")
    }

    /// What a finished outing offers: its medal, its stamp and Done, and no way back into the recording. Without GPS it says so and
    /// shows no number it does not have. With nothing recorded History says how it fills.
    func testFinishedPages() {
        var app = fixture("finished")
        let stamp = app.buttons["Your stamp"].firstMatch
        XCTAssertTrue(stamp.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Back"].exists, "Back after Finish reopens the recording"); XCTAssertTrue(app.buttons["Done"].firstMatch.isHittable)
        Self.tap(stamp, in: app)
        XCTAssertTrue(app.buttons["postmark"].firstMatch.waitForExistence(timeout: 25), "the stamp does not open"); shot("stamp")
        app = fixture("nogps")
        XCTAssertTrue(app.staticTexts["noGPS"].firstMatch.waitForExistence(timeout: 20)); XCTAssertTrue(app.staticTexts["notReached"].firstMatch.exists)
        for name in ["summary", "spot"] { XCTAssertFalse(app.staticTexts[name].exists, "\(name) without a track") }
        app = fixture("empty")
        XCTAssertTrue(app.staticTexts["Finish an outing to see it here."].firstMatch.waitForExistence(timeout: 20))
    }

    /// The medal is struck, says what it is for, turns under a finger, and its picture leaves out both ends unless asked.
    func testMedal() {
        let app = fixture("finished"), open = app.buttons["Your medal"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 30)); sleep(1); shot("summary with its medal")
        Self.tap(open, in: app)
        let medal = app.descendants(matching: .any)["medal"].firstMatch
        XCTAssertTrue(medal.waitForExistence(timeout: 10)); XCTAssertTrue(medal.label.hasPrefix("Gold medal"), medal.label)
        // The words come when it has been struck.
        XCTAssertTrue(app.staticTexts["medalTitle"].waitForExistence(timeout: 15)); XCTAssertTrue(app.staticTexts["medalTitle"].label.hasPrefix("Your "))
        sleep(3); shot("struck"); medal.swipeLeft(); sleep(3); shot("turned")
        app.buttons["Share"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["ends"].firstMatch.waitForExistence(timeout: 10)); sleep(3); shot("share medal")
        app.buttons["Close"].firstMatch.tap(); app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["summary"].waitForExistence(timeout: 5))
    }

    /// Photos are asked for only by the person's own tap, and a refusal is taken without another word. It changes the
    /// simulator's permission, so it runs only when asked: TEST_RUNNER_PERMISSIONS=1.
    func testPhotosAskedThenRefused() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PERMISSIONS"] == "1", "set TEST_RUNNER_PERMISSIONS=1")
        XCUIApplication().resetAuthorizationStatus(for: .photos)
        let app = fixture("finished"), ask = app.buttons["Show your photos"].firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 20))
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        XCTAssertFalse(system.waitForExistence(timeout: 3), "asked before the tap")
        Self.show(ask, in: app); ask.tap()
        XCTAssertTrue(system.waitForExistence(timeout: 10)); shot("photos question")
        system.buttons.element(boundBy: system.buttons.count - 1).tap()
        XCTAssertTrue(ask.waitForNonExistence(timeout: 5), "still asking after a no")
        XCTAssertTrue(app.staticTexts["summary"].exists); shot("photos refused")
    }

    /// Refused location, then allowed in Settings: the screen says what is wrong, and Start comes back.
    /// It changes the simulator's permission, so it runs only when asked: TEST_RUNNER_PERMISSIONS=1.
    func testLocationRefusedThenAllowed() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PERMISSIONS"] == "1", "set TEST_RUNNER_PERMISSIONS=1")
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        app.launchArguments = Self.planned; app.launch()
        // Whether Home asks or Start does, the answer is no.
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        func refuse(_ wait: Double) -> Bool { guard ask.waitForExistence(timeout: wait) else { return false }; ask.buttons.element(boundBy: ask.buttons.count - 1).tap(); return true }
        let early = refuse(5)
        Self.open(app, starts: !early)
        if !early { Self.sign(app).tap(); XCTAssertTrue(refuse(10), "Start asks for nothing") }
        XCTAssertTrue(app.staticTexts["locationProblem"].firstMatch.waitForExistence(timeout: 5), "nothing says that location is off"); shot("refused")
        XCTAssertFalse(Self.sign(app).exists, "a Start that cannot start"); XCTAssertTrue(app.buttons["Open Settings"].firstMatch.isHittable)
        // By hand from the first page: in the simulator "Open Settings" does not land on Cursive's own page.
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch()
        for name in ["Privacy & Security", "Location Services", "Cursive", "While Using the App"] {
            let row = settings.staticTexts[name].firstMatch
            for _ in 0..<8 where !(row.exists && row.isHittable) { settings.swipeUp(); _ = row.waitForExistence(timeout: 1) }
            row.tap()
        }
        app.activate()
        // Pressed before the no, Start may begin by itself now; else it stands there again.
        XCTAssertTrue(app.staticTexts["locationProblem"].firstMatch.waitForNonExistence(timeout: 10), "allowed, and it still says no")
        if !Self.on(app) { XCTAssertTrue(Self.sign(app).waitForExistence(timeout: 5) || Self.on(app), "Start did not come back"); if Self.sign(app).exists { Self.start(app) } }
        shot("allowed"); Self.finish(app)
    }
}
