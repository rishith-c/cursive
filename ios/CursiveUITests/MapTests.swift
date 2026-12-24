import XCTest

/// Audit finding 28: at the opening zoom no two pins touch, and a pin of several places parts when tapped.
@MainActor final class MapTests: XCTestCase {
    func testPinsApart() {
        let app = XCUIApplication()
        app.launchArguments += ["-noaccount"]; app.launch()
        let map = app.buttons["Map"].firstMatch
        XCTAssertTrue(map.waitForExistence(timeout: 120), "no Map")
        map.tap()
        let pins = app.descendants(matching: .any).matching(identifier: "pin")
        XCTAssertTrue(pins.firstMatch.waitForExistence(timeout: 20), "no pins")
        sleep(5)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "Map"; shot.lifetime = .keepAlways; add(shot)
        let frames = pins.allElementsBoundByIndex.map(\.frame)
        print("pins: \(frames)")
        for (i, a) in frames.enumerated() {
            XCTAssertGreaterThanOrEqual(min(a.width, a.height), 43.9)
            for b in frames[(i + 1)...] { XCTAssertFalse(a.intersects(b), "\(a) touches \(b)") }
        }
        // A pin of several places is labelled with its count.
        guard let many = pins.allElementsBoundByIndex.first(where: { $0.label.hasSuffix("places") }) else { return print("no shared pin today") }
        let was = many.label
        many.tap(); sleep(4)
        let after = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); after.name = "Map parted"; after.lifetime = .keepAlways; add(after)
        print("shared pin \(was), after the tap: \(pins.allElementsBoundByIndex.map(\.label))")
        XCTAssertFalse(pins.allElementsBoundByIndex.contains { $0.label == was }, "the pin did not part")
    }
}
