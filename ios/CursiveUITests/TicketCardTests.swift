import XCTest

/// The ticket was a card with the route on paper; since 2026-12-28 the place's own picture stands behind its name. What can
/// go wrong there now: the name or the time cannot be read on the picture, the name runs under the clock or the round
/// buttons, or the way there is told in the wrong order.
@MainActor final class TicketCardTests: XCTestCase {
    func testTheWordsStandClearOnThePicture() {
        let app = Trip.open(Trip.ticket), name = app.staticTexts["ticketName"].firstMatch, when = app.staticTexts["ticketWhen"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 60), "no ticket"); XCTAssertTrue(when.exists, "no time on it")
        XCTAssertFalse(app.staticTexts["Your plan"].exists, "the bar title is back")
        let back = app.buttons["Back"].firstMatch.frame
        XCTAssertGreaterThanOrEqual(back.minY, 40, "Back is under the clock"); XCTAssertGreaterThanOrEqual(name.frame.minY, back.maxY, "the name runs under the round buttons")
        XCTAssertGreaterThanOrEqual(when.frame.minY, name.frame.maxY - 1, "the time stands on the name")
        // On the drawn land at once, and on the photograph, which may fade in later.
        for wait in [1, 4] {
            sleep(UInt32(wait))
            let shot = XCUIScreen.main.screenshot(), a = XCTAttachment(screenshot: shot); a.name = "ticket after \(wait) s more"; a.lifetime = .keepAlways; add(a)
            for (what, e) in [("name", name), ("time", when)] {
                let c = Self.contrast(shot, e.frame, wide: app.windows.firstMatch.frame.width)
                XCTAssertGreaterThanOrEqual(c, 4.5, "the \(what) is hard to read: \(c) to 1")
            }
        }
    }

    /// Leave, be there, then the light, from left to right and one after the other.
    func testTheWayInItsOrder() {
        let app = Trip.open(Trip.ticket), leave = Trip.text(app, "Leave "), there = Trip.text(app, "Arrive ")
        XCTAssertTrue(leave.waitForExistence(timeout: 60), "it does not say when to leave"); XCTAssertTrue(there.exists, "it does not say when you are there")
        XCTAssertLessThan(leave.frame.maxX, there.frame.minX + 1)
        guard let a = Trip.minutes(leave.label), let b = Trip.minutes(there.label) else { return XCTFail("no times: \(leave.label), \(there.label)") }
        // The drive is 68 minutes, give or take the rounding; a walk from the road may come on top.
        XCTAssertGreaterThanOrEqual((b - a + 1_440) % 1_440, 67, "\(leave.label), \(there.label)")
    }

    /// The darkest in a frame, its type, against the ground around it.
    static func contrast(_ shot: XCUIScreenshot, _ r: CGRect, wide: CGFloat) -> Double {
        let cg = shot.image.cgImage!, k = CGFloat(cg.width) / wide
        guard let part = cg.cropping(to: CGRect(x: r.minX * k, y: r.minY * k, width: r.width * k, height: r.height * k)) else { return 0 }
        var bytes = [UInt8](repeating: 0, count: part.width * part.height * 4)
        CGContext(data: &bytes, width: part.width, height: part.height, bitsPerComponent: 8, bytesPerRow: part.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.draw(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height))
        func linear(_ c: UInt8) -> Double { let v = Double(c) / 255; return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let l = stride(from: 0, to: bytes.count, by: 4).map { 0.2126 * linear(bytes[$0]) + 0.7152 * linear(bytes[$0 + 1]) + 0.0722 * linear(bytes[$0 + 2]) }.sorted()
        return (l[l.count / 2] + 0.05) / (l[l.count / 100] + 0.05)
    }
}
