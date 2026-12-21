import XCTest

/// Audit 27: the You tab leads to your places, settings and Pro; settings has Restore and Privacy, and nothing names the
/// dial that was cut.
@MainActor final class YouTests: XCTestCase {
    func testRowsOpenTheirPages() {
        let app = XCUIApplication()
        app.launchArguments = ["-notpro"]
        app.launch()
        app.buttons["You"].firstMatch.tap()
        for (row, sign) in [("Saved", "Saved"), ("Been there", "Been there"), ("Settings", "Terrain style")] {
            let b = app.buttons[row].firstMatch
            XCTAssertTrue(b.waitForExistence(timeout: 10), "no \(row)"); XCTAssertGreaterThanOrEqual(b.frame.height, 44)
            b.tap()
            XCTAssertTrue(app.buttons["Back"].firstMatch.waitForExistence(timeout: 10), "\(row) did not open")
            XCTAssertTrue(app.staticTexts[sign].firstMatch.waitForExistence(timeout: 5), "\(row) has no \(sign)")
            if row == "Settings" {
                for label in ["Restore purchases", "Privacy"] { XCTAssertTrue(app.buttons[label].firstMatch.exists, "no \(label)") }
                XCTAssertTrue(app.switches["Pause when standing still"].firstMatch.exists)
                XCTAssertFalse(app.staticTexts.allElementsBoundByIndex.contains { $0.label.localizedCaseInsensitiveContains("dial") })
                app.buttons["Clay"].firstMatch.tap()
                XCTAssertTrue(app.staticTexts["Cursive Pro"].firstMatch.waitForExistence(timeout: 10), "a Pro style did not open the paywall")
                app.buttons["Not now"].firstMatch.tap(); sleep(1)
            }
            app.buttons["Back"].firstMatch.tap()
        }
        app.buttons["Go Pro"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Cursive Pro"].firstMatch.waitForExistence(timeout: 10), "Go Pro did not open the paywall")
    }

    /// One, two and many places: every row whole, one under the other from the heading, none under another or off screen.
    func testPlacesAsRows() {
        for n in [1, 2, 8] {
            let app = XCUIApplication()
            app.launchArguments = ["-places", "\(n)"]
            app.launch()
            app.buttons["You"].firstMatch.tap()
            for page in ["Been there", "Saved"] {
                app.buttons[page].firstMatch.tap()
                XCTAssertTrue(app.buttons["Back"].firstMatch.waitForExistence(timeout: 10)); sleep(1)
                let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "\(page) \(n)"; shot.lifetime = .keepAlways; add(shot)
                let screen = app.windows.firstMatch.frame, title = app.staticTexts["frostCaption"].firstMatch.frame
                let cells = app.buttons.allElementsBoundByIndex.filter { $0.label != "Back" && $0.frame.minY > title.maxY }.map { ($0.label, $0.frame) }.sorted { $0.1.minY < $1.1.minY }
                XCTAssertGreaterThanOrEqual(cells.count, min(n, 4), "\(page) with \(n)")
                guard let first = cells.first?.1 else { continue }
                XCTAssertLessThan(first.minY - title.maxY, 60, "\(page) with \(n): the first place is far below its heading")
                for (i, c) in cells.enumerated() {
                    XCTAssertGreaterThanOrEqual(c.1.minX, 23); XCTAssertLessThanOrEqual(c.1.maxX, screen.width - 23)
                    if page == "Been there" {
                        XCTAssertEqual(c.1.width, screen.width - 48, accuracy: 1, "\(c.0) is not a full row")
                        XCTAssertEqual(c.1.height, 66, accuracy: 1, "\(c.0) breaks its line")
                        if i > 0 { XCTAssertEqual(c.1.minY, cells[i - 1].1.maxY, accuracy: 1) }
                    }
                }
                app.buttons["Back"].firstMatch.tap(); sleep(1)
            }
        }
    }
}
