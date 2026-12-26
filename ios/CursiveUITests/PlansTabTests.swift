import XCTest

/// Audit finding 2: the Plans tab never showed a plan. Make one, relaunch, open Plans: the place and a countdown
/// are there, and a tap opens its ticket.
@MainActor final class PlansTabTests: XCTestCase {
    /// The sheet's Plans list, from a clean fixture: three plans at other places, days and countdowns, once each.
    func testThreeDifferentPlans() {
        let app = XCUIApplication()
        app.launchArguments = ["-planfixture"]
        app.launch()
        let plans = app.buttons["Plans"].firstMatch
        XCTAssertTrue(plans.waitForExistence(timeout: 120), "no Plans tab")
        plans.tap()
        for name in ["East Peak", "Mount Davidson", "Rodeo Beach"] {
            XCTAssertTrue(app.staticTexts[name].firstMatch.waitForExistence(timeout: 10), "\(name) is not on Plans")
            XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == %@", name)).count, 1, "\(name) shows more than once")
        }
        let countdowns = app.staticTexts.matching(identifier: "countdown").allElementsBoundByIndex.map(\.label)
        XCTAssertEqual(countdowns.count, 3)
        XCTAssertEqual(Set(countdowns).count, 3, "the countdowns are not all different: \(countdowns)")
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "Plans fixture"; shot.lifetime = .keepAlways; add(shot)
    }

    func testAMadePlanShowsAndOpens() {
        let make = XCUIApplication()
        make.launchArguments = ["-open", "A peak above the clouds", "-osmfixture", "-screen", "ticket"]
        make.launch()
        XCTAssertTrue(make.buttons["Invite friends"].firstMatch.waitForExistence(timeout: 240), "no plan was made")
        // The wish picks its place by the hour's sky (East Peak or Mount Davidson today), so read it off the ticket.
        // "Who's in?", which the ticket opens from, has the same kind of title.
        let title = make.staticTexts.matching(NSPredicate(format: "identifier == 'frostCaption' AND label != %@", "Who's in?")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 20), "no ticket")
        let place = title.label
        make.terminate()

        let app = XCUIApplication()
        app.launchArguments += ["-noaccount"]; app.launch()
        let plans = app.buttons["Plans"].firstMatch
        XCTAssertTrue(plans.waitForExistence(timeout: 120), "no Plans tab")
        plans.tap()
        XCTAssertTrue(app.staticTexts[place].firstMatch.waitForExistence(timeout: 10), "\(place), the plan's place, is not on Plans")
        let countdown = app.staticTexts["countdown"].firstMatch
        XCTAssertTrue(countdown.exists, "no countdown")
        XCTAssertTrue(countdown.label.hasPrefix("In "), "countdown reads \(countdown.label)")
        let image = XCUIScreen.main.screenshot()
        let shot = XCTAttachment(screenshot: image); shot.name = "Plans with a plan"; shot.lifetime = .keepAlways; add(shot)
        // Nothing behind the word bar: the list fades out in the 32 pt above it (as Discover's cards), so across the
        // screen from the bar's top to 5 pt into it (above the grey pill) every pixel is within 0.06 of paper (the pill's
        // own soft shadow included).
        let pill = app.otherElements["tabBar"].firstMatch.frame, window = app.windows.firstMatch.frame
        let cg = image.image.cgImage!, k = CGFloat(cg.width) / window.width
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let ctx = CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        let paper: [Double] = [255, 254, 250]
        var worst = 0.0
        for y in stride(from: pill.minY + 1, to: pill.minY + 5, by: 1) {
            for x in stride(from: CGFloat(1), to: window.width - 1, by: 1) {
                let o = (Int(y * k) * cg.width + Int(x * k)) * 4
                worst = max(worst, (0..<3).map { abs(Double(bytes[o + $0]) - paper[$0]) / 255 }.max()!)
            }
        }
        print("plans: behind the top of the word bar within \(worst) of paper")
        XCTAssertLessThanOrEqual(worst, 0.06, "a plan shows behind the word bar")
        app.staticTexts[place].firstMatch.tap()
        XCTAssertTrue(app.buttons["Invite friends"].firstMatch.waitForExistence(timeout: 10), "a tap did not open the ticket")
    }
}
