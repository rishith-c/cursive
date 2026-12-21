import XCTest

/// The ticket's first view on the 17e showed a thin sliver of terrain above "Go", under a blank band below the
/// perforation (the top of the card is its paper sky). The first view now ends either clearly above the card, or with
/// a recognisable part of it: at least 120 pt of the card above the action stack's 24 pt clear space, and land (a pixel
/// at least 40/255 darker than paper) in at least half of those rows.
@MainActor final class TicketFirstViewTests: XCTestCase {
    func testTheCardShowsOrStaysBelow() {
        let app = XCUIApplication()
        app.launchArguments = ["-open", "A peak above the clouds", "-osmfixture", "-screen", "ticket"]
        app.launch()
        XCTAssertTrue(app.buttons["Invite friends"].firstMatch.waitForExistence(timeout: 240), "no ticket")
        let route = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Route to'"))
        XCTAssertTrue(route.firstMatch.waitForExistence(timeout: 10), "no route card")
        guard let card = route.allElementsBoundByIndex.first(where: { $0.frame.width > 200 }) else { XCTFail("no route card"); return }
        sleep(8)
        let f = card.frame, barTop = app.buttons["Go"].firstMatch.frame.minY - 24
        let shot = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: shot); a.name = "ticket first view"; a.lifetime = .keepAlways; add(a)
        let cg = shot.image.cgImage!
        let k = CGFloat(cg.width) / app.windows.firstMatch.frame.width
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let ctx = CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        func grey(_ x: CGFloat, _ y: CGFloat) -> Int {
            let o = (min(cg.height - 1, Int(y * k)) * cg.width + min(cg.width - 1, Int(x * k))) * 4
            return (Int(bytes[o]) + Int(bytes[o + 1]) + Int(bytes[o + 2])) / 3
        }
        let shown = max(0, min(f.maxY, barTop) - f.minY)
        var rows = 0, land = 0
        for y in stride(from: f.minY, to: f.minY + shown, by: 2) {
            rows += 1
            if stride(from: f.minX + 8, to: f.maxX - 8, by: 2).contains(where: { grey($0, y) <= 0xFE - 40 }) { land += 1 }
        }
        let share = Double(land) / Double(max(1, rows))
        print("ticket first view: card \(f.integral), clear space starts \(Int(barTop)), \(Int(shown)) pt of the card shown, land in \(String(format: "%.2f", share)) of its rows")
        if shown > 8 {
            XCTAssertGreaterThanOrEqual(shown, 120, "only \(Int(shown)) pt of the card in the first view")
            XCTAssertGreaterThanOrEqual(share, 0.5, "the card's first view is mostly blank")
        }
    }
}
