import XCTest

/// The frost under a photo top ends in a gradient to paper, with no line across the screen (Rishith: "smoothest
/// cleanest most seamless no break"). Builder, ticket and invite ended their frost in a hard step; place did not.
/// From just under the title's subtitle, where the frost lies behind the text, to 160 pt below the title (past where the frost ends),
/// in twelve 6 pt columns across the screen, the mean luminance of each 1 pt row is compared with the next. A column is
/// left out of a row where any text, button or image is within 4 pt. A row's step counts by how much it exceeds the
/// usual step of the 8 rows around it (a smooth ramp, steep or gentle, steps like its neighbours; a seam jumps once),
/// and a row counts only with three columns clear. The median excess across the clear columns is a seam when it is
/// over 1.2/255. Measured on both phones, starting under the subtitle: with the frost cut off where the short photo
/// ends (before 38f7e71), builder 2.8 at 363 pt, invite and ticket 2.9 at 403 pt; with the fade, 0.1 to 0.3 on every
/// screen, place included.
@MainActor final class SeamTests: XCTestCase {
    static let peak = ["-open", "A peak above the clouds", "-osmfixture"]

    func testPlace() { check(Self.peak + ["-screen", "place"], ready: "Plan it") }
    func testBuilder() { check(Self.peak + ["-screen", "builder"], ready: "Make the plan") }
    func testTicket() { check(Self.peak + ["-screen", "ticket"], ready: "Invite friends") }
    func testInvite() { check(Self.peak + ["-screen", "invite"], ready: "Send") }

    private func check(_ args: [String], ready: String) {
        let app = XCUIApplication()
        app.launchArguments = ["-noaccount"] + args
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)[ready].firstMatch.waitForExistence(timeout: 240), "never showed \(ready)")
        sleep(4)
        let shot = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: shot); a.name = "seam \(ready)"; a.lifetime = .keepAlways; add(a)
        let cg = shot.image.cgImage!
        let screen = app.windows.firstMatch.frame
        let k = CGFloat(cg.width) / screen.width
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let ctx = CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        /// Mean luminance (0…255) of a 6 pt wide, 1 pt tall patch at column x, row y.
        func patch(_ x: CGFloat, _ y: CGFloat) -> Double {
            var sum = 0.0, n = 0
            for py in Int(y * k)..<Int((y + 1) * k) { for px in Int(x * k)..<Int((x + 6) * k) {
                let o = (min(cg.height - 1, py) * cg.width + min(cg.width - 1, px)) * 4
                sum += 0.2126 * Double(bytes[o]) + 0.7152 * Double(bytes[o + 1]) + 0.0722 * Double(bytes[o + 2]); n += 1
            } }
            return sum / Double(max(1, n))
        }
        let title = app.descendants(matching: .any)["frostCaption"].firstMatch
        XCTAssertTrue(title.exists, "\(ready): no title")
        let things = (app.staticTexts.allElementsBoundByIndex + app.buttons.allElementsBoundByIndex + app.images.allElementsBoundByIndex + app.switches.allElementsBoundByIndex)
            .map(\.frame).filter { !$0.isEmpty && $0.width < screen.width - 8 }.map { $0.insetBy(dx: -4, dy: -4) }
        let columns = (0..<12).map { screen.width * (0.03 + 0.08 * CGFloat($0)) }
        // Each column's row means over the band (nil where text or a control is), then each row's step against the
        // usual step of the 8 rows around it: a smooth ramp, steep or gentle, steps the same as its neighbours; a seam
        // jumps once.
        // Below the subtitle under the title (its glyph edges read as a step), where only the frost lies behind.
        let subtitle = app.staticTexts.allElementsBoundByIndex.map(\.frame)
            .filter { $0.minY >= title.frame.maxY - 2 && $0.minY <= title.frame.maxY + 24 && abs($0.minX - title.frame.minX) < 2 }
        let top = (subtitle.map(\.maxY).max() ?? title.frame.maxY) + 8
        // Only the frost: the band ends above the page's first words under it (the ticket's perforation below them is drawn).
        let next = app.staticTexts.allElementsBoundByIndex.map(\.frame.minY).filter { $0 > top + 8 }.min() ?? .infinity
        let rows = Int(min(screen.height - 160, title.frame.maxY + 160, next - 4) - top)
        let means: [[Double?]] = columns.map { x in (0..<rows).map { r in
            let y = top + CGFloat(r)
            return things.contains { $0.intersects(CGRect(x: x, y: y, width: 6, height: 1)) } ? nil : patch(x, y)
        } }
        var worst = 0.0, at = 0.0
        for r in 4..<(rows - 5) {
            var excess: [Double] = []
            for m in means {
                let steps = (r - 4...r + 4).map { i -> Double? in
                    guard let a = m[i], let b = m[i + 1] else { return nil }
                    return abs(b - a)
                }
                guard let here = steps[4], steps.allSatisfy({ $0 != nil }) else { continue }
                let around = (steps[0..<4] + steps[5...]).compactMap { $0 }.sorted()
                excess.append(here - (around[3] + around[4]) / 2)
            }
            guard excess.count >= 3 else { continue }
            let d = excess.sorted()[excess.count / 2]
            if d > worst { worst = d; at = top + CGFloat(r) }
        }
        print("seam \(ready): worst excess step \(String(format: "%.1f", worst)) at \(Int(at)) pt (title \(title.frame.integral))")
        XCTAssertLessThanOrEqual(worst, 1.2, "\(ready): a hard line across the screen at \(Int(at)) pt")
        app.terminate()
    }
}
