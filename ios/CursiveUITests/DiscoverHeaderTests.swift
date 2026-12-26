import XCTest

/// Audit finding 4: before the header photo is in (loading, or offline with location off) Discover's header was a navy
/// band under ink labels, 1.15:1. With no photo (`-noheader`) the town, the field's prompt and the first example read
/// at 4.5:1 or more: the type (the darkest 1 % of the element's frame: the prompt is a small share of the wide field) against its ground (the median).
@MainActor final class DiscoverHeaderTests: XCTestCase {
    func testHeaderReadsWithoutAPhoto() throws { try check("-noheader") }
    /// The warm clouds of sunrise and sunset, whatever the hour.
    func testHeaderReadsOnItsPhoto() throws { try check("-header") }

    private func check(_ header: String) throws {
        let app = XCUIApplication()
        app.launchArguments = ["-noaccount"] + [header]
        app.launch()
        let town = app.descendants(matching: .any)["town"].firstMatch
        XCTAssertTrue(town.waitForExistence(timeout: 120), "no town line on Discover")
        sleep(header == "-header" ? 8 : 2)
        let shot = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: shot); a.name = "Discover \(header)"; a.lifetime = .keepAlways; add(a)
        if header == "-header" {
            app.swipeUp(velocity: .slow); sleep(1)
            let b = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); b.name = "Discover scrolled"; b.lifetime = .keepAlways; add(b)
            app.swipeDown(); sleep(1)
        }
        let cg = shot.image.cgImage!
        let k = CGFloat(cg.width) / app.windows.firstMatch.frame.width
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let ctx = CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let field = app.descendants(matching: .any)["field"].firstMatch
        // The examples are the wishes the land around allows (c7bf710), so the first is any of them.
        let wishes = ["Above the clouds", "A peak for sunset", "Sunset at a lookout", "A quiet beach", "Sunrise by the ocean", "A waterfall", "Somewhere nobody goes", "Easy and pretty"]
        let chip = app.buttons.matching(NSPredicate(format: "label IN %@", wishes)).firstMatch
        for (label, e) in [("town", town), ("field", field), ("first example", chip)] {
            XCTAssertTrue(e.exists, "no \(label)")
            let f = e.frame
            var l: [Double] = []
            for y in stride(from: f.minY, to: f.maxY, by: 1 / k) {
                for x in stride(from: f.minX, to: f.maxX, by: 1 / k) {
                    let o = (min(cg.height - 1, Int(y * k)) * cg.width + min(cg.width - 1, Int(x * k))) * 4
                    l.append(0.2126 * linear(Double(bytes[o]) / 255) + 0.7152 * linear(Double(bytes[o + 1]) / 255) + 0.0722 * linear(Double(bytes[o + 2]) / 255))
                }
            }
            l.sort()
            let ratio = (l[l.count / 2] + 0.05) / (l[l.count / 100] + 0.05)
            print("discover header \(label): \(String(format: "%.1f", ratio)):1")
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(label) reads at \(ratio)")
        }
    }
}
