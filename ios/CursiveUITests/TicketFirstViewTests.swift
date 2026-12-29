import XCTest

/// The ticket's first view once showed a thin sliver of a card above "Go", under a blank band. Now it opens on the place's
/// picture with everything that is needed to go: checked is that the picture is no blank paper, that the name, the time and
/// the way there stand whole above the foot without scrolling, and that the rest can be brought clear of it.
@MainActor final class TicketFirstViewTests: XCTestCase {
    func testWhatIsNeededIsThereAtOnce() {
        let app = Trip.open(Trip.ticket), name = app.staticTexts["ticketName"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 60), "no ticket")
        let way = app.buttons["Directions"].firstMatch, go = app.buttons["Go"].firstMatch, screen = app.windows.firstMatch.frame
        XCTAssertTrue(Trip.until(go, "isHittable == true"), "no Go")
        let shot = XCUIScreen.main.screenshot(), a = XCTAttachment(screenshot: shot); a.name = "ticket first view"; a.lifetime = .keepAlways; add(a)
        let foot = min(way.frame.minY, go.frame.minY)
        for (what, e) in [("name", name), ("time", app.staticTexts["ticketWhen"].firstMatch), ("way", Trip.text(app, "Leave "))] {
            XCTAssertTrue(e.exists, "no \(what)"); XCTAssertLessThanOrEqual(e.frame.maxY, foot, "the \(what) is under the foot"); XCTAssertTrue(screen.contains(e.frame), "the \(what) runs off the screen")
        }
        for b in [way, go, app.buttons["Cancel plan"].firstMatch] {
            XCTAssertTrue(b.isHittable, "\(b.label) cannot be tapped"); XCTAssertGreaterThanOrEqual(b.frame.height, 44, b.label); XCTAssertGreaterThanOrEqual(b.frame.width, 44, b.label)
        }
        XCTAssertLessThan(Self.paper(shot, CGRect(x: 0, y: 0, width: screen.width, height: name.frame.minY), wide: screen.width), 0.6, "a blank band where the picture stands")
        // Further down, each a whole target clear of the foot.
        for b in ["Invite friends", "Route", "What to bring", "Add to Calendar"] {
            let e = app.buttons[b].firstMatch; XCTAssertTrue(e.exists, "no \(b)")
            for _ in 0..<5 where e.frame.maxY > foot { app.swipeUp(velocity: .slow) }
            XCTAssertLessThanOrEqual(e.frame.maxY, foot, "\(b) stays under the foot"); XCTAssertGreaterThanOrEqual(e.frame.height, 44, b)
        }
    }

    /// How much of a part of the screen is nothing but paper.
    private static func paper(_ shot: XCUIScreenshot, _ r: CGRect, wide: CGFloat) -> Double {
        let cg = shot.image.cgImage!, k = CGFloat(cg.width) / wide
        guard let part = cg.cropping(to: CGRect(x: r.minX * k, y: r.minY * k, width: r.width * k, height: r.height * k)) else { return 1 }
        var bytes = [UInt8](repeating: 0, count: part.width * part.height * 4)
        CGContext(data: &bytes, width: part.width, height: part.height, bitsPerComponent: 8, bytesPerRow: part.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.draw(part, in: CGRect(x: 0, y: 0, width: part.width, height: part.height))
        let all = stride(from: 0, to: bytes.count, by: 4), blank = all.count { min(bytes[$0], bytes[$0 + 1], bytes[$0 + 2]) >= 0xF4 }
        return Double(blank) / Double(max(1, bytes.count / 4))
    }
}
