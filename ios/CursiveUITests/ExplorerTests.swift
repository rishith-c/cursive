import XCTest

/// Audit 10: the 3D explorer showed the model as a tile about 107 × 47 pt in the middle of the screen, and the sky was a
/// dome whose round edge left the page's beige in the corners: the camera framed the root, which holds the sky sphere
/// (eight times the land). Now it frames the land: at opening the model (pixels unlike the sky at the row's left edge)
/// spans at least 200 pt across the middle band, and no corner is the page's beige.
/// Checked from the ticket; a place page opens the same view, but only for a place whose picture is its relief, which
/// the fixture places are not. A drag is not checked here: on the simulator the 3D view reaches the screen only every
/// few seconds (a constant spin with no input showed one changed frame in 14 s), so a screenshot cannot show a turn.
@MainActor final class ExplorerTests: XCTestCase {
    func testFromTheTicket() {
        let app = XCUIApplication()
        app.launchArguments = ["-open", "A peak above the clouds", "-osmfixture", "-screen", "ticket"]
        app.launch()
        XCTAssertTrue(app.buttons["Invite friends"].firstMatch.waitForExistence(timeout: 240), "the ticket never showed")
        let open = app.buttons["Turn the 3D model"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 30), "no way to open the 3D model")
        // Its round button sits on the card's lower corner, low on the first view: scroll the card up first.
        let page = app.scrollViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        page.press(forDuration: 0.05, thenDragTo: page.withOffset(CGVector(dx: 0, dy: -300)))
        sleep(1)
        open.tap()
        XCTAssertTrue(app.staticTexts["Drag to turn · pinch to zoom"].waitForExistence(timeout: 10), "the explorer did not open")
        sleep(8)
        let window = app.windows.firstMatch.frame
        let shot = XCUIScreen.main.screenshot(), cg = shot.image.cgImage!
        let a = XCTAttachment(screenshot: shot); a.name = "explorer at opening"; a.lifetime = .keepAlways; add(a)
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let ctx = CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        let k = CGFloat(cg.width) / window.width
        func rgb(_ x: CGFloat, _ y: CGFloat) -> SIMD3<Int> {
            let o = (min(cg.height - 1, Int(y * k)) * cg.width + min(cg.width - 1, Int(x * k))) * 4
            return SIMD3(Int(bytes[o]), Int(bytes[o + 1]), Int(bytes[o + 2]))
        }
        func far(_ c: SIMD3<Int>, _ d: SIMD3<Int>, _ by: Int) -> Bool { let e = c &- d; return max(abs(e.x), abs(e.y), abs(e.z)) > by }
        // The page's own beige (Kit.warm #F3EFE7) in a corner. The sky's pale mist is within 20 of it, so this looks for
        // the beige itself.
        let beige = SIMD3(0xF3, 0xEF, 0xE7)
        for (x, y) in [(CGFloat(2), CGFloat(2)), (window.width - 3, 2), (2, window.height - 3), (window.width - 3, window.height - 3)] {
            XCTAssertTrue(far(rgb(x, y), beige, 6), "the page's beige shows at the corner \(Int(x)),\(Int(y)): \(rgb(x, y))")
        }
        var minX = window.width, maxX = CGFloat(0)
        for y in stride(from: window.height * 0.3, to: window.height * 0.75, by: 4) {
            let sky = rgb(2, y)
            for x in stride(from: CGFloat(2), to: window.width - 2, by: 2) where far(rgb(x, y), sky, 24) { minX = min(minX, x); maxX = max(maxX, x) }
        }
        let span = max(0, maxX - minX)
        print("explorer: model spans \(Int(span)) pt")
        XCTAssertGreaterThanOrEqual(span, 200, "the model is a postage stamp, \(Int(span)) pt across")
    }
}
