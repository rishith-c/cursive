import Vision
import XCTest

/// Audit 11: at the largest text size words broke by the letter ("To / da / y' / s"), labels were cut to "..." and
/// text sat on text. Every screen the debug launch arguments reach, at Accessibility XXXL, from the top to the end of
/// its scroll: the text read off the screen (Vision) has no word that is not a whole word of the screen's own text, no
/// line cut to an ellipsis its text does not have, no two texts or buttons overlap, and every text and icon stays
/// inside the screen and inside the card it is part of.
@MainActor final class LargestTextTests: XCTestCase {
    static let peak = FloatingBarTests.peak
    private static let home = FloatingBarTests.home, plans = FloatingBarTests.set + ["-planfixture", "-tab", "Plans"], you = ["-outing", "you", "-pro"], account = FloatingBarTests.set + ["-planfixture", "-social", "-yesface", "-tab", "You"]
    /// TEST_RUNNER_NORMAL=1 runs the same screens and checks at the normal text size (the brief 6 look at both sizes).
    static let largest = ProcessInfo.processInfo.environment["NORMAL"] == "1" ? [] : ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    override func setUp() async throws { continueAfterFailure = true }

    func test06Discover() { check("06-discover", args: Self.home, ready: "morning") }
    func test06DiscoverFriends() { check("06-discover-friends", args: Self.home + ["-social"], ready: "morning") }
    func test07Results() { check("07-results", args: Self.peak + ["-screen", "results"], ready: "resultRow") }
    func test08Place() { check("08-place", args: Self.peak + ["-screen", "place"], ready: "Plan it") }
    func test09Sky() { check("09-sky", args: Self.peak + ["-screen", "sky", "-minute", "720"], ready: "Use this time") }
    func test13Builder() { check("13-builder", args: Self.peak + ["-screen", "builder"], ready: "Make plan") }
    func test14Ticket() { check("14-ticket", args: Self.plans + ["-screen", "ticket"], ready: "ticketName") }
    func test15Invite() { check("15-invite", args: Self.plans + ["-screen", "invite"], ready: "Send") }
    /// Known by the button's words, which come with the prices: until then the page is shorter.
    func test32Pro() { check("32-pro", args: ["-doorless", "-noaccount", "-osmfixture", "-notpro", "-trybuy", "-screen", "pro"], ready: "Get Cursive for life") }
    func testPlans() { check("plans", args: Self.plans, ready: "countdown") }
    func testYou() { check("you", args: Self.you, ready: "history") }
    func testUnits() { check("units", args: Self.you + ["-screen", "units"], ready: "celsius") }
    func testSiri() { check("siri", args: Self.you + ["-screen", "siri"], ready: "siriFirst") }
    func testSettings() { check("settings", args: Self.you + ["-screen", "settings"], ready: "connectRow") }
    func testMembership() { check("membership", args: Self.you + ["-screen", "membership"], ready: "membership") }
    func testSecurity() { check("security", args: Self.account + ["-screen", "security"], ready: "Two-step sign-in") }
    func testFaceID() { check("faceid", args: Self.account + ["-asksby", "face", "-screen", "faceid"], ready: "Tap it once more to confirm") }
    func testFriends() { check("friends", args: Self.account + ["-screen", "friends"], ready: "Accept Noor Haddad") }
    /// It lies over the app, whose own pages scroll too.
    func testProtect() { check("protect", args: Self.home + ["-social", "-protect"], ready: "Protect your account") { _ in } }
    /// Both pages on which the second step is turned on.
    func testSecondStep() {
        let on: (XCUIApplication) -> Void = { app in app.switches["Two-step sign-in"].firstMatch.tap(); XCTAssertTrue(Trip.until(app.buttons["Add to Passwords"].firstMatch, "isHittable == true")) }
        check("second", args: Self.account + ["-screen", "security"], ready: "Two-step sign-in", go: on)
        check("second key", args: Self.account + ["-screen", "security"], ready: "Two-step sign-in") { app in on(app); app.buttons["Add to Passwords"].firstMatch.tap(); XCTAssertTrue(app.staticTexts["Type the code"].waitForExistence(timeout: 5)) }
    }

    /// The page from its top to its end, looked at in steps that overlap.
    private func check(_ name: String, args: [String], ready: String, go: ((XCUIApplication) -> Void)? = nil) {
        let app = XCUIApplication(); app.launchArguments = args + Self.largest; app.launch()
        guard app.descendants(matching: .any)[ready].firstMatch.waitForExistence(timeout: 30) else { return XCTFail("\(name): never showed \(ready)") }
        // What is opened from the page lies over it.
        go?(app)
        moment()   // what comes in has come to rest
        let scroll = go == nil ? app.scrollViews.firstMatch : app.scrollViews.element(boundBy: max(0, app.scrollViews.count - 1))
        var last = CGRect.null, ended = !scroll.exists, problems: [String] = []
        for step in 0..<12 {
            let shot = XCUIScreen.main.screenshot(), a = XCTAttachment(screenshot: shot)
            a.name = "\(name) largest \(step)"; a.lifetime = .keepAlways; add(a)
            problems += Self.problems(app, shot, step: step).map { "\(name) view \(step): \($0)" }
            if ended { break }
            // From the left margin, clear of whatever drags sideways, and held at the end so that it does not run on.
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.7))
            from.press(forDuration: 0.01, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -400)), withVelocity: .fast, thenHoldForDuration: 0.1)
            let now = Self.end(scroll)
            ended = now == last; last = now
        }
        XCTAssertTrue(ended, "\(name): the end of the page was not reached, so the rest of it was not looked at")
        for p in NSOrderedSet(array: problems).array as! [String] { XCTFail(p) }
    }
    /// Where the last thing on a page stands: a word, or a button whose words are read with it.
    private static func end(_ scroll: XCUIElement) -> CGRect {
        guard let snap = try? scroll.snapshot() else { return .zero }
        var last = CGRect.zero
        func walk(_ e: XCUIElementSnapshot) {
            if [.staticText, .button, .switch].contains(e.elementType), e.frame.maxY > last.maxY || last == .zero { last = e.frame }
            e.children.forEach(walk)
        }
        walk(snap); return last
    }

    /// What stays at the top while the page passes behind it, by its words and by its identifier.
    private static let signs = ["Back", "Close", "Not now", "Skip", "Map", "Saved", "Save", "Friends", "Settings", "Enter invite code"], marks = ["notNow", "search", "asked"]
    /// The bar at the foot by its words, for a page that shows it in parts.
    private static let tabs = ["Home", "Plans", "You", "Start a workout"]

    /// The screen's problems: broken or cut words read off the picture, and overlapping texts and buttons.
    /// Two bands are the floating chrome, under which the page scrolls by design: the top bar (to 8 pt below its round
    /// signs) and the bottom bar (the filled button, or Home, Plans, You and Start). Once the page has scrolled (`step` > 0), page text
    /// passing under them is not a fault; on the first view nothing may sit under the top bar.
    static func problems(_ app: XCUIApplication, _ shot: XCUIScreenshot, step: Int) -> [String] {
        guard let snap = try? app.snapshot() else { return ["no snapshot"] }
        let screen = app.windows.firstMatch.frame
        var labels: [String] = [], boxes: [(String, CGRect, Bool)] = [], bottom: CGRect?, top = CGFloat(50), above: [CGRect] = []
        var out: [String] = []
        func walk(_ e: XCUIElementSnapshot, chrome: Bool, card: CGRect? = nil, row: Bool = false, scrolls: Bool = false) {
            // The map's own labels and the system's pieces are not ours.
            if e.elementType == .map || e.elementType == .navigationBar || ["Legal", "Sheet Grabber"].contains(e.label) { return }
            var chrome = chrome
            if ["actionBar", "tabBar"].contains(e.identifier) || e.elementType == .button && e.frame.minY > screen.height / 2 && tabs.contains(String(e.label.prefix { $0 != "," })) {
                bottom = bottom?.union(e.frame) ?? e.frame; chrome = true
            }
            // A pill with a word in it is taller at the largest text than a round sign.
            if e.elementType == .button, signs.contains(e.label) && e.frame.maxY < 140 || marks.contains(e.identifier) && e.frame.maxY < 170 { top = max(top, e.frame.maxY + 8); above.append(e.frame); chrome = true }
            for s in [e.label, e.placeholderValue ?? "", (e.value as? String) ?? ""] where !s.isEmpty { labels.append(s) }
            // The heading of the prices is one drawn picture as wide as the page: its word stands in no line of type, and the
            // round cross stands in its empty corner.
            if [.staticText, .button, .textField].contains(e.elementType), !e.label.isEmpty, e.identifier != "prices", e.frame.intersects(screen), e.frame.width > 1 {
                boxes.append((e.label, e.frame, chrome))
            }
            // A row that scrolls sideways may run past the edge, but holds nothing too wide to ever show whole; nothing
            // else may, and no part of a card may hang out of it.
            let strip = scrolls && e.elementType == .scrollView && e.frame.height < screen.height / 2
            let row = row || strip || ["row", "mornings"].contains(e.identifier), scrolls = scrolls || e.elementType == .scrollView, seen = [.staticText, .button, .textField, .image, .link].contains(e.elementType) && e.frame.intersects(screen) && e.frame.width > 1
            if seen, !row {
                let name = "\(e.label.isEmpty ? "an icon" : "'\(e.label.prefix(24))'")"
                // A photo is cropped to its card, but its frame here is the uncropped one, a row's small one too: no icon is
                // over 60 points both ways.
                let photo = e.elementType == .image && (max(e.frame.width, e.frame.height) > 100 || min(e.frame.width, e.frame.height) > 60)
                if !photo, e.elementType != .image || card != nil, e.frame.minX < -1 || e.frame.maxX > screen.width + 1 { out.append("\(name) runs off the screen's edge") }
                if let card, !photo, !card.insetBy(dx: -1, dy: -1).contains(e.frame) { out.append("\(name) hangs out of its card") }
            }
            if seen, row, e.elementType != .image, e.frame.width > screen.width { out.append("'\(e.label.prefix(24))' is wider than the screen") }
            for c in e.children { walk(c, chrome: chrome, card: e.elementType == .button ? e.frame : card, row: row, scrolls: scrolls) }
        }
        walk(snap, chrome: false)
        // Once scrolled, the title pinned beside a sign, on the same middle line, is chrome too: other text there is passing
        // behind the bar's paper. The bar is as tall as that title, and its paper fades out over the 16 pt below.
        if step > 0 {
            // Of the texts on that line the bar's own is the last: it is laid over the page.
            if let i = boxes.lastIndex(where: { b in !b.2 && above.contains { abs(b.1.midY - $0.midY) < 3 } && !above.contains { b.1.intersects($0) } }) {
                boxes[i].2 = true; top = max(top, boxes[i].1.maxY + 24)
            }
        }
        // The bottom bar's band includes the 32 pt where the page fades into the paper above it.
        func underBottom(_ f: CGRect) -> Bool { bottom.map { f.maxY > $0.minY - 32 } ?? false }
        func underChrome(_ f: CGRect) -> Bool { f.minY < top || underBottom(f) }
        let live = boxes.filter { b in b.1.minY >= 44 && (b.2 || step == 0 ? !(bottom.map { b.1.intersects($0) && !b.2 } ?? false) : !underChrome(b.1)) }
        for i in live.indices { for j in live.indices where j > i {
            let a = live[i].1, b = live[j].1, x = a.intersection(b)
            if x.width > 2, x.height > 2, !a.insetBy(dx: -1, dy: -1).contains(b), !b.insetBy(dx: -1, dy: -1).contains(a), live[i].0 != live[j].0 {
                out.append("'\(live[i].0.prefix(24))' overlaps '\(live[j].0.prefix(24))'")
            }
        } }
        // Words, read off the picture: only lines that sit on the app's own text (not words in photographs).
        let strip = CharacterSet.punctuationCharacters.union(.symbols).union(CharacterSet(charactersIn: "·“”‘’'\""))
        func words(_ s: String) -> [String] { s.lowercased().replacingOccurrences(of: "...", with: " ").replacingOccurrences(of: "…", with: " ").split(whereSeparator: { $0.isWhitespace || $0 == "-" || $0 == "–" || $0 == "/" }).map { $0.trimmingCharacters(in: strip) }.filter { !$0.isEmpty } }
        // The eye reads "min" where VoiceOver says "minutes". Broken in two, that word would leave its other half too.
        let known = Set(labels.flatMap(words)).union(["min", "sec"]), text = labels.joined(separator: "\n")
        let request = VNRecognizeTextRequest(); request.recognitionLevel = .accurate; request.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: shot.image.cgImage!).perform([request])
        for o in request.results ?? [] {
            guard let c = o.topCandidates(1).first, c.confidence >= 0.5 else { continue }
            let r = o.boundingBox, f = CGRect(x: r.minX * screen.width, y: (1 - r.maxY) * screen.height, width: r.width * screen.width, height: r.height * screen.height)
            // The status bar, and lines at a screen edge: rows that scroll sideways, or a fault already counted by its frame.
            if f.minY < 44 || f.minX < 6 || f.maxX > screen.width - 6 { continue }
            // A row that scrolls sideways runs past the screen edge, or into its 32 pt fade at the edge: not cut.
            guard let own = boxes.first(where: { let x = $0.1.intersection(f); return !x.isNull && x.width * x.height >= 0.5 * f.width * f.height }),
                  own.1.minX >= -1, own.1.maxX <= screen.width + 1, !(f.maxX > screen.width - 40 && own.1.maxX > f.maxX + 4) else { continue }
            // Page text fading under the bottom bar, or (after a scroll) under the top, is read only for a cut chrome label.
            let inChrome = own.2
            let fading = (underBottom(f) || (step > 0 && underChrome(f))) && !inChrome
            let trimmed = c.string.trimmingCharacters(in: .whitespaces)
            if fading { continue }
            if trimmed.hasSuffix("...") || trimmed.hasSuffix("…") {
                let stem = String(trimmed.dropLast(trimmed.hasSuffix("…") ? 1 : 3)).trimmingCharacters(in: .whitespaces)
                let last = stem.split(separator: " ").suffix(2).joined(separator: " ")
                if !text.contains(last + "…"), !text.contains(last + "...") { out.append("cut: '\(trimmed)'") }
                continue
            }
            // A broken word is a piece of one of the screen's words ("To / da / y's", "Chang / e"); a word that is no piece
            // of any is a misreading of blurred text, not a break.
            // One or two letters, or a line of under three, is how Vision reads an icon or blurred text (the location
            // arrow as "V", binoculars as "o", "al" for "at"); a word broken by the letter still leaves a part of three
            // or more ("Saturd / ay", "Pla... "), which is counted.
            guard trimmed.filter(\.isLetter).count >= 3 else { continue }
            for w in words(trimmed) where w.count > 2 && w.contains(where: \.isLetter) && !known.contains(w) && known.contains(where: { $0.count > w.count && $0.contains(w) }) {
                out.append("broken word '\(w)' in '\(trimmed)'")
            }
        }
        return out
    }
}
