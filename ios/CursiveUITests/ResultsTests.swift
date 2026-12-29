import XCTest

/// Audit finding 19: the places for an ask. The best one is the page, the others are rows under it from one left edge; four
/// places are in the first view; no filled button repeats a row's tap; what was asked and Filters stand at the top.
@MainActor final class ResultsTests: XCTestCase {
    func testCompactListOneFilledActionOneEdge() {
        let app = XCUIApplication(); app.launchArguments = FloatingBarTests.peak + ["-screen", "results"]; app.launch()
        let rows = app.buttons.matching(identifier: "resultRow"), first = rows.firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 30), "no places")
        // The sky of the best one is said in its place once it is known.
        expectation(for: NSPredicate(format: "label CONTAINS 'Fog likely below'"), evaluatedWith: first); waitForExpectations(timeout: 10)
        picture("results")
        XCTAssertTrue(first.label.hasPrefix("East Peak"), "the highest does not lead: \(first.label)")
        let foot = app.windows.firstMatch.frame.maxY - 34, frames = rows.allElementsBoundByIndex.map(\.frame)
        XCTAssertGreaterThanOrEqual(frames.filter { $0.maxY <= foot }.count, 4, "places in the first view: \(frames)")
        for f in frames { XCTAssertGreaterThanOrEqual(f.height, 44); XCTAssertEqual(f.minX, frames[0].minX, accuracy: 1, "a row starts elsewhere") }
        for (a, b) in zip(frames, frames.dropFirst()) { XCTAssertLessThanOrEqual(a.maxY, b.minY + 0.5, "two rows overlap") }
        let filled = app.buttons.matching(identifier: "actionMain").allElementsBoundByIndex.filter(\.isHittable)
        XCTAssertEqual(filled.count, 0, "filled actions: \(filled.map(\.label))")
        XCTAssertEqual(app.buttons["asked"].firstMatch.label, "A peak above the clouds")
        for top in ["Filters", "asked"] {
            let b = app.buttons[top].firstMatch
            XCTAssertTrue(b.exists, "no \(top)"); XCTAssertLessThan(b.frame.maxY, frames[0].minY, "\(top) is not above the places"); XCTAssertGreaterThanOrEqual(b.frame.height, 43.9)
        }
        first.tap()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 10), "the first row opened nothing")
        XCTAssertTrue(app.staticTexts["East Peak"].firstMatch.exists, "it opened another place")
    }
}
