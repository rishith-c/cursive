import XCTest

/// docs/feel.md, checked on every screen the debug launch arguments reach, at the default and the largest text size:
/// the action bar's pill keeps a one-line label inside the screen; at the end of the scroll nothing sits under the bar;
/// every tap target is at least 44; every leading edge is on the 24 margin or inside it; no text runs off the screen.
@MainActor final class LayoutTests: XCTestCase {
    static let peak = ["-open", "A peak above the clouds", "-osmfixture"]
    static let largest = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    override func setUp() async throws { continueAfterFailure = true }

    func test06Discover() { check("06-discover", args: [], ready: "Today's gem", bar: false) }
    func test06DiscoverFriends() { check("06-discover-friends", args: ["-friends"], ready: "Join", bar: false) }
    func test07Results() { check("07-results", args: Self.peak + ["-screen", "results"], ready: "East Peak", bar: false) }
    func test08Place() { check("08-place", args: Self.peak + ["-screen", "place"], ready: "Plan it") }
    func test09Sky() { check("09-sky", args: Self.peak + ["-screen", "sky"], ready: "Use this time") }
    func test13Builder() { check("13-builder", args: Self.peak + ["-screen", "builder"], ready: "Make the plan") }
    func test14Ticket() { check("14-ticket", args: Self.peak + ["-screen", "ticket"], ready: "Invite friends") }
    func test15Invite() { check("15-invite", args: Self.peak + ["-screen", "invite"], ready: "Send") }
    func test32Pro() { check("32-pro", args: ["-screen", "pro"], ready: "Cursive Pro") }
    func testMapPlansYou() {
        for tab in ["Map", "Plans", "You"] { check("tab-\(tab)", args: [], ready: "Discover", bar: false, tap: tab) }
    }

    /// Launches at both text sizes and runs every rule.
    private func check(_ name: String, args: [String], ready: String, bar: Bool = true, tap: String? = nil) {
        for (size, extra) in [("default", [String]()), ("largest", Self.largest)] {
            let app = XCUIApplication()
            app.launchArguments = ["-noaccount"] + args + extra
            app.launch()
            let label = "\(name) \(size)"
            guard app.descendants(matching: .any)[ready].firstMatch.waitForExistence(timeout: 120) else {
                XCTFail("\(label): never showed \(ready)"); continue
            }
            if let tap {
                // Map is a word beside Filters once the feed is in; Plans and You are in the bar.
                let b = app.buttons[tap].firstMatch
                guard b.waitForExistence(timeout: 120) else { XCTFail("\(label): no \(tap)"); app.terminate(); continue }
                b.tap(); sleep(3)
            }
            sleep(2)
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = label; shot.lifetime = .keepAlways; add(shot)
            rules(app, label: label, bar: bar)
            app.terminate()
        }
    }

    private func rules(_ app: XCUIApplication, label: String, bar: Bool) {
        let screen = app.windows.firstMatch.frame
        var barFrame: CGRect?
        if bar {
            let b = app.otherElements["actionBar"].firstMatch
            XCTAssertTrue(b.exists, "\(label): no action bar")
            barFrame = b.frame
            let pill = app.buttons["actionMain"].firstMatch
            if pill.exists {
                let f = pill.frame
                XCTAssertEqual(f.height, 56, accuracy: 0.5, "\(label): pill is \(f.height) tall")
                XCTAssertGreaterThanOrEqual(f.width, 148, "\(label): pill narrower than 148")
                XCTAssertTrue(f.minX >= 23.5 && f.maxX <= screen.maxX - 23.5, "\(label): pill \(f) runs past the margins")
            } else { XCTFail("\(label): no main pill") }
        }
        // Scroll to the end, so the last content is checked against the bar.
        let scroll = app.scrollViews.firstMatch
        if scroll.exists {
            var last = "", still = 0
            // Swipe from the left margin of the scroll view, clear of any control that drags, until the page's last text
            // has not moved for two swipes in a row: always the very end, however long the page is at the largest text
            // (the first text, once far off the top, stopped reporting moves and ended the scroll early).
            for _ in 0..<30 {
                let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.6))
                start.press(forDuration: 0.01, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -380)))
                let now = "\(scroll.staticTexts.allElementsBoundByIndex.last?.frame ?? .zero)"
                still = now == last ? still + 1 : 0
                if still == 2 { break }
                last = now
            }
            sleep(1)
        }
        guard let snap = try? app.snapshot() else { XCTFail("\(label): no snapshot"); return }
        var problems: [String] = []
        func walk(_ e: XCUIElementSnapshot, inBar: Bool, inRow: Bool, inField: Bool = false) {
            // The system's own pieces are not ours to measure: the hidden navigation bar, the sheet grabber, the map's legal link.
            // The real iOS switch reports only its own small frame; each use sits in a row at least 44 tall (frame(minHeight: 44)).
            if e.elementType == .navigationBar || e.identifier == "BackButton" || e.label == "Sheet Grabber" || e.label == "Legal"
                || e.identifier.hasPrefix("MKAttribution") || e.elementType == .switch { return }
            let id = e.identifier
            let nowBar = inBar || id == "actionBar"
            // A text field's target is its whole capsule (KitField focuses on a tap anywhere in it).
            if id == "field", e.frame.height < 43.5 { problems.append("field '\(e.label.prefix(30))' target \(Int(e.frame.width))x\(Int(e.frame.height))") }
            let nowField = inField || id == "field"
            let nowRow = inRow || id == "row"
            let f = e.frame
            let onScreen = f.intersects(screen) && f.width > 0 && f.height > 0
            let text = e.elementType == .staticText, button = [.button, .link, .textField, .switch].contains(e.elementType)
            let name = "\(e.elementType == .staticText ? "text" : "button") '\(e.label.prefix(30))'"
            if onScreen && (text || button) {
                if let b = barFrame, !nowBar, f.intersects(b), f.height < screen.height / 2 { problems.append("\(name) under the bar \(f)") }
                // A control scrolled mostly off the screen reports only its visible sliver: measure whole ones.
                let whole = f.minY >= screen.minY - 0.5 && f.maxY <= screen.maxY + 0.5
                if button && whole && !(nowField && e.elementType == .textField) && (f.width < 43.5 || f.height < 43.5) { problems.append("\(name) target \(Int(f.width))x\(Int(f.height))") }
                if !nowRow && f.minX < 23.5 && f.minX > -1 && f.width < screen.width - 1 { problems.append("\(name) starts at \(f.minX)") }
                if text && !nowRow && f.maxX > screen.maxX - 23.5 + 0.5 { problems.append("\(name) runs to \(f.maxX)") }
            }
            for c in e.children { walk(c, inBar: nowBar, inRow: nowRow, inField: nowField) }
        }
        walk(snap, inBar: false, inRow: false)
        for p in Set(problems).sorted() { XCTFail("\(label): \(p)") }
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = label; shot.lifetime = .keepAlways; add(shot)
    }
}
