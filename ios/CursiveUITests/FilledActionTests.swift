import XCTest

/// The one filled action on every screen with a footer (TOKENS.md, buttons.css, A8 column 1): ink #0B0C0E, the full
/// content width (screen less the two 24 pt margins), 56 tall, 16 pt continuous corners. The fill is read from the
/// screenshot: ink just inside the left edge and the top edge, ink at (6, 8) in from the corner (a capsule is clear
/// there), and clear at (4, 4) (a 12 pt or smaller corner is ink there).
@MainActor final class FilledActionTests: XCTestCase {
    static let peak = ["-open", "A peak above the clouds", "-osmfixture"]

    func testPlace() { check(Self.peak + ["-screen", "place"], ready: "Plan it") }
    func testSky() { check(Self.peak + ["-screen", "sky", "-skyfixture", "good", "-minute", "720"], ready: "Use this time") }
    func testBuilder() { check(Self.peak + ["-screen", "builder"], ready: "Make the plan") }
    func testTicket() { check(Self.peak + ["-screen", "ticket"], ready: "Invite friends") }
    func testInvite() { check(Self.peak + ["-screen", "invite"], ready: "Send") }
    func testPro() { check(["-screen", "pro", "-notpro"], ready: "Cursive Pro") }
    func testPlansEmpty() {
        check(["-noplans"], ready: "Find a place") { app in
            let plans = app.buttons["Plans"].firstMatch
            XCTAssertTrue(plans.waitForExistence(timeout: 120), "no Plans tab")
            plans.tap()
        }
    }

    private func check(_ args: [String], ready: String, open: ((XCUIApplication) -> Void)? = nil) {
        let app = XCUIApplication()
        app.launchArguments = ["-noaccount"] + args
        app.launch()
        open?(app)
        XCTAssertTrue(app.descendants(matching: .any)[ready].firstMatch.waitForExistence(timeout: 240), "never showed \(ready)")
        sleep(3)
        let screen = app.windows.firstMatch.frame
        let mains = app.descendants(matching: .any).matching(identifier: "actionMain").allElementsBoundByIndex
            .filter { $0.frame.width > 0 && screen.contains($0.frame) }
        guard let main = mains.last else { XCTFail("\(ready): no filled action"); return }
        let f = main.frame
        let shot = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: shot); a.name = ready; a.lifetime = .keepAlways; add(a)
        let cg = shot.image.cgImage!
        let k = CGFloat(cg.width) / screen.width
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let ctx = CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        func ink(_ dx: CGFloat, _ dy: CGFloat) -> Bool {
            let o = (Int((f.minY + dy) * k) * cg.width + Int((f.minX + dx) * k)) * 4
            return abs(Int(bytes[o]) - 0x0B) <= 6 && abs(Int(bytes[o + 1]) - 0x0C) <= 6 && abs(Int(bytes[o + 2]) - 0x0E) <= 6
        }
        print("filled \(ready): \(f) on \(screen.width) wide")
        XCTAssertEqual(f.width, screen.width - 48, accuracy: 1, "\(ready): not the full content width")
        XCTAssertEqual(f.height, 56, accuracy: 1, "\(ready): not 56 tall")
        XCTAssertTrue(ink(2, f.height / 2), "\(ready): not ink inside the left edge")
        XCTAssertTrue(ink(f.width / 2, 2), "\(ready): not ink inside the top edge")
        XCTAssertTrue(ink(6, 8), "\(ready): corner rounder than 16 pt")
        XCTAssertFalse(ink(4, 4), "\(ready): corner sharper than 16 pt")
        app.terminate()
    }
}
