import XCTest

/// The live proof for a city (docs/brief-v1.md 5A): on a fresh install, the time to the first morning and to the first place
/// nearby, the screen at 2 s and 6 s, the second start, then "a peak above the clouds". Runs only when asked: TEST_RUNNER_LIVE=1
/// TEST_RUNNER_CITY=name, with the simulator's location set to that city and allowed, and the app uninstalled before. It needs
/// the network: it is the network it measures.
@MainActor final class LiveCityTests: XCTestCase {
    /// Seconds from launch until `there` (looked at every 0.1 s, up to `limit`), with a picture at each of `shots`.
    private func time(_ there: XCUIElement, from start: Date, limit: Double, shots: [Double] = [], tag: String) -> Double? {
        var pending = shots, found: Double?
        while Date.now.timeIntervalSince(start) < limit, found == nil || !pending.isEmpty {
            let t = Date.now.timeIntervalSince(start)
            if let s = pending.first, t >= s { picture("\(tag) \(Int(s)) s"); pending.removeFirst() }
            if found == nil, there.waitForExistence(timeout: 0.1) { found = Date.now.timeIntervalSince(start) }
        }
        return found
    }
    private func said(_ t: Double?) -> String { t.map { String(format: "%.1f s", $0) } ?? "not in time" }

    func testCity() throws {
        let env = ProcessInfo.processInfo.environment
        try XCTSkipUnless(env["LIVE"] == "1", "live run only")
        let city = env["CITY"] ?? "city", app = XCUIApplication(), morning = app.buttons["morning"].firstMatch
        app.launchArguments = ["-doorless", "-noaccount", "-pro"]
        for (tag, limit, shots) in [("first", 20.0, [2.0, 6]), ("second", 10, [])] {
            let start = Date.now; app.launch()
            let t = time(morning, from: start, limit: limit, shots: shots, tag: "\(city) \(tag)")
            print("LIVE \(city) \(tag) start, first morning: \(said(t))"); picture("\(city) \(tag), settled")
            XCTAssertNotNil(t, "\(tag) start: no morning within \(limit) s")
            if tag == "first" { app.terminate() }
        }
        for _ in 0..<6 where !app.buttons["nearby"].firstMatch.exists { app.swipeUp() }
        XCTAssertTrue(app.buttons["nearby"].firstMatch.waitForExistence(timeout: 10), "no places nearby"); picture("\(city) nearby")
        app.buttons["search"].firstMatch.tap()
        let field = app.textFields["searchField"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5)); field.typeText("a peak above the clouds\n")
        let start = Date.now, t = time(app.buttons["resultRow"].firstMatch, from: start, limit: 30, tag: "\(city) ask")
        print("LIVE \(city) ask: \(said(t)), \(app.buttons.matching(identifier: "resultRow").count) places"); picture("\(city) a peak above the clouds")
        XCTAssertNotNil(t, "no place for the ask within 30 s")
    }
}
