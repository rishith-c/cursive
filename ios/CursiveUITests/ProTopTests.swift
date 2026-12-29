import StoreKitTest
import XCTest

/// The first view of the prices, without scrolling: the way out, the heading, what the money buys, all three plans, the
/// button and what will be charged, in that order and clear of each other, and beside the way out the demo. Whoever only glances sees everything there is to know.
@MainActor final class ProTopTests: XCTestCase {
    func testEverythingInTheFirstView() throws {
        let session = try ProPriceTests.shop(); defer { session.clearTransactions() }
        let app = XCUIApplication()
        app.launchArguments = ["-doorless", "-noaccount", "-osmfixture", "-peaks", "-skyfixture", "good", "-screen", "pro", "-notpro"]
        app.launch()
        let out = app.buttons["notNow"].firstMatch
        XCTAssertTrue(out.waitForExistence(timeout: 30), "no way out")
        ProPriceTests.waitForPrices(app)
        moment(); picture("prices first view")
        let screen = app.windows.firstMatch.frame
        var order = [("Not now", out.frame), ("the heading", app.staticTexts["prices"].firstMatch.frame)]
        // The three stand side by side.
        let gifts = ["Best mornings", "Plans with friends", "Every workout"].map { app.descendants(matching: .any)[$0].firstMatch }
        for g in gifts { XCTAssertTrue(g.exists, "\(g) is not said") }
        if gifts.allSatisfy(\.exists) { order.append(("what it buys", gifts.map(\.frame).reduce(.null) { $0.union($1) })) }
        for plan in ["monthly", "yearly", "lifetime"] { order.append((plan, app.buttons["plan.\(plan)"].firstMatch.frame)) }
        order.append(("the button", app.descendants(matching: .any)["actionMain"].firstMatch.frame))
        order.append(("what is charged", app.staticTexts["$79 today. No renewals."].firstMatch.frame))
        order.append(("Restore", app.buttons["Restore"].firstMatch.frame))
        print("prices: " + order.map { "\($0.0) \($0.1.integral)" }.joined(separator: " · "))
        for ((above, a), (below, b)) in zip(order, order.dropFirst()) { XCTAssertLessThanOrEqual(a.maxY, b.minY + 1, "\(below) starts above the end of \(above)") }
        for (name, f) in order { XCTAssertTrue(screen.contains(f) && f.height > 0, "\(name) is not in the first view: \(f)"); XCTAssertGreaterThanOrEqual(f.minX, 23, name); XCTAssertLessThanOrEqual(f.maxX, screen.width - 23, name) }
        let demo = app.buttons["seeDemo"].firstMatch
        XCTAssertTrue(demo.exists && demo.isHittable, "no demo"); XCTAssertGreaterThanOrEqual(demo.frame.height, 44)
        XCTAssertTrue(app.buttons["plan.lifetime"].firstMatch.isSelected, "Lifetime is not chosen from the start")
    }
}
