import XCTest

/// Audit finding 9: the floating action bar printed its labels over page text ("Directions" over "Been here", "Go" over
/// "Bring along", the relief card under "Invite friends"). On the place page, the ticket and the plan builder, at rest
/// and part-way through a scroll, the bar's whole frame outside its buttons is paper (99 % of pixels within 6/255 of
/// #FCFCFA): page text is gone before it reaches the bar's labels.
@MainActor final class BarBackingTests: XCTestCase {
    static let peak = ["-open", "A peak above the clouds", "-osmfixture"]

    func testPlace() { check("place", ready: "Plan it") }
    func testTicket() { check("ticket", ready: "Invite friends") }
    func testBuilder() { check("builder", ready: "Make the plan") }

    private func check(_ screen: String, ready: String) {
        let app = XCUIApplication()
        app.launchArguments = Self.peak + ["-screen", screen]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)[ready].firstMatch.waitForExistence(timeout: 240), "\(screen): never showed \(ready)")
        sleep(3)
        measure(app, "\(screen) at rest")
        let scroll = app.scrollViews.firstMatch
        if scroll.exists {
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.6))
            start.press(forDuration: 0.01, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -200)))
            sleep(2)
            measure(app, "\(screen) scrolled")
        }
        app.terminate()
    }

    private func measure(_ app: XCUIApplication, _ label: String) {
        // The page in front: a pushed page's bar, not the one of the page under it.
        let screen = app.windows.firstMatch.frame
        guard let bar = app.otherElements.matching(identifier: "actionBar").allElementsBoundByIndex
            .last(where: { $0.frame.height > 0 && screen.contains($0.frame) }) else { XCTFail("\(label): no action bar"); return }
        let buttons = bar.descendants(matching: .any).allElementsBoundByIndex
            .filter { [.button, .link].contains($0.elementType) && $0.frame.width > 0 }.map { $0.frame.insetBy(dx: -2, dy: -2) }
        let shot = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: shot); a.name = label; a.lifetime = .keepAlways; add(a)
        let cg = shot.image.cgImage!
        let k = CGFloat(cg.width) / app.windows.firstMatch.frame.width
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let ctx = CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        // The bar's band across the whole screen (a bar with only its main button reports just that button's frame).
        let f = CGRect(x: screen.minX, y: bar.frame.minY, width: screen.width, height: bar.frame.height)
        var all = 0, paper = 0
        for y in stride(from: f.minY, to: f.maxY, by: 1 / k) {
            for x in stride(from: f.minX, to: f.maxX, by: 1 / k) where !buttons.contains(where: { $0.contains(CGPoint(x: x, y: y)) }) {
                let o = (min(cg.height - 1, Int(y * k)) * cg.width + min(cg.width - 1, Int(x * k))) * 4
                all += 1
                if abs(Int(bytes[o]) - 0xFC) <= 6, abs(Int(bytes[o + 1]) - 0xFC) <= 6, abs(Int(bytes[o + 2]) - 0xFA) <= 6 { paper += 1 }
            }
        }
        let share = Double(paper) / Double(max(1, all))
        print("bar \(label): \(String(format: "%.3f", share)) paper outside \(buttons.count) buttons, bar \(f), buttons \(buttons), \(all) px")
        XCTAssertGreaterThanOrEqual(share, 0.99, "\(label): only \(share) of the bar outside its buttons is paper")
    }
}
