import Vision
import XCTest

/// Audit 11: at the largest text size words broke by the letter ("To / da / y' / s"), labels were cut to "..." and
/// text sat on text. Every screen the debug launch arguments reach, at Accessibility XXXL, from the top to the end of
/// its scroll: the text read off the screen (Vision) has no word that is not a whole word of the screen's own text, no
/// line cut to an ellipsis its text does not have, no two texts or buttons overlap, and every text and icon stays
/// inside the screen and inside the card it is part of.
@MainActor final class LargestTextTests: XCTestCase {
    static let peak = ["-open", "A peak above the clouds", "-osmfixture"]
    /// TEST_RUNNER_NORMAL=1 runs the same screens and checks at the normal text size (the brief 6 look at both sizes).
    static let largest = ProcessInfo.processInfo.environment["NORMAL"] == "1" ? [] : ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    override func setUp() async throws { continueAfterFailure = true }

    func test06Discover() { check("06-discover", args: [], ready: "Today's gem") }
    func test06DiscoverFriends() { check("06-discover-friends", args: ["-friends"], ready: "Today's gem") }
    func test07Results() { check("07-results", args: Self.peak + ["-screen", "results"], ready: "East Peak") }
    func test08Place() { check("08-place", args: Self.peak + ["-screen", "place"], ready: "Plan it") }
    func test09Sky() { check("09-sky", args: Self.peak + ["-screen", "sky"], ready: "Use this time") }
    func test13Builder() { check("13-builder", args: Self.peak + ["-screen", "builder"], ready: "Make the plan") }
    func test14Ticket() { check("14-ticket", args: Self.peak + ["-screen", "ticket"], ready: "Invite friends") }
    func test15Invite() { check("15-invite", args: Self.peak + ["-screen", "invite"], ready: "Send") }
    func test32Pro() { check("32-pro", args: ["-screen", "pro"], ready: "Cursive Pro") }
    func testPlans() { check("plans", args: ["-planfixture"], ready: "Discover", tap: "Plans") }
    func testYou() { check("you", args: [], ready: "Discover", tap: "You") }

    private func check(_ name: String, args: [String], ready: String, tap: String? = nil) {
        let app = XCUIApplication()
        app.launchArguments = ["-noaccount"] + args + Self.largest
        app.launch()
        guard app.descendants(matching: .any)[ready].firstMatch.waitForExistence(timeout: 180) else { XCTFail("\(name): never showed \(ready)"); return }
        if let tap {
            let b = app.buttons[tap].firstMatch
            guard b.waitForExistence(timeout: 60) else { XCTFail("\(name): no \(tap)"); return }
            b.tap()
        }
        sleep(3)
        let scroll = app.scrollViews.firstMatch
        var last = "", still = 0, problems: [String] = []
        for step in 0..<12 {
            let shot = XCUIScreen.main.screenshot()
            let a = XCTAttachment(screenshot: shot); a.name = "\(name) largest \(step)"; a.lifetime = .keepAlways; add(a)
            problems += Self.problems(app, shot, step: step).map { "\(name) view \(step): \($0)" }
            guard scroll.exists else { break }
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.7))
            start.press(forDuration: 0.01, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -360)))
            sleep(1)
            let now = "\(scroll.staticTexts.allElementsBoundByIndex.last?.frame ?? .zero)"
            still = now == last ? still + 1 : 0
            if still == 1 { break }
            last = now
        }
        for p in NSOrderedSet(array: problems).array as! [String] { XCTFail(p) }
    }

    /// The screen's problems: broken or cut words read off the picture, and overlapping texts and buttons.
    /// Two bands are the floating chrome, under which the page scrolls by design: the top bar (to 8 pt below its Back or
    /// Close) and the bottom bar (the action bar or the tab bar). Once the page has scrolled (`step` > 0), page text
    /// passing under them is not a fault; on the first view nothing may sit under the top bar.
    static func problems(_ app: XCUIApplication, _ shot: XCUIScreenshot, step: Int) -> [String] {
        guard let snap = try? app.snapshot() else { return ["no snapshot"] }
        let screen = app.windows.firstMatch.frame
        var labels: [String] = [], boxes: [(String, CGRect, Bool)] = [], bottom: CGRect?, top = CGFloat(50), backEdge = CGFloat(0), backMiddle = CGFloat(0)
        var out: [String] = []
        func walk(_ e: XCUIElementSnapshot, chrome: Bool, card: CGRect? = nil, row: Bool = false) {
            // The map's own labels and the system's pieces are not ours.
            if e.elementType == .map || e.elementType == .navigationBar || ["Legal", "Sheet Grabber"].contains(e.label) { return }
            var chrome = chrome
            if e.identifier == "actionBar" { bottom = e.frame; chrome = true }
            if e.elementType == .button, ["Discover", "Plans", "You"].contains(e.label), e.frame.minY > screen.height / 2 {
                bottom = (bottom ?? e.frame).union(e.frame); chrome = true
            }
            if e.elementType == .button, ["Back", "Close"].contains(e.label), e.frame.maxY < 140 { top = max(top, e.frame.maxY + 8); backEdge = e.frame.maxX; backMiddle = e.frame.midY; chrome = true }
            for s in [e.label, e.placeholderValue ?? "", (e.value as? String) ?? ""] where !s.isEmpty { labels.append(s) }
            if [.staticText, .button, .textField].contains(e.elementType), !e.label.isEmpty, e.frame.intersects(screen), e.frame.width > 1 {
                boxes.append((e.label, e.frame, chrome))
            }
            // A row that scrolls sideways may run past the edge, but holds nothing too wide to ever show whole; nothing
            // else may, and no part of a card may hang out of it.
            let row = row || e.identifier == "row", seen = [.staticText, .button, .textField, .image, .link].contains(e.elementType) && e.frame.intersects(screen) && e.frame.width > 1
            if seen, !row {
                let name = "\(e.label.isEmpty ? "an icon" : "'\(e.label.prefix(24))'")"
                // A photo is cropped to its card, but its frame here is the uncropped one.
                let photo = e.elementType == .image && max(e.frame.width, e.frame.height) > 100
                if !photo, e.elementType != .image || card != nil, e.frame.minX < -1 || e.frame.maxX > screen.width + 1 { out.append("\(name) runs off the screen's edge") }
                if let card, !photo, !card.insetBy(dx: -1, dy: -1).contains(e.frame) { out.append("\(name) hangs out of its card") }
            }
            if seen, row, e.elementType != .image, e.frame.width > screen.width { out.append("'\(e.label.prefix(24))' is wider than the screen") }
            for c in e.children { walk(c, chrome: chrome, card: e.elementType == .button ? e.frame : card, row: row) }
        }
        walk(snap, chrome: false)
        // Once scrolled, the title pinned beside Back, on the same middle line, is chrome too: other text there is passing
        // behind the bar's paper. The bar is as tall as that title, and its paper fades out over the 16 pt below.
        if step > 0 {
            // Of the texts on that line the bar's own is the last: it is laid over the page.
            if let i = boxes.lastIndex(where: { backEdge > 0 && $0.1.minX > backEdge && abs($0.1.midY - backMiddle) < 3 }) {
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
        let known = Set(labels.flatMap(words)), text = labels.joined(separator: "\n")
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
