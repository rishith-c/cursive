import XCTest

/// Audit finding 19: the results as drawn in docs/white-base-approved.jpg. At the default size every place row is
/// above the action bar, three of them as on the approved screen, the
/// page has one filled action, and every row's sentence starts at the same left edge.
@MainActor final class ResultsTests: XCTestCase {
    func testCompactListOneFilledActionOneEdge() {
        let app = XCUIApplication()
        app.launchArguments = ["-open", "A peak above the clouds", "-osmfixture", "-peaks", "-screen", "results"]
        app.launch()
        let rows = app.buttons.matching(identifier: "resultRow")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 180), "no result rows")
        sleep(2)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "results"; shot.lifetime = .keepAlways; add(shot)
        let bar = app.otherElements["actionBar"].firstMatch.frame
        let frames = rows.allElementsBoundByIndex.map(\.frame)
        XCTAssertEqual(frames.count, 3, "the approved screen shows three places")
        for (i, f) in frames.enumerated() {
            XCTAssertLessThanOrEqual(f.maxY, bar.minY, "row \(i + 1) ends at \(f.maxY), under the bar at \(bar.minY)")
        }
        let filled = app.buttons.matching(identifier: "actionMain").allElementsBoundByIndex.filter { $0.isHittable }
        XCTAssertEqual(filled.count, 1, "filled actions: \(filled.map(\.label))")
        XCTAssertEqual(filled.first?.label, "Open top pick")
        XCTAssertTrue(app.buttons["Filters"].firstMatch.exists, "no Filters")
        let edges = app.staticTexts.matching(identifier: "resultLine").allElementsBoundByIndex.map(\.frame.minX)
        XCTAssertEqual(edges.count, frames.count)
        XCTAssertLessThanOrEqual((edges.max() ?? 0) - (edges.min() ?? 0), 1, "sentences start at \(edges)")
        // Open top pick opens the first row's place.
        let first = rows.firstMatch.label
        app.buttons["Open top pick"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 10), "Open top pick did not open \(first)")
    }
}
