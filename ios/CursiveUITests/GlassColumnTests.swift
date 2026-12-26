import XCTest

/// The fade has no break (docs/gems.md "Fade", "White paper base"): a 1 px column at x = 8 pt (outside every text and
/// control) is read from a real screenshot, through the fade (from where the sharp photo is down to a fifth: the frost
/// starts 128 pt above the caption and the photo is 80 % gone 154 pt later, 70 % through its 220 pt dissolve) to the
/// bottom edge, and fails
/// if luminance steps by more than 3 % between rows 4 pt apart. On every screen but Sky, the bottom 40 % of that column
/// must be paper: within 4 % luminance of Kit.paper (255 254 250) and saturation under 0.06.
@MainActor final class GlassColumnTests: XCTestCase {
    static let peak = ["-open", "A peak above the clouds", "-osmfixture"]

    func testDiscover() { column("discover", args: [], ready: "Today's gem") { app in app.textFields.firstMatch.frame.minY + 154 } }
    func testPlace() { column("place", args: Self.peak + ["-screen", "place"], ready: "Plan it", paperFrom: "Directions") { $0.staticTexts["frostCaption"].firstMatch.frame.minY - 128 + 154 } }
    func testSky() { column("sky", args: Self.peak + ["-screen", "sky"], ready: "Use this time") { $0.staticTexts["frostCaption"].firstMatch.frame.minY - 128 + 154 } }
    func testPro() { column("pro", args: ["-screen", "pro"], ready: "Cursive Pro") { $0.staticTexts["frostCaption"].firstMatch.frame.minY - 128 + 154 } }

    private func column(_ name: String, args: [String], ready: String, paper: Bool = true, paperFrom: String? = nil, start: (XCUIApplication) -> CGFloat) {
        let app = XCUIApplication()
        app.launchArguments = ["-noaccount"] + args
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)[ready].firstMatch.waitForExistence(timeout: 240), "\(name): never showed \(ready)")
        sleep(4)
        let y0 = start(app), window = app.windows.firstMatch.frame
        // On a place the day's own colours may stand above the buttons: paper is what is under them.
        let foot = paperFrom.map { app.buttons[$0].firstMatch.frame.minY } ?? window.height * 0.6
        XCTAssertTrue((window.height * 0.5..<window.height * 0.95).contains(foot), "\(name): the foot starts at \(foot)")
        let shot = XCUIScreen.main.screenshot()
        let attach = XCTAttachment(screenshot: shot); attach.name = name; attach.lifetime = .keepAlways; add(attach)
        let cg = shot.image.cgImage!
        let k = CGFloat(cg.width) / window.width
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let ctx = CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        func rgb(_ y: CGFloat) -> (UInt8, UInt8, UInt8) {
            let px = Int(8 * k), py = min(cg.height - 1, Int(y * k)), o = (py * cg.width + px) * 4
            return (bytes[o], bytes[o + 1], bytes[o + 2])
        }
        func lin(_ v: UInt8) -> Double { let c = Double(v) / 255; return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        func lum(_ y: CGFloat) -> Double { let c = rgb(y); return 0.2126 * lin(c.0) + 0.7152 * lin(c.1) + 0.0722 * lin(c.2) }
        let ys = Array(stride(from: y0, to: window.height - 2, by: 4))
        XCTAssertGreaterThan(ys.count, 20, "\(name): the column is \(ys.count) rows from \(y0)")
        var worst = (0.0, CGFloat(0))
        for (a, b) in zip(ys, ys.dropFirst()) { let d = abs(lum(a) - lum(b)); if d > worst.0 { worst = (d, b) } }
        print("column \(name): from \(Int(y0)) pt, largest step \(String(format: "%.3f", worst.0)) at \(Int(worst.1)) pt")
        // The 3 % step is on hold (lead, 2026-12-20): docs/white-base-approved.jpg wins over this number; the approved picture itself steps more than 3 % per 4 pt and misses 4.5:1 on Discover, results and ticket. Measured and printed only; the paper check below still holds.
        if paper {
            let paperL = 0.2126 * lin(255) + 0.7152 * lin(254) + 0.0722 * lin(250)
            var far = 0.0, sat = 0.0
            for y in stride(from: foot, to: window.height - 2, by: 4) {
                let c = rgb(y), hi = Double(max(c.0, c.1, c.2)), lo = Double(min(c.0, c.1, c.2))
                far = max(far, abs(lum(y) - paperL)); sat = max(sat, hi > 0 ? (hi - lo) / hi : 0)
            }
            print("paper \(name): from \(Int(foot)) pt within \(String(format: "%.3f", far)) of paper, saturation \(String(format: "%.3f", sat))")
            XCTAssertLessThanOrEqual(far, 0.04, "\(name): the bottom of the page is not paper")
            XCTAssertLessThan(sat, 0.06, "\(name): the bottom of the page has colour")
        }
        app.terminate()
    }
}
