import XCTest

/// Audit finding 28: on the map as it opens no two pins touch, a pin of several places parts when tapped, and the place at the
/// foot opens.
@MainActor final class MapTests: XCTestCase {
    private func map() -> (app: XCUIApplication, pins: XCUIElementQuery) {
        let app = XCUIApplication()
        // With three more places in and around the city, so that some stand close together.
        app.launchArguments = FloatingBarTests.home + ["-more", "-screen", "map"]; app.launch()
        let pins = app.descendants(matching: .any).matching(identifier: "pin")
        XCTAssertTrue(app.buttons["chosen"].firstMatch.waitForExistence(timeout: 30), "no place at the foot of the map")
        XCTAssertTrue(pins.firstMatch.waitForExistence(timeout: 10), "no pins")
        return (app, pins)
    }

    func testPinsApart() {
        let (_, pins) = map()
        // The camera has come to rest once two looks agree.
        var frames: [CGRect] = [], before = [CGRect.zero]
        for _ in 0..<10 where frames != before { before = frames; moment(); frames = pins.allElementsBoundByIndex.map(\.frame) }
        XCTAssertGreaterThan(frames.count, 1, "nothing to compare")
        picture("the map")
        for (i, a) in frames.enumerated() {
            XCTAssertGreaterThanOrEqual(min(a.width, a.height), 43.9)
            // A pin is drawn as a circle of 56 when chosen and of 40 when not, so 48 between their middles is touching.
            for b in frames[(i + 1)...] { XCTAssertGreaterThan(hypot(a.midX - b.midX, a.midY - b.midY), 49, "\(a) touches \(b)") }
        }
    }

    func testAPinOfSeveralParts() {
        let (_, pins) = map()
        // Twin Peaks, Mount Davidson and Mount Sutro are within two miles of each other: one pin, with their count.
        let several = pins.matching(NSPredicate(format: "label ENDSWITH 'places'"))
        XCTAssertTrue(several.firstMatch.waitForExistence(timeout: 10), "no pin of several places")
        let many = several.firstMatch, was = many.label
        many.tap()
        let gone = pins.matching(NSPredicate(format: "label == %@", was)).firstMatch.waitForNonExistence(timeout: 8)
        picture("parted")
        XCTAssertTrue(gone, "the pin did not part")
        XCTAssertTrue(pins.firstMatch.exists, "the places are gone")
    }

    func testThePlaceAtTheFootOpens() {
        let (app, pins) = map()
        let one = pins.matching(NSPredicate(format: "NOT label ENDSWITH 'places'")).allElementsBoundByIndex.first { !$0.isSelected && $0.isHittable }
        guard let one else { return XCTFail("no pin of one place to choose") }
        let name = one.label, chosen = app.buttons["chosen"].firstMatch
        one.tap()
        expectation(for: NSPredicate(format: "label BEGINSWITH %@", name), evaluatedWith: chosen); waitForExpectations(timeout: 5)
        XCTAssertGreaterThanOrEqual(chosen.frame.height, 44); XCTAssertTrue(app.buttons["mapDirections"].firstMatch.exists)
        chosen.tap()
        XCTAssertTrue(app.buttons["Plan it"].firstMatch.waitForExistence(timeout: 10), "the place did not open")
        XCTAssertTrue(app.staticTexts[name].firstMatch.exists, "another place opened")
    }
}
