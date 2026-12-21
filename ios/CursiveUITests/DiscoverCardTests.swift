import XCTest

/// Discover leftovers (coordinator's look check, 2026-12-20): Today's gem said "Viewpoint · 1.5 mi" above a line that
/// said it again; the word bar's other words were grey and it had an outline. Now the card's distance is said once, and
/// the words not chosen are navy (#142B48: their darkest 2 % within 24/255 of it, a grey would be 0x6x neutral).
@MainActor final class DiscoverCardTests: XCTestCase {
    func testDistanceOnceAndNavyWords() {
        let app = XCUIApplication()
        app.launchArguments = ["-noheader"]
        app.launch()
        let heading = app.staticTexts["Today's gem"].firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 120), "no Today's gem")
        sleep(8)
        let card = app.buttons.allElementsBoundByIndex.first { $0.frame.minY > heading.frame.maxY && $0.frame.width > 300 }
        XCTAssertNotNil(card, "no card under Today's gem")
        if let card {
            let label = card.label
            let miles = (try? NSRegularExpression(pattern: "[0-9.]+ (mi|km|ft|m)\\b"))?.matches(in: label, range: NSRange(label.startIndex..., in: label)).count ?? 0
            print("card label: \(label)")
            XCTAssertLessThanOrEqual(miles, 1, "the distance is said \(miles) times: \(label)")
        }
        let plans = app.buttons["Plans"].firstMatch
        let shot = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: shot); a.name = "Discover card and word bar"; a.lifetime = .keepAlways; add(a)
        let cg = shot.image.cgImage!
        let k = CGFloat(cg.width) / app.windows.firstMatch.frame.width
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let ctx = CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        var px: [(Int, Int, Int)] = []
        let f = plans.frame
        for y in stride(from: f.minY, to: f.maxY, by: 1 / k) {
            for x in stride(from: f.minX, to: f.maxX, by: 1 / k) {
                let o = (min(cg.height - 1, Int(y * k)) * cg.width + min(cg.width - 1, Int(x * k))) * 4
                px.append((Int(bytes[o]), Int(bytes[o + 1]), Int(bytes[o + 2])))
            }
        }
        px.sort { $0.0 + $0.1 + $0.2 < $1.0 + $1.1 + $1.2 }
        let dark = px.prefix(max(1, px.count / 50))
        let mean = (dark.map(\.0).reduce(0, +) / dark.count, dark.map(\.1).reduce(0, +) / dark.count, dark.map(\.2).reduce(0, +) / dark.count)
        print("Plans word darkest 2 %: \(mean)")
        XCTAssertLessThanOrEqual(abs(mean.0 - 0x14) + abs(mean.1 - 0x2B) + abs(mean.2 - 0x48), 72, "Plans is not navy: \(mean)")
    }
}
