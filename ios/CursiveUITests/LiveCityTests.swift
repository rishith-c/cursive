import XCTest

/// Slice A's live proof (docs/brief-v1.md 5A): on a fresh install, the time to the first real card, the screen at 2 s and
/// 6 s, the second start, then "a peak above the clouds". Runs only when asked: TEST_RUNNER_LIVE=1 TEST_RUNNER_CITY=name,
/// with the simulator's location set to that city and the app uninstalled before.
@MainActor final class LiveCityTests: XCTestCase {
    private func shoot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }

    /// Seconds from launch until Discover shows a card under Today's gem (polled every 0.1 s, up to `limit`).
    private func firstCard(_ app: XCUIApplication, from start: Date, limit: Double, shots: [Double], tag: String) -> Double? {
        var pending = shots, found: Double?
        while Date.now.timeIntervalSince(start) < limit {
            let t = Date.now.timeIntervalSince(start)
            if let s = pending.first, t >= s { shoot("\(tag) \(Int(s)) s"); pending.removeFirst() }
            if found == nil {
                let heading = app.staticTexts["Today's gem"].firstMatch
                if heading.exists, app.buttons.allElementsBoundByIndex.contains(where: { $0.frame.minY > heading.frame.maxY && $0.frame.width > 300 }) { found = t }
            }
            if found != nil, pending.isEmpty { break }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return found
    }

    func testCity() throws {
        let env = ProcessInfo.processInfo.environment
        try XCTSkipUnless(env["LIVE"] == "1", "live run only")
        let city = env["CITY"] ?? "city"
        let app = XCUIApplication()
        var start = Date.now
        app.launchArguments += ["-noaccount"]; app.launch()
        let first = firstCard(app, from: start, limit: 20, shots: [2, 6], tag: "\(city) first")
        print("LIVE \(city) first card: \(first.map { String(format: "%.1f", $0) } ?? "none in 20 s")")
        shoot("\(city) first, settled")
        app.terminate()
        start = .now
        app.launchArguments += ["-noaccount"]; app.launch()
        let second = firstCard(app, from: start, limit: 10, shots: [], tag: "\(city) second")
        print("LIVE \(city) second start: \(second.map { String(format: "%.1f", $0) } ?? "none in 10 s")")
        shoot("\(city) second start")
        let field = app.descendants(matching: .any)["field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap(); app.typeText("a peak above the clouds\n")
        start = .now
        let row = app.buttons.matching(identifier: "resultRow").firstMatch
        let answered = row.waitForExistence(timeout: 30)
        print("LIVE \(city) ask: \(answered ? String(format: "%.1f", Date.now.timeIntervalSince(start)) : "no row in 30 s")")
        sleep(3)
        shoot("\(city) a peak above the clouds")
        print("LIVE \(city) ask text: " + app.staticTexts.allElementsBoundByIndex.prefix(14).map(\.label).joined(separator: " | "))
    }
}
