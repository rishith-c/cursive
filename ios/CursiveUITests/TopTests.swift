import XCTest

/// A top is the place's photo fading to paper, or plain paper, never a colour wash on its own (docs/gems.md, "Top
/// colour comes from a photo chosen for the moment"). Builder, ticket and invite opened on the photo's empty sky, a
/// plain blue gradient. In the band from 72 pt to 8 pt above the title, 80 pt in from each side (clear of the round
/// buttons and a sheet's grabber), a photo varies along each row: a wash only changes from top to bottom. The mean
/// spread of luminance along a row (its standard deviation) is at least 6/255 (the sky-only tops measured 1.9 and 2.5;
/// the photo 9.4 to 14). A top with no photo is paper: 99 % of the band within 6/255.
@MainActor final class TopTests: XCTestCase {
    static let peak = ["-open", "A peak above the clouds", "-osmfixture"]

    func testBuilder() { check(Self.peak + ["-screen", "builder"], ready: "Make the plan", photo: true) }
    func testTicket() { check(Self.peak + ["-screen", "ticket"], ready: "Invite friends", photo: true) }
    func testInvite() { check(Self.peak + ["-screen", "invite"], ready: "Send", photo: true) }
    func testProWithoutAPhoto() { check(["-screen", "pro", "-notpro"], ready: "Cursive Pro", photo: false) }

    private func check(_ args: [String], ready: String, photo: Bool) {
        let app = XCUIApplication()
        app.launchArguments = args
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)[ready].firstMatch.waitForExistence(timeout: 240), "never showed \(ready)")
        sleep(4)
        let shot = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: shot); a.name = "top \(ready)"; a.lifetime = .keepAlways; add(a)
        let cg = shot.image.cgImage!
        let screen = app.windows.firstMatch.frame
        let k = CGFloat(cg.width) / screen.width
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let ctx = CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        func px(_ x: CGFloat, _ y: CGFloat) -> (Int, Int, Int) {
            let o = (Int(y * k) * cg.width + Int(x * k)) * 4
            return (Int(bytes[o]), Int(bytes[o + 1]), Int(bytes[o + 2]))
        }
        func lum(_ p: (Int, Int, Int)) -> Double { 0.2126 * Double(p.0) + 0.7152 * Double(p.1) + 0.0722 * Double(p.2) }
        let title = app.descendants(matching: .any)["frostCaption"].firstMatch
        XCTAssertTrue(title.exists, "\(ready): no title")
        var spread = 0.0, rows = 0, n = 0, paper = 0
        for y in stride(from: CGFloat(72), to: title.frame.minY - 8, by: 1) {
            var row: [Double] = []
            for x in stride(from: CGFloat(80), to: screen.width - 80, by: 1) {
                let p = px(x, y)
                row.append(lum(p)); n += 1
                if abs(p.0 - 0xFF) <= 6, abs(p.1 - 0xFE) <= 6, abs(p.2 - 0xFA) <= 6 { paper += 1 }
            }
            let mean = row.reduce(0, +) / Double(row.count)
            spread += (row.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(row.count)).squareRoot(); rows += 1
        }
        let detail = spread / Double(max(1, rows)), share = Double(paper) / Double(max(1, n))
        print("top \(ready): detail \(String(format: "%.2f", detail)), paper \(String(format: "%.3f", share))")
        if photo { XCTAssertGreaterThanOrEqual(detail, 6, "\(ready): the top is a plain wash, no photo in it") }
        else { XCTAssertGreaterThanOrEqual(share, 0.99, "\(ready): a top with no photo is not paper") }
        app.terminate()
    }
}
