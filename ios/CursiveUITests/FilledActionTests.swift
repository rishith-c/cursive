import XCTest

/// The one filled button of every page that has one (`PillLook` in Look/Kit.swift): glass in our blue #0063D9, from margin to
/// margin, 60 high, with round ends. Its fill is read off the screen: blue just inside the left and the top edge and at
/// (11, 11) from the corner, clear at (6, 6), where a corner of 20 or less would be blue.
@MainActor final class FilledActionTests: XCTestCase {
    private static let plans = FloatingBarTests.set + ["-planfixture", "-tab", "Plans"]
    private static let blue = SIMD3(0x00, 0x63, 0xD9)

    func testPlace() { check(FloatingBarTests.peak + ["-screen", "place"], says: "Plan it") }
    func testSky() { check(FloatingBarTests.peak + ["-screen", "sky", "-minute", "720"], says: "Use this time") }
    func testBuilder() { check(FloatingBarTests.peak + ["-screen", "builder"], says: "Make plan") }
    /// Beside the round button that begins the outing: 64 and the 12 between them less.
    func testTicket() { check(Self.plans + ["-screen", "ticket"], says: "Directions", beside: "Go") }
    func testInvite() { check(Self.plans + ["-screen", "invite"], says: "Send") }
    /// Its words follow the plan chosen, so it is known by its place in the page.
    func testPrices() { check(["-doorless", "-noaccount", "-osmfixture", "-notpro", "-trybuy", "-screen", "pro"], says: nil) }
    func testPlansEmpty() { check(FloatingBarTests.set + ["-noplans", "-tab", "Plans"], says: "Find a place") }

    private func check(_ args: [String], says: String?, beside: String? = nil) {
        let app = XCUIApplication(); app.launchArguments = args; app.launch()
        let page = says ?? "prices", screen = app.windows.firstMatch.frame, all = app.buttons.matching(identifier: "actionMain")
        let main = (says.map { all.matching(NSPredicate(format: "label == %@", $0)) } ?? all).firstMatch
        XCTAssertTrue(main.waitForExistence(timeout: 30), "\(page): no filled button")
        // Pushed or raised, the page has come to rest.
        expectation(for: NSPredicate(format: "hittable == true"), evaluatedWith: main); waitForExpectations(timeout: 10)
        var f = main.frame
        for _ in 0..<5 { moment(0.5); if main.frame == f { break }; f = main.frame }
        let d = Drawn(app, page, in: self)
        // Glass is a little lighter along its edge, and lets a little of the page through.
        func blue(_ dx: CGFloat, _ dy: CGFloat) -> Bool { Drawn.near(d.colour(f.minX + dx, f.minY + dy), Self.blue, 24) }
        XCTAssertEqual(f.minX, 24, accuracy: 1, "\(page): not on the margin")
        XCTAssertEqual(f.width, screen.width - 48 - (beside == nil ? 0 : 76), accuracy: 1, "\(page): not the full width")
        XCTAssertEqual(f.height, 60, accuracy: 1, "\(page): not 60 high")
        XCTAssertTrue(blue(2, f.height / 2), "\(page): not blue inside the left edge")
        XCTAssertTrue(blue(f.width / 2, 2), "\(page): not blue inside the top edge")
        XCTAssertTrue(blue(11, 11), "\(page): its ends are thinner than round"); XCTAssertFalse(blue(6, 6), "\(page): its ends are not round")
        if let beside {
            let b = app.buttons[beside].firstMatch
            XCTAssertTrue(b.exists, "\(page): no \(beside)"); XCTAssertGreaterThanOrEqual(min(b.frame.width, b.frame.height), 60); XCTAssertEqual(b.frame.maxX, screen.width - 24, accuracy: 1)
        }
    }
}
