import XCTest

/// A25 option 2 (coordinator's choice): a late photo shows its tiny softened copy first, then the sharp one; never grey,
/// beige or a flat colour that is not the photo's. With no saved place the ask is large in the middle until a card comes.
@MainActor final class LatePhotoTests: XCTestCase {
    private func shoot(_ name: String) { let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); a.name = name; a.lifetime = .keepAlways; add(a) }

    /// The first card's top half, above its words, as luminance: `spread` is max minus min of a 6 x 6 grid's means (a
    /// flat fill has none), `detail` the mean step between neighbouring pixels (a softened copy has little, a sharp
    /// photo much more).
    private func look(_ app: XCUIApplication) -> (spread: Double, detail: Double)? {
        let heading = app.staticTexts["Today's gem"].firstMatch
        guard heading.exists, let card = app.buttons.allElementsBoundByIndex.first(where: { $0.frame.minY > heading.frame.maxY && $0.frame.width > 300 }) else { return nil }
        let cg = XCUIScreen.main.screenshot().image.cgImage!
        let k = CGFloat(cg.width) / app.windows.firstMatch.frame.width
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let ctx = CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        func lum(_ px: Int, _ py: Int) -> Double {
            let o = (min(cg.height - 1, py) * cg.width + min(cg.width - 1, px)) * 4
            return 0.2126 * Double(bytes[o]) + 0.7152 * Double(bytes[o + 1]) + 0.0722 * Double(bytes[o + 2])
        }
        let r = CGRect(x: card.frame.minX + 12, y: card.frame.minY + 12, width: card.frame.width - 24, height: card.frame.height * 0.45)
        let x0 = Int(r.minX * k), y0 = Int(r.minY * k), w = Int(r.width * k), h = Int(r.height * k)
        var means: [Double] = [], steps = 0.0, n = 0
        for gy in 0..<6 { for gx in 0..<6 {
            var sum = 0.0, m = 0
            for py in stride(from: y0 + gy * h / 6, to: y0 + (gy + 1) * h / 6, by: 2) { for px in stride(from: x0 + gx * w / 6, to: x0 + (gx + 1) * w / 6, by: 2) {
                let v = lum(px, py); sum += v; m += 1
                steps += abs(v - lum(px + 1, py)) + abs(v - lum(px, py + 1)); n += 2
            } }
            means.append(sum / Double(max(1, m)))
        } }
        return ((means.max() ?? 0) - (means.min() ?? 0), steps / Double(max(1, n)))
    }

    private func run(_ mode: String) {
        let app = XCUIApplication()
        app.launchArguments = ["-osmfixture", "-fresh", "-photo", mode]
        app.launch()
        // A system question is never answered for him: Don't Allow.
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if ask.waitForExistence(timeout: 4) {
            let no = ask.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don'")).firstMatch
            if no.exists { no.tap() }
        }
        XCTAssertTrue(app.staticTexts["Today's gem"].firstMatch.waitForExistence(timeout: 60), "no card")
        shoot("\(mode) card up")
        // The tiny copy has come (3 s on the slow network), the sharp one has not (8 s, or never).
        sleep(mode == "slow" ? 2 : 3)
        shoot("\(mode) tiny")
        let soft = look(app)
        XCTAssertNotNil(soft, "no first card")
        XCTAssertGreaterThan(soft?.spread ?? 0, 6, "\(mode): the waiting card is a flat fill, not the photo's softened copy")
        sleep(mode == "slow" ? 12 : 10)
        shoot("\(mode) later")
        let later = look(app)
        print("look \(mode): tiny \(String(describing: soft)), later \(String(describing: later))")
        if mode == "slow" { XCTAssertGreaterThan(later?.detail ?? 0, (soft?.detail ?? 0) * 1.5, "the sharp photo did not come in") }
        else {
            XCTAssertGreaterThan(later?.spread ?? 0, 6, "never: the tiny copy was not kept")
            XCTAssertLessThan(later?.detail ?? 99, (soft?.detail ?? 0) * 1.5 + 0.5, "never: something sharp came")
        }
    }

    func testSlowNetwork() { run("slow") }
    func testPhotoNeverArrives() { run("never") }
}
