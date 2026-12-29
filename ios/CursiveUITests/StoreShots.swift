import CoreLocation
import XCTest

/// The raw App Store pictures, seven pages of the app as it is now, with live places, photos and forecasts around San
/// Francisco: TEST_RUNNER_STORE=<folder> on an iPhone 17 Pro Max with `simctl status_bar … --time 9:41`. Each file has the
/// name of its page; scripts/store-shots.py frames them. The friends of a plan and the outings are samples, since a simulator has
/// none of its own: their names and numbers are invented, the land under them is real.
@MainActor final class StoreShots: XCTestCase {
    private var folder = ""
    override func setUpWithError() throws {
        folder = ProcessInfo.processInfo.environment["STORE"] ?? ""
        try XCTSkipIf(folder.isEmpty, "set TEST_RUNNER_STORE")
        continueAfterFailure = false
        // TEST_RUNNER_AT="36.27,-121.81": around another town.
        let at = (ProcessInfo.processInfo.environment["AT"] ?? "").split(separator: ",").compactMap { Double($0) }
        XCUIDevice.shared.location = XCUILocation(location: at.count == 2 ? CLLocation(latitude: at[0], longitude: at[1]) : CLLocation(latitude: 37.7749, longitude: -122.4194))
    }
    private func start(_ args: [String]) -> XCUIApplication {
        let app = Trip.open(["-doorless", "-noaccount", "-pro", "-noplans", "-nowatched"] + args); OutingTests.allowLocation(2); return app
    }
    private func keep(_ name: String) throws { try XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)/\(name).png")) }
    /// Waits for what the page is about, then for its photos and its land, which nothing on the screen announces.
    private func ready(_ e: XCUIElement, _ what: String, land seconds: Double) { XCTAssertTrue(e.waitForExistence(timeout: 60), "no \(what)"); moment(seconds) }
    private func any(_ id: String, _ app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    func testHome() throws { let app = start([]); ready(app.buttons["morning"].firstMatch, "morning on Home", land: 6); try keep("home") }
    /// The first morning of Home, opened.
    func testPlace() throws {
        let app = start([]), morning = app.buttons["morning"].firstMatch
        ready(morning, "morning on Home", land: 1); morning.tap()
        ready(app.buttons["Plan it"].firstMatch, "place", land: 10); try keep("place")
    }
    /// The way up on its land in 3D, over the whole screen. TEST_RUNNER_ASK picks another place.
    func testMap() throws {
        let app = start(["-open", ProcessInfo.processInfo.environment["ASK"] ?? "A peak for sunset", "-screen", "walk"])
        ready(any("walkLine", app), "way to walk", land: 1); app.buttons["wholeMap"].firstMatch.tap()
        ready(app.buttons["Close"].firstMatch, "map over the whole screen", land: 12); try keep("map")
    }
    func testLive() throws { let app = Trip.open(["-pro", "-outing", "live", "-clock", "16:20"]); ready(any("reading", app), "live page", land: 14); try keep("live") }
    func testSearch() throws {
        let app = start(["-screen", "search", "-type", "half dome"]); ready(app.buttons["hit"].firstMatch, "place found", land: 5)
        // The keyboard of a new simulator explains itself first.
        let tip = app.buttons["Continue"].firstMatch
        if tip.exists { tip.tap(); moment(2) }
        try keep("search")
    }
    /// A plan and who is coming, with a made-up good sky: the friends and the plan are made up too.
    func testFriends() throws {
        let app = start(["-social", "-tab", "Plans", "-skyfixture", "good"]), plan = Trip.line(app, "East Peak")
        ready(plan, "plan", land: 1); plan.tap(); ready(app.staticTexts["ticketName"].firstMatch, "plan with friends", land: 5); try keep("friends")
    }
    func testBadges() throws { let app = Trip.open(["-pro", "-outing", "you", "-screen", "badges"]); ready(app.staticTexts["Badges"].firstMatch, "badges", land: 4); try keep("badges") }
}
