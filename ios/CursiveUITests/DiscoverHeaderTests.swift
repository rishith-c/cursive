import XCTest

/// Audit finding 4: before its picture was in, the top of the first page was a dark band under dark words, 1.15:1. With a photo
/// and without one, "Search places" and what stands on the picture read at 4.5:1 or more; so do the ideas of the search page,
/// which lies over the same picture.
@MainActor final class DiscoverHeaderTests: XCTestCase {
    /// No forecast, so no morning and no photo: the page's own sky.
    func testHeaderReadsWithoutAPhoto() { check("nosky", words: "morningsStopped") }
    /// The warm clouds of a sunrise.
    func testHeaderReadsOnItsPhoto() { check("near", words: "morning") }

    private func check(_ mornings: String, words: String) {
        let app = XCUIApplication(); app.launchArguments = FloatingBarTests.set + ["-mornings", mornings]; app.launch()
        let line = app.descendants(matching: .any)[words].firstMatch, search = app.buttons["search"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 30), "no words on the picture")
        XCTAssertFalse(app.buttons["idea"].exists, "ideas before anyone asked")
        let home = Drawn(app, "Home, \(mornings)", in: self)
        for (name, e) in [("Search places", search), ("the words", line)] {
            let ratio = home.reads(e.frame)
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(name) on Home reads at \(ratio):1")
        }
        search.tap()
        let idea = app.buttons["idea"].firstMatch
        XCTAssertTrue(idea.waitForExistence(timeout: 5), "no idea on the empty search page")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "the field is not ready")
        let ratio = Drawn(app, "search, \(mornings)", in: self).reads(idea.frame)
        XCTAssertGreaterThanOrEqual(ratio, 4.5, "the first idea reads at \(ratio):1")
    }
}
