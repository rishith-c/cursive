import XCTest

/// docs/feel.md, checked on every page the switches reach, at the default and at the largest text: whatever can be tapped is at
/// least 44; every line begins on the margin of 24 or inside it and none runs off the screen; at the end of a page nothing is
/// left under its foot; and the filled button keeps its words inside the margins.
@MainActor final class LayoutTests: XCTestCase {
    static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
    /// The largest of the usual sizes: a page longer than the screen, laid out as at the default.
    static let larger = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]
    private static let home = FloatingBarTests.home, peak = FloatingBarTests.peak, plans = FloatingBarTests.set + ["-planfixture", "-tab", "Plans"]
    /// `still`: the keyboard covers the lower half, so the page is looked at as it opens.
    private enum Foot { case button, tabs, none, still }

    override func setUp() async throws { continueAfterFailure = true }

    func test06Discover() { check(Self.home, ready: "morning", .tabs) }
    func test06DiscoverLargest() { check(Self.home + Self.largest, ready: "morning", .tabs) }
    func test06Search() { check(Self.home + ["-screen", "search"], ready: "idea", .still) }
    func test06SearchLargest() { check(Self.home + ["-screen", "search"] + Self.largest, ready: "idea", .still) }
    func test06Mornings() { check(Self.home + ["-screen", "mornings"], ready: "morningFirst", .none) }
    func test06MorningsLargest() { check(Self.home + ["-screen", "mornings"] + Self.largest, ready: "morningFirst", .none) }
    func test07Results() { check(Self.peak + ["-screen", "results"], ready: "resultRow", .none) }
    func test07ResultsLargest() { check(Self.peak + ["-screen", "results"] + Self.largest, ready: "resultRow", .none) }
    func test08Place() { check(Self.peak + ["-screen", "place"], ready: "Plan it", .button) }
    func test08PlaceLargest() { check(Self.peak + ["-screen", "place"] + Self.largest, ready: "Plan it", .button) }
    func test09Sky() { check(Self.peak + ["-screen", "sky", "-minute", "720"], ready: "Use this time", .button) }
    func test09SkyLargest() { check(Self.peak + ["-screen", "sky", "-minute", "720"] + Self.largest, ready: "Use this time", .button) }
    func test13Builder() { check(Self.peak + ["-screen", "builder"], ready: "Make plan", .button) }
    func test13BuilderLargest() { check(Self.peak + ["-screen", "builder"] + Self.largest, ready: "Make plan", .button) }
    func test14Ticket() { check(Self.plans + ["-screen", "ticket"], ready: "ticketName", .button) }
    func test14TicketLargest() { check(Self.plans + ["-screen", "ticket"] + Self.largest, ready: "ticketName", .button) }
    func test15Invite() { check(Self.plans + ["-screen", "invite"], ready: "Send", .button) }
    func test15InviteLargest() { check(Self.plans + ["-screen", "invite"] + Self.largest, ready: "Send", .button) }
    /// Known by the button's words, which come with the prices: until then the page is shorter.
    func test32Prices() { check(["-osmfixture", "-notpro", "-trybuy", "-screen", "pro"], ready: "Get Cursive for life", .none) }
    func test32PricesLargest() { check(["-osmfixture", "-notpro", "-trybuy", "-screen", "pro"] + Self.largest, ready: "Get Cursive for life", .none) }
    func testMap() { check(Self.home + ["-screen", "map"], ready: "chosen", .none) }
    func testMapLargest() { check(Self.home + ["-screen", "map"] + Self.largest, ready: "chosen", .none) }
    func testPlans() { check(Self.plans, ready: "East Peak", .tabs) }
    func testPlansLargest() { check(Self.plans + Self.largest, ready: "East Peak", .tabs) }
    func testYou() { check(["-outing", "you", "-pro"], ready: "history", .tabs) }
    func testYouLargest() { check(["-outing", "you", "-pro"] + Self.largest, ready: "history", .tabs) }

    /// Every rule at the top of the page and at its end.
    private func check(_ args: [String], ready: String, _ foot: Foot) {
        let app = XCUIApplication(); app.launchArguments = args; app.launch()
        guard app.descendants(matching: .any)[ready].firstMatch.waitForExistence(timeout: 30) else { return XCTFail("never showed \(ready)") }
        let main = app.buttons["actionMain"].firstMatch, screen = app.windows.firstMatch.frame
        if foot == .button {
            guard main.waitForExistence(timeout: 10) else { return XCTFail("no filled button") }
            expectation(for: NSPredicate(format: "hittable == true"), evaluatedWith: main); waitForExpectations(timeout: 10)
            XCTAssertGreaterThanOrEqual(main.frame.height, 59.5); XCTAssertGreaterThanOrEqual(main.frame.minX, 23.5); XCTAssertLessThanOrEqual(main.frame.maxX, screen.maxX - 23.5, "the button runs past the margin")
        }
        picture("\(ready), top")
        var problems = Self.problems(app)
        // From the left margin, clear of whatever drags sideways, until the last line no longer moves.
        var last = CGRect.null
        for _ in 0..<12 where foot != .still && app.scrollViews.firstMatch.exists {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.65))
            from.press(forDuration: 0.01, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -460)), withVelocity: .fast, thenHoldForDuration: 0)
            let now = app.scrollViews.firstMatch.staticTexts.allElementsBoundByIndex.last?.frame ?? .zero
            if now == last { break }
            last = now
        }
        picture("\(ready), end")
        let under: CGFloat? = switch foot { case .button: main.frame.minY - 8; case .tabs: FloatingBarTests.frame(app).minY; case .none, .still: nil }
        problems += Self.problems(app, under: under)
        for p in Set(problems).sorted() { XCTFail("\(ready): \(p)") }
    }

    /// What breaks a rule on the screen as it is. `under`: where the foot of the page begins; nothing else may reach below it.
    static func problems(_ app: XCUIApplication, under: CGFloat? = nil) -> [String] {
        guard let snap = try? app.snapshot() else { return ["no snapshot"] }
        let screen = app.windows.firstMatch.frame
        // Under the keyboard's upper edge everything is iOS's: also its Emoji and dictation signs, which it does not count
        // among its keys.
        let keys = app.keyboards.firstMatch, typing = keys.exists ? keys.frame.minY : .infinity
        var out: [String] = []
        func walk(_ e: XCUIElementSnapshot, foot: Bool, sideways: Bool, scrolls: Bool) {
            // The system's own pieces are not ours to measure: the keyboard, the map with its pins, the bar that is hidden, a
            // sheet's grabber. A switch reports only its small self; the row it stands in is 44 high.
            if [.map, .keyboard, .navigationBar, .statusBar, .switch].contains(e.elementType) || ["Legal", "Sheet Grabber"].contains(e.label) || e.identifier == "BackButton" { return }
            let foot = foot || ["actionBar", "tabBar"].contains(e.identifier)
            // A row that runs sideways, the days laid out in a grid as wide as the page, and a pin on the map start before the
            // margin.
            let sideways = sideways || (scrolls && e.elementType == .scrollView) || ["mornings", "row", "day", "pin"].contains(e.identifier), scrolls = scrolls || e.elementType == .scrollView
            let f = e.frame, text = e.elementType == .staticText, button = [.button, .link].contains(e.elementType)
            // The words iOS suggests stand over its keyboard, in three fields that are empty at first.
            if text || button, f.minY < typing - 1, !e.label.isEmpty || typing == .infinity, f.width > 0, f.height > 0, f.intersects(screen) {
                let name = "'\(e.label.prefix(30))'"
                // A button scrolled partly off the screen reports what is left of it: only whole ones are measured.
                if button, screen.insetBy(dx: -0.5, dy: -0.5).contains(f), min(f.width, f.height) < 43.5 { out.append("\(name) is a target of \(Int(f.width)) by \(Int(f.height))") }
                if !sideways, f.width < screen.width - 1 {
                    if f.minX < 23.5 { out.append("\(name) starts at \(Int(f.minX))") }
                    if text, f.maxX > screen.maxX - 23 { out.append("\(name) runs to \(Int(f.maxX))") }
                }
                if let under, !foot, f.maxY > under + 0.5, f.height < screen.height / 2 { out.append("\(name) is left under the foot of the page") }
            }
            for c in e.children { walk(c, foot: foot, sideways: sideways, scrolls: scrolls) }
        }
        walk(snap, foot: false, sideways: false, scrolls: false)
        return out
    }
}
