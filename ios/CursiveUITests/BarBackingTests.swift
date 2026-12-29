import XCTest

/// Audit finding 9: the buttons at the foot stood on top of the page's text. On the place, the plan and the ticket, at rest and
/// part-way through a scroll, the band around them is paper from edge to edge: the page's words are gone before they reach it.
@MainActor final class BarBackingTests: XCTestCase {
    func testPlace() { check(FloatingBarTests.peak + ["-screen", "place"], main: "Plan it") }
    func testBuilder() { check(FloatingBarTests.peak + ["-screen", "builder"], main: "Make plan") }
    func testTicket() { check(FloatingBarTests.set + ["-planfixture", "-tab", "Plans", "-screen", "ticket"], main: "Directions", beside: ["Go"]) }

    private func check(_ args: [String], main: String, beside: [String] = []) {
        let app = XCUIApplication(); app.launchArguments = args + LayoutTests.larger; app.launch()
        let button = app.buttons.matching(identifier: "actionMain").matching(NSPredicate(format: "label == %@", main)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 30), "never showed \(main)")
        expectation(for: NSPredicate(format: "hittable == true"), evaluatedWith: button); waitForExpectations(timeout: 10)
        measure(app, "\(main) at rest", button, beside)
        for i in 1...2 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.6))
            from.press(forDuration: 0.01, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -110)), withVelocity: .slow, thenHoldForDuration: 0.3)
            measure(app, "\(main) scrolled \(i)", button, beside)
        }
    }
    private func measure(_ app: XCUIApplication, _ name: String, _ button: XCUIElement, _ beside: [String]) {
        let f = button.frame, things = [f] + beside.map { app.buttons[$0].firstMatch.frame }
        let band = CGRect(x: 0, y: f.minY - 10, width: app.windows.firstMatch.frame.width, height: f.height + 14)
        let share = Drawn(app, name, in: self).paper(band, but: things.map { $0.insetBy(dx: -2, dy: -2) })
        XCTAssertGreaterThanOrEqual(share, 0.99, "\(name): only \(share) of the band around the buttons is paper")
    }
}
