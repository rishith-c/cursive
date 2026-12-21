import XCTest

/// The word bar floats on the bare page (approved picture, docs/white-base-approved.jpg): the cards fade out in the
/// 32 pt above it and are clear by its top, so at rest and while scrolling the top 20 pt of the pill and the margins
/// beside it are paper within 0.03, and no 1 px line runs across the screen above it. The pill's own soft shadow
/// (buttons.css nav: 2 pt down, 16 pt blur, 8 % ink) may darken the 20 pt round its outline by up to 0.06.
@MainActor final class FloatingBarTests: XCTestCase {
    func testPillFloatsOnPaper() throws {
        let app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.staticTexts["Today's gem"].firstMatch.waitForExistence(timeout: 120))
        sleep(4)
        let bar = app.otherElements["tabBar"].firstMatch
        XCTAssertTrue(bar.exists, "no word bar")
        let window = app.windows.firstMatch.frame
        let paper: [Double] = [255, 254, 250]
        for attempt in 0..<4 {
            let image = XCUIScreen.main.screenshot()
            let cg = image.image.cgImage!
            let k = CGFloat(cg.width) / window.width
            var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            let ctx = CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            /// The largest channel difference from paper at a point, 0…1 (the bitmap's first row is the screen's top).
            func off(_ x: CGFloat, _ y: CGFloat) -> Double {
                let o = (min(cg.height - 1, Int(y * k)) * cg.width + min(cg.width - 1, Int(x * k))) * 4
                return (0..<3).map { abs(Double(bytes[o + $0]) - paper[$0]) / 255 }.max()!
            }
            func lum(_ x: CGFloat, _ y: CGFloat) -> Double {
                let o = (min(cg.height - 1, Int(y * k)) * cg.width + min(cg.width - 1, Int(x * k))) * 4
                return (Double(bytes[o]) * 0.2126 + Double(bytes[o + 1]) * 0.7152 + Double(bytes[o + 2]) * 0.0722) / 255
            }
            // The element's frame is the capsule; its hairline (a 3 pt rim round the outline) is the pill's own.
            let pill = bar.frame, r = pill.height / 2
            func edge(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
                let cx = min(pill.maxX - r, max(pill.minX + r, x))
                return abs(hypot(x - cx, y - pill.midY) - r)
            }
            func rim(_ x: CGFloat, _ y: CGFloat) -> Bool { edge(x, y) < 3 }
            // The pill's top 14 pt (its labels start below that) across the screen, and the margins beside its full height.
            var worst = 0.0, at = CGPoint.zero
            func check(_ x: CGFloat, _ y: CGFloat) {
                let d = off(x, y) - (edge(x, y) < 20 ? 0.03 : 0)
                if d > worst { worst = d; at = CGPoint(x: x, y: y) }
            }
            for y in stride(from: pill.minY + 2, to: pill.minY + 14, by: 1) {
                for x in stride(from: CGFloat(1), to: window.width - 1, by: 2) where !rim(x, y) { check(x, y) }
            }
            for y in stride(from: pill.minY, to: pill.maxY, by: 2) {
                for x in stride(from: CGFloat(1), to: pill.minX, by: 2) where !rim(x, y) { check(x, y) }
                for x in stride(from: pill.maxX, to: window.width - 1, by: 2) where !rim(x, y) { check(x, y) }
            }
            print("pill after \(attempt) swipes: behind and beside the pill within \(String(format: "%.3f", worst)) of paper (worst at \(Int(at.x)),\(Int(at.y)); pill \(pill.integral))")
            if worst > 0.03 { let a = XCTAttachment(screenshot: image); a.name = "pill \(attempt)"; a.lifetime = .keepAlways; add(a) }
            XCTAssertLessThanOrEqual(worst, 0.03, "a card shows behind or beside the pill after \(attempt) swipes")
            // No full-width hairline in the 24 pt above the pill.
            let across = Array(stride(from: CGFloat(1), to: window.width - 1, by: 1))
            for y in stride(from: pill.minY - 24, to: pill.minY, by: 1 / k) {
                let odd = across.filter { x in abs(lum(x, y) - lum(x, y - 1 / k)) > 0.03 && abs(lum(x, y) - lum(x, y + 1 / k)) > 0.03 }.count
                XCTAssertLessThan(Double(odd) / Double(across.count), 0.9, "a line runs across the screen at y \(y)")
            }
            let start = app.scrollViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.6))
            start.press(forDuration: 0.01, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -170)))
            sleep(2)
        }
        app.terminate()
    }

    /// The search capsule is one target at least 44 pt tall, and the navy town line reads at 4.5:1 on the sky behind it
    /// (the darkest third of the pixels in its frame is the type; the brightest half is the photo).
    func testSearchTargetAndTownContrast() throws {
        let app = XCUIApplication()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.staticTexts["Today's gem"].firstMatch.waitForExistence(timeout: 120))
        sleep(3)
        let field = app.otherElements["field"].firstMatch
        XCTAssertTrue(field.exists, "no search capsule")
        print("search capsule \(Int(field.frame.width))x\(Int(field.frame.height))")
        XCTAssertGreaterThanOrEqual(field.frame.height, 44)
        let town = app.descendants(matching: .any)["town"].firstMatch
        XCTAssertTrue(town.exists, "no town line")
        let cg = XCUIScreen.main.screenshot().image.cgImage!
        let k = CGFloat(cg.width) / app.windows.firstMatch.frame.width
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let ctx = CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let f = town.frame
        var l: [Double] = []
        for y in stride(from: f.minY, to: f.maxY, by: 1) {
            for x in stride(from: f.minX, to: f.maxX, by: 1) {
                let o = (Int(y * k) * cg.width + Int(x * k)) * 4
                l.append(0.2126 * linear(Double(bytes[o]) / 255) + 0.7152 * linear(Double(bytes[o + 1]) / 255) + 0.0722 * linear(Double(bytes[o + 2]) / 255))
            }
        }
        l.sort()
        let navy = 0.2126 * linear(0x14 / 255.0) + 0.7152 * linear(0x2b / 255.0) + 0.0722 * linear(0x48 / 255.0)
        let ground = l[l.count / 2]
        let ratio = (ground + 0.05) / (navy + 0.05)
        print("town line: navy on the sky at \(String(format: "%.1f", ratio)):1 (darkest ground pixel)")
        XCTAssertGreaterThanOrEqual(ratio, 4.5)
        app.terminate()
    }
}
