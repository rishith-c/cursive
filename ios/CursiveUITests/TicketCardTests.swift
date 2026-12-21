import XCTest

/// The ticket (coordinator's look check, 2026-12-21): "Your plan" was white on pale blue, and the route card showed a
/// peach band of the hour's sky over a pale cloud-sea render. Now there is no bar title at rest, and the card is the
/// land and the route on paper: across its top fifth, 95 % of pixels are within 6/255 of paper #FFFEFA, at 2 s and
/// after the 6 s flight; and the land below, above the action bar, has real contrast (the darkest 5 % at least 40/255
/// darker than paper; under a cloud sea it was a pale wash).
@MainActor final class TicketCardTests: XCTestCase {
    func testNoTitleAndNoBandOnTheCard() {
        let app = XCUIApplication()
        app.launchArguments = ["-open", "A peak above the clouds", "-osmfixture", "-screen", "ticket"]
        app.launch()
        XCTAssertTrue(app.buttons["Invite friends"].firstMatch.waitForExistence(timeout: 240), "no ticket")
        XCTAssertFalse(app.staticTexts["Your plan"].exists, "the bar title is back")
        // The card itself, not one of its round buttons.
        let route = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Route to'"))
        XCTAssertTrue(route.firstMatch.waitForExistence(timeout: 10), "no route card")
        guard let card = route.allElementsBoundByIndex.first(where: { $0.frame.width > 200 }) else { XCTFail("no route card wider than a button"); return }
        for wait in [2, 8] {
            sleep(UInt32(wait == 2 ? 2 : 6))
            let f = card.frame
            print("ticket card frame \(f)")
            let shot = XCUIScreen.main.screenshot()
            let a = XCTAttachment(screenshot: shot); a.name = "ticket card at \(wait) s"; a.lifetime = .keepAlways; add(a)
            let cg = shot.image.cgImage!
            let k = CGFloat(cg.width) / app.windows.firstMatch.frame.width
            var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
            let ctx = CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            func px(_ x: CGFloat, _ y: CGFloat) -> (Int, Int, Int) {
                let o = (min(cg.height - 1, Int(y * k)) * cg.width + min(cg.width - 1, Int(x * k))) * 4
                return (Int(bytes[o]), Int(bytes[o + 1]), Int(bytes[o + 2]))
            }
            var n = 0, paper = 0
            for y in stride(from: f.minY + 2, to: f.minY + f.height / 5, by: 1) {
                for x in stride(from: f.minX + 24, to: f.maxX - 24, by: 1) {
                    let p = px(x, y); n += 1
                    if abs(p.0 - 0xFF) <= 6, abs(p.1 - 0xFE) <= 6, abs(p.2 - 0xFA) <= 6 { paper += 1 }
                }
            }
            var land: [Int] = []
            // The land above the action bar (the card runs under it at rest).
            let barTop = app.buttons["Go"].firstMatch.frame.minY - 24
            for y in stride(from: f.minY + f.height / 5, to: min(f.maxY - 8, barTop), by: 2) {
                for x in stride(from: f.minX + 8, to: f.maxX - 8, by: 2) { let p = px(x, y); land.append((p.0 + p.1 + p.2) / 3) }
            }
            land.sort()
            let share = Double(paper) / Double(max(1, n)), dark = land.isEmpty ? 255 : land[land.count / 20]
            print("ticket card at \(wait) s: top \(String(format: "%.3f", share)) paper, land darkest 5 % \(dark)")
            XCTAssertGreaterThanOrEqual(share, 0.95, "a band over the card at \(wait) s")
            XCTAssertLessThanOrEqual(dark, 0xFE - 40, "no land to see on the card at \(wait) s")
        }
    }
}
