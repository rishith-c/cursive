import XCTest

/// A picture ends in paper with no line across the screen (Rishith: "smoothest cleanest most seamless no break"). From the
/// page's title to well past the end of its picture, in the margins, where no word stands, each row of one point is compared
/// with the next. A row's step counts by how much it exceeds the usual step of the 8 rows around it: a smooth ramp, steep or
/// gentle, steps like its neighbours; a seam jumps once. Over 1.2 of 255 in the middle of the columns is a seam: a cut
/// photo measured 2.8 (2026-12-20), today's pages 0.7 to 1.0.
@MainActor final class SeamTests: XCTestCase {
    func testDiscover() {
        let app = launch(FloatingBarTests.home), morning = app.buttons["morning"].firstMatch
        XCTAssertTrue(morning.waitForExistence(timeout: 30), "no morning")
        // Only the left margin: the row of days runs to the right edge. Its own round pictures begin at 16.
        check(app, "Home", from: morning.frame.minY, columns: [1, 5, 9])
    }
    func testPlace() { page(FloatingBarTests.peak + ["-screen", "place"], ready: "Plan it", title: "East Peak") }
    func testBuilder() { page(FloatingBarTests.peak + ["-screen", "builder"], ready: "Make plan", title: "East Peak") }
    func testTicket() { page(FloatingBarTests.set + ["-planfixture", "-tab", "Plans", "-screen", "ticket"], ready: "Directions", title: "ticketName") }

    private func launch(_ args: [String]) -> XCUIApplication { let app = XCUIApplication(); app.launchArguments = args; app.launch(); return app }
    private func page(_ args: [String], ready: String, title: String) {
        let app = launch(args), name = app.staticTexts[title].firstMatch
        XCTAssertTrue(app.buttons[ready].firstMatch.waitForExistence(timeout: 30), "never showed \(ready)")
        XCTAssertTrue(name.waitForExistence(timeout: 5), "\(ready): no title")
        let right = app.windows.firstMatch.frame.maxX
        check(app, ready, from: name.frame.minY, columns: [2, 9, 16, right - 22, right - 15, right - 8])
    }
    private func check(_ app: XCUIApplication, _ page: String, from top: CGFloat, columns: [CGFloat]) {
        // The picture has come in once two looks a second apart agree.
        let sky = CGRect(x: 80, y: 130, width: 240, height: 60)
        var d = Drawn(app, "seam \(page)", in: self), before = -1.0
        for _ in 0..<8 where abs(d.varies(sky) - before) > 0.2 { before = d.varies(sky); moment(); d = Drawn(app, "seam \(page)", in: self) }
        let rows = 220, middle = columns.count / 2
        let means = columns.map { x in (0..<rows).map { r in
            var sum = 0.0
            for i in 0..<15 { for j in 0..<3 { sum += d.light(x + CGFloat(i) / 3, top + CGFloat(r) + CGFloat(j) / 3) } }
            return sum / 45
        } }
        var worst = 0.0, at = top
        for r in 4..<(rows - 5) {
            let excess = means.map { m -> Double in
                let steps = (r - 4...r + 4).map { abs(m[$0 + 1] - m[$0]) }, around = (steps[0..<4] + steps[5...]).sorted()
                return steps[4] - (around[3] + around[4]) / 2
            }.sorted()[middle]
            if excess > worst { worst = excess; at = top + CGFloat(r) }
        }
        XCTAssertLessThanOrEqual(worst, 1.2, "\(page): a hard line across the screen at \(Int(at)) pt, \(worst)")
    }
}
