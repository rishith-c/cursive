import XCTest

/// Somebody who presses everything: goes through the app by chance for as many seconds as TEST_RUNNER_MONKEY says, and writes
/// down every step. It finds what no planned way does: a crash, a page that never answers again, a page with no way out.
/// TEST_RUNNER_SEED repeats a way. TEST_RUNNER_ARGS adds launch switches, with spaces between: a language, the largest text.
/// The account and the friends are samples that answer on the phone (`-social`), so nothing reaches the server.
@MainActor final class MonkeyTests: XCTestCase {
    /// The same numbers for the same seed.
    private struct Dice: RandomNumberGenerator {
        var s: UInt64
        mutating func next() -> UInt64 {
            s &+= 0x9E37_79B9_7F4A_7C15
            var z = s; z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }
    private struct Thing { var name: String, box: CGRect, field: Bool }

    /// What leads out of the app, or hands something to another one.
    private static let out = ["Apple Maps", "Google Maps", "Share", "Terms", "Turn on location", "Open Settings", "Manage", "Restore", "Google", "Apple", "Legal", "Export", "Save video", "support"]

    func testAnyWay() throws {
        let env = ProcessInfo.processInfo.environment
        guard let seconds = env["MONKEY"].flatMap(Double.init) else { throw XCTSkip("set TEST_RUNNER_MONKEY to a number of seconds") }
        continueAfterFailure = false
        var dice = Dice(s: env["SEED"].flatMap(UInt64.init) ?? 1)
        let app = XCUIApplication()
        app.launchArguments = ["-doorless", "-social", "-osmfixture", "-peaks", "-skyfixture", "good", "-pro", "-health", "notasked"] + (env["ARGS"] ?? "").split(separator: " ").map(String.init)
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        let began = Date.now
        var steps = 0, starts = 1, slowest = (0.0, ""), last = "start", seen: Set<String> = [], stuck = 0, before = ""
        while Date.now.timeIntervalSince(began) < seconds {
            steps += 1
            if app.state != .runningForeground {
                // Gone to another app, or gone for good.
                if app.state == .notRunning { print("MONKEY CRASH after: \(last)"); XCTFail("the app is gone after: \(last)"); return }
                app.activate(); _ = app.wait(for: .runningForeground, timeout: 10); last = "back into the app"; continue
            }
            let asked = Date.now
            guard let page = try? app.snapshot() else { print("MONKEY NO ANSWER \(Int(Date.now.timeIntervalSince(asked))) s after: \(last)"); XCTFail("no answer after: \(last)"); return }
            let took = Date.now.timeIntervalSince(asked)
            if took > slowest.0 { slowest = (took, last) }
            if took > 6 { print("MONKEY SLOW \(String(format: "%.1f", took)) s after: \(last)") }

            let screen = page.frame, keys = Self.keyboard(page), foot = keys?.minY ?? screen.maxY - 8
            var things: [Thing] = [], words: [String] = []
            Self.collect(page, screen.insetBy(dx: 4, dy: 50), foot, &things, &words)
            let sign = words.prefix(6).joined(separator: "|"); seen.insert(sign)
            stuck = sign == before ? stuck + 1 : 0; before = sign
            let live = things.filter { t in !Self.out.contains { t.name.localizedCaseInsensitiveContains($0) } }

            let x = Double.random(in: 0..<1, using: &dice)
            if stuck > 25 {
                // Twenty-five steps and nothing changed: is there really no way out?
                let names = things.map(\.name).joined(separator: ", ")
                print("MONKEY STUCK on [\(sign)] with [\(names)]"); let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = "stuck \(steps)"; a.lifetime = .keepAlways; add(a)
                app.launch(); starts += 1; stuck = 0; last = "started again"; continue
            }
            if live.isEmpty || x < 0.12 {
                // A sheet has a grabber and no button to close it: a tap beside it does.
                let sheet = things.contains { $0.name == "Sheet Grabber" }
                last = sheet && Bool.random(using: &dice) ? "taps beside the sheet" : ["swipe up", "swipe down", "swipe left", "swipe back"].randomElement(using: &dice)!
                let c = { (dx: Double, dy: Double) in app.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: dy)) }
                switch last {
                case "taps beside the sheet": c(0.5, 0.07).tap()
                case "swipe up": c(0.5, 0.6).press(forDuration: 0.02, thenDragTo: c(0.5, 0.25))
                case "swipe down": c(0.5, 0.35).press(forDuration: 0.02, thenDragTo: c(0.5, 0.7))
                case "swipe left": c(0.8, 0.5).press(forDuration: 0.02, thenDragTo: c(0.2, 0.5))
                default: c(0.002, 0.5).press(forDuration: 0.02, thenDragTo: c(0.8, 0.5))
                }
            } else {
                let t = live.randomElement(using: &dice)!
                last = "\(t.field ? "types into" : "presses") '\(t.name.prefix(48))'"
                app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: t.box.midX, dy: t.box.midY)).tap()
                if t.field, app.keyboards.firstMatch.waitForExistence(timeout: 1) { app.typeText(["peak", "3 mile run", "san j", "lake\n", "hike with a view\n"].randomElement(using: &dice)!) }
                // Sometimes the next press comes before the page has moved.
                if x > 0.8 { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: t.box.midX, dy: t.box.midY)).tap(); last += " twice" }
            }
            print("MONKEY \(steps) \(last)")
        }
        XCTAssertNotEqual(app.state, .notRunning, "the app is gone after: \(last)")
        print("MONKEY DONE \(steps) steps, \(seen.count) pages, \(starts) starts, slowest answer \(String(format: "%.1f", slowest.0)) s after: \(slowest.1)")
    }

    private static func inside(_ e: any XCUIElementSnapshot) -> String { e.children.map { "\($0.elementType.rawValue) \($0.label) [\(inside($0))]" }.joined(separator: ", ") }

    private static func keyboard(_ e: any XCUIElementSnapshot) -> CGRect? {
        if e.elementType == .keyboard { return e.frame }
        for c in e.children { if let k = keyboard(c) { return k } }
        return nil
    }
    private static func collect(_ e: any XCUIElementSnapshot, _ screen: CGRect, _ foot: CGFloat, _ things: inout [Thing], _ words: inout [String]) {
        if [.keyboard, .map, .statusBar].contains(e.elementType) { return }
        let field = [.textField, .searchField, .textView, .secureTextField].contains(e.elementType)
        let middle = CGPoint(x: e.frame.midX, y: e.frame.midY)
        if field || [.button, .switch, .link, .slider].contains(e.elementType), e.isEnabled, e.frame.width > 4, e.frame.height > 4, screen.contains(middle), middle.y < foot {
            things.append(Thing(name: e.label.isEmpty ? e.identifier : e.label, box: e.frame, field: field))
            // VoiceOver says only "Button" there. Not iOS's own empty suggestions, right above its keyboard.
            if e.label.isEmpty, !field, e.frame.maxY < foot - 2 { print("MONKEY NAMELESS \(e.elementType.rawValue) '\(e.identifier)' at \(e.frame.integral), in it: \(Self.inside(e))") }
        }
        if e.elementType == .staticText, screen.contains(middle), !e.label.isEmpty { words.append(String(e.label.prefix(30))) }
        for c in e.children { collect(c, screen, foot, &things, &words) }
    }
}
