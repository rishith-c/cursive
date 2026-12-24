import XCTest
@testable import Cursive

/// docs/feel.md: every gap is 0, 4, 8, 12, 16, 24, 32, 48 or 64. Reads the screens' source and fails on any other number
/// in a padding or a stack spacing, and on padding written as arithmetic.
final class SpacingLintTests: XCTestCase {
    func testEveryGapIsOnTheGrid() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Cursive")
        let folders = ["Screens", "Look"].map { root.appending(path: $0) }
        let number = #"(-?\d+(?:\.\d+)?)"#
        let patterns = [try NSRegularExpression(pattern: #"\.padding\((?:[^(),]*(?:\([^()]*\))?[^(),]*,\s*)?"# + number + #"\)"#),
                        try NSRegularExpression(pattern: #"spacing:\s*"# + number)]
        let arithmetic = try NSRegularExpression(pattern: #"\.padding\([^)]*[A-Za-z]\s*[+\-*/]\s*\d"#)
        var bad: [String] = [], checked = 0
        for folder in folders {
            for name in try FileManager.default.contentsOfDirectory(atPath: folder.path()) where name.hasSuffix(".swift") {
                let text = try String(contentsOf: folder.appending(path: name), encoding: .utf8)
                for (i, line) in text.components(separatedBy: "\n").enumerated() {
                    let r = NSRange(line.startIndex..., in: line)
                    for p in patterns {
                        for m in p.matches(in: line, range: r) {
                            checked += 1
                            let v = CGFloat(Double(line[Range(m.range(at: 1), in: line)!])!)
                            if !Spacing.allowed.contains(v) { bad.append("\(name):\(i + 1) \(v)") }
                        }
                    }
                    if arithmetic.firstMatch(in: line, range: r) != nil { bad.append("\(name):\(i + 1) arithmetic") }
                }
            }
        }
        XCTAssertGreaterThan(checked, 50, "the lint found the source")
        XCTAssertEqual(bad, [], "gaps off the grid")
    }

    func testFiveTextStyles() {
        XCTAssertEqual(TextStyle.allCases.map(\.size), [34, 24, 17, 15, 13])
        XCTAssertEqual(TextStyle.allCases.map(\.lineHeight), [40, 30, 24, 20, 18])
        XCTAssertEqual([11, 13, 14, 15, 16, 17, 22].map { TextStyle.snap($0).size }, [13, 13, 15, 15, 17, 17, 17])
    }

    func testTrialReminderTwoDaysBeforeTheEnd() {
        let start = Date(timeIntervalSince1970: 1_800_000_000), end = start + 7 * 86_400
        XCTAssertEqual(TrialReminder.date(end: end).timeIntervalSince(start), 5 * 86_400, accuracy: 3_600)
        XCTAssertTrue(TrialReminder.wanted(inTrial: true, willRenew: true, end: end, now: start))
        XCTAssertFalse(TrialReminder.wanted(inTrial: true, willRenew: false, end: end, now: start), "cancelled: no reminder")
        XCTAssertFalse(TrialReminder.wanted(inTrial: false, willRenew: true, end: end, now: start), "paid: no reminder")
        XCTAssertFalse(TrialReminder.wanted(inTrial: true, willRenew: true, end: end, now: start + 6 * 86_400), "day passed")
    }

    /// Open-Meteo's free API is not for commercial use: every mention of it must sit inside #if DEBUG.
    func testOpenMeteoIsDebugOnly() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Cursive")
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)!.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        var found = 0, outside: [String] = []
        for f in files {
            var depth = 0, debug: [Bool] = []
            for (i, line) in try String(contentsOf: f, encoding: .utf8).components(separatedBy: "\n").enumerated() {
                let t = line.trimmingCharacters(in: .whitespaces)
                if t.hasPrefix("#if") { debug.append(t == "#if DEBUG"); depth += 1 }
                else if t.hasPrefix("#endif") { debug.removeLast(); depth -= 1 }
                else if t.hasPrefix("#else"), !debug.isEmpty { debug[debug.count - 1] = false }
                if line.contains("OpenMeteo") || line.lowercased().contains("open-meteo") {
                    found += 1
                    if !debug.contains(true) && !t.hasPrefix("//") && !t.hasPrefix("///") { outside.append("\(f.lastPathComponent):\(i + 1)") }
                }
            }
        }
        XCTAssertGreaterThan(found, 0)
        XCTAssertEqual(outside, [], "Open-Meteo outside #if DEBUG")
    }
}

/// docs/feel.md, Controls: one filled button (KitButton main, HoldButton), one quiet text button (KitButton quiet), one chip
/// (KitChip), the real Toggle, the round frosted button on photos (Circled), one radius scale, flat grounds. Fails when a
/// screen draws a control any other way.
final class ControlsLintTests: XCTestCase {
    func testScreensUseOnlyTheCountedControls() throws {
        let screens = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Cursive/Screens")
        let forbidden: [(String, String)] = [
            ("KitChoice(", "a segmented control"), ("KitRow(", "an icon, label and chevron row"), ("style: .onPhoto", "a third button look"),
            (".bordered", "a system button look"), ("Stepper(", "a stepper"), ("Picker(selection", "a picker"), ("Menu {", "a menu button"),
            ("Capsule().fill(Kit.", "a hand-made filled button"), ("background(Kit.accent", "a second filled button"),
            ("background(Kit.ink", "a black filled button"), ("background(Kit.selected", "a filled selection"),
            ("LinearGradient(colors: [Kit.warm", "a cream gradient ground"),
        ]
        let radius = try NSRegularExpression(pattern: #"cornerRadius: (\d+)"#)
        let allowedRadius: Set<Int> = [20, 28]
        var bad: [String] = []
        for name in try FileManager.default.contentsOfDirectory(atPath: screens.path()) where name.hasSuffix(".swift") {
            for (i, line) in try String(contentsOf: screens.appending(path: name), encoding: .utf8).components(separatedBy: "\n").enumerated() {
                // Apple's photo picker is a plain text button here, not a wheel or a menu.
                let line = line.replacingOccurrences(of: "PhotosPicker(", with: "")
                for (token, what) in forbidden where line.contains(token) { bad.append("\(name):\(i + 1) \(what)") }
                if let style = line.range(of: ".buttonStyle(") {
                    let arg = line[style.upperBound...]
                    if !(arg.hasPrefix("Pressed()") || arg.hasPrefix("Circled(") || arg.hasPrefix(".plain)")) { bad.append("\(name):\(i + 1) button style \(arg.prefix(20))") }
                }
                for m in radius.matches(in: line, range: NSRange(line.startIndex..., in: line)) {
                    let v = Int(line[Range(m.range(at: 1), in: line)!])!
                    if !allowedRadius.contains(v) && v > 4 { bad.append("\(name):\(i + 1) radius \(v)") }
                }
            }
        }
        XCTAssertEqual(bad, [], "controls outside docs/feel.md")
    }
}
