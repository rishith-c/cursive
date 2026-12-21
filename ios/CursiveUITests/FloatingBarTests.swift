import XCTest

/// The word bar floats on its own (Rishith: "Remove the OS chin if we have this pill navigation"): with a card
/// scrolled under it, the row 4 pt above the pill and the rows beside it at its centre show that card, not a strip,
/// and no 1 px line runs across the screen near the pill.
@MainActor final class FloatingBarTests: XCTestCase {
    func testNoChinBehindThePill() throws {
        let app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.staticTexts["Today's gem"].firstMatch.waitForExistence(timeout: 120))
        sleep(4)
        let pill = app.otherElements["tabBar"].firstMatch
        XCTAssertTrue(pill.exists, "no word bar")
        let window = app.windows.firstMatch.frame
        var found = false
        for attempt in 0..<8 {
            let image = XCUIScreen.main.screenshot()
            let cg = image.image.cgImage!
            let k = CGFloat(cg.width) / window.width
            var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            let ctx = CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            func row(_ y: CGFloat, _ xs: [CGFloat]) -> [Double] {
                let py = min(cg.height - 1, Int(y * k))
                return xs.map { x in let o = (py * cg.width + min(cg.width - 1, Int(x * k))) * 4; return (Double(bytes[o]) * 0.2126 + Double(bytes[o + 1]) * 0.7152 + Double(bytes[o + 2]) * 0.0722) / 255 }
            }
            func spread(_ v: [Double]) -> Double { let m = v.reduce(0, +) / Double(v.count); return (v.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(v.count)).squareRoot() }
            let f = pill.frame
            let across = Array(stride(from: CGFloat(1), to: window.width - 1, by: 1))
            let beside = across.filter { $0 < f.minX - 2 || $0 > f.maxX + 2 }
            let above = row(f.minY - 4, across), side = row(f.midY, beside)
            // A card under the pill shows as varied pixels at the pill's centre height beside it.
            if spread(side) > 0.04 {
                found = true
                let a = XCTAttachment(screenshot: image); a.name = "card under the pill"; a.lifetime = .keepAlways; add(a)
                XCTAssertGreaterThan(spread(above), 0.02, "the row above the pill is one flat colour: a strip")
                // No full-width hairline in the 24 pt above the pill: a row that differs from both neighbours almost everywhere.
                for y in stride(from: f.minY - 24, to: f.minY + 1, by: 1 / k) {
                    let r = row(y, across), up = row(y - 1 / k, across), down = row(y + 1 / k, across)
                    let odd = zip(zip(r, up), down).filter { abs($0.0 - $0.1) > 0.03 && abs($0.0 - $1) > 0.03 }.count
                    XCTAssertLessThan(Double(odd) / Double(r.count), 0.9, "a line runs across the screen at y \(y)")
                }
                print("pill: card found after \(attempt) swipes; above spread \(String(format: "%.3f", spread(above))), beside \(String(format: "%.3f", spread(side)))")
                break
            }
            let start = app.scrollViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.6))
            start.press(forDuration: 0.01, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -170)))
            sleep(2)
        }
        XCTAssertTrue(found, "no card ever passed under the pill")
        app.terminate()
    }
}
