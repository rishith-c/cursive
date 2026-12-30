import StoreKitTest
import Vision
import XCTest

/// The prices are a page of their own, the whole screen under one sky. Without scrolling: the word, what the money buys,
/// Monthly beside Yearly, Lifetime under them across the page, the button, what will be charged and the links, in that order
/// and clear of each other, and the largest price is Lifetime's. Whoever only glances sees everything there is to know.
/// From inside the app a round cross leads back; on the way in there is none, and no way past them.
@MainActor final class ProTopTests: XCTestCase {
    /// Our own places and a made-up sky, for someone who has not paid.
    private static let unpaid = ["-noaccount", "-osmfixture", "-peaks", "-skyfixture", "good", "-notpro"]
    /// Their sky once the sun is up: at the top of the screen, and from the middle down (`Daybreak` in Screens/Paywall.swift).
    private static let high = SIMD3(0x4E, 0xB0, 0xAF), low = SIMD3(0x86, 0xE4, 0xD5)
    private func any(_ id: String, _ app: XCUIApplication) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    func testEverythingInTheFirstView() throws {
        let session = try ProPriceTests.shop(); defer { session.clearTransactions() }
        let app = Trip.open(Self.unpaid + ["-screen", "pro"]), out = app.buttons["notNow"].firstMatch
        XCTAssertTrue(out.waitForExistence(timeout: 30), "no way out")
        ProPriceTests.waitForPrices(app); moment(3)   // the word is written and the sun is up
        let d = Drawn(app, "prices first view", in: self), screen = app.windows.firstMatch.frame, links = ProPriceTests.links(app)
        func frame(_ id: String) -> CGRect { let e = any(id, app); XCTAssertTrue(e.exists, "not there: \(id)"); return e.exists ? e.frame : .null }
        let buys = frame("Best mornings. Plans with friends. Every workout."), month = frame("plan.monthly"), year = frame("plan.yearly"), life = frame("plan.lifetime")
        let order = [("the heading", frame("prices")), ("what it buys", buys), ("Monthly and Yearly", month.union(year)), ("Lifetime", life), ("the button", frame("actionMain")),
                     ("what is charged", frame("$80 today. No renewals.")), ("the links", links.map(\.frame).reduce(.null) { $0.union($1) })]
        print("prices: " + order.map { "\($0.0) \($0.1.integral)" }.joined(separator: " · "))
        for ((above, a), (below, b)) in zip(order, order.dropFirst()) { XCTAssertLessThanOrEqual(a.maxY, b.minY + 1, "\(below) starts above the end of \(above)") }
        for (name, f) in order { XCTAssertTrue(screen.contains(f) && f.height > 0, "\(name) is not in the first view: \(f)"); XCTAssertGreaterThanOrEqual(f.minX, 23, name); XCTAssertLessThanOrEqual(f.maxX, screen.width - 23, name) }
        XCTAssertEqual(app.staticTexts["prices"].firstMatch.label, "Join Cursive")
        // The cross stands in the sky at the top right, over the heading's empty corner and clear of every line that is read.
        XCTAssertTrue(out.isHittable, "the way out cannot be tapped"); XCTAssertEqual(out.frame.maxX, screen.width - 24, accuracy: 1); XCTAssertLessThanOrEqual(out.frame.maxY, buys.minY, "the way out is not at the top")
        // Monthly and Yearly are as large as each other, side by side; Lifetime has the whole width.
        XCTAssertEqual(month.minY, year.minY, accuracy: 1, "Monthly and Yearly are not side by side"); XCTAssertLessThan(month.maxX, year.minX, "Monthly and Yearly touch")
        XCTAssertEqual(month.width, year.width, accuracy: 1); XCTAssertEqual(month.height, year.height, accuracy: 1); XCTAssertEqual(life.width, screen.width - 48, accuracy: 1, "Lifetime does not go across the page")
        // As drawn, not only as said: how high the line stands that says each price.
        let prices = zip(["9.99", "49.99", "80"], [month, year, life]).map { price, f in lines(d, f).first { $0.words.contains(price) }?.high ?? 0 }
        XCTAssertGreaterThan(prices.min()!, 0, "a price cannot be read: \(prices)"); XCTAssertGreaterThan(prices[2], 1.5 * max(prices[0], prices[1]), "the largest price is not Lifetime's: \(prices)")
        XCTAssertTrue(app.buttons["plan.lifetime"].firstMatch.isSelected, "Lifetime is not chosen from the start")
        whole(links)
    }

    /// The end of the way in, for whoever has not paid: nothing behind the prices and nothing beside them, whatever a finger
    /// tries. What they show besides, the demo and the small print, leads back to them.
    func testNoWayPastThemOnTheWayIn() {
        let app = Trip.open(Self.unpaid + ["-trybuy", "-step", "3"]), title = app.staticTexts["prices"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 30), "the way in does not come to the prices")
        ProPriceTests.waitForPrices(app); moment(3); fills(app, "on the way in")
        func alone(_ when: String) {
            for id in ["tabBar", "startWorkout", "search", "morning", "nearby", "resultRow", "Plan it", "notNow", "Back", "Close", "Skip"] { XCTAssertFalse(any(id, app).exists, "\(id) is there \(when)") }
            XCTAssertTrue(title.exists && any("actionMain", app).isHittable, "the prices are not there \(when)")
        }
        alone("as they open"); XCTAssertTrue(app.buttons["plan.lifetime"].firstMatch.isSelected, "Lifetime is not chosen from the start")
        // Back from the edge, and down as one puts away a sheet.
        for (from, to) in [(CGVector(dx: 0, dy: 0.25), CGVector(dx: 0.9, dy: 0.25)), (CGVector(dx: 0.3, dy: 0.2), CGVector(dx: 0.3, dy: 0.95))] {
            app.coordinate(withNormalizedOffset: from).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: to)); moment(); alone("after a swipe")
        }
        whole(ProPriceTests.links(app))
        for link in ["seeDemo", "Privacy"] {
            any(link, app).tap(); let close = app.buttons["Close"].firstMatch
            XCTAssertTrue(close.waitForExistence(timeout: 10), "\(link) opens nothing"); XCTAssertTrue(Trip.until(close, "isHittable == true")); close.tap()
            XCTAssertTrue(close.waitForNonExistence(timeout: 5), "\(link) does not close"); moment(); alone("after \(link)")
        }
    }

    /// From inside the app they cover everything just the same, and the cross leads back to the page one came from.
    func testTheCrossLeadsBack() {
        let app = Trip.open(Self.unpaid + ["-screen", "pro"]); leaves(app, for: app.buttons["startWorkout"].firstMatch, "Home")
        let member = Trip.open(Self.unpaid + ["-tab", "You", "-screen", "membership"]), see = member.buttons["See prices"].firstMatch
        XCTAssertTrue(see.waitForExistence(timeout: 30), "the member's page does not lead to the prices"); see.tap(); leaves(member, for: see, "the member's page")
    }
    private func leaves(_ app: XCUIApplication, for page: XCUIElement, _ name: String) {
        let title = app.staticTexts["prices"].firstMatch, cross = app.buttons["notNow"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 30), "no prices over \(name)"); moment(3.5); fills(app, "over \(name)")
        XCTAssertFalse(page.exists && page.isHittable, "\(name) can be touched behind the prices")
        XCTAssertTrue(cross.exists, "no way back to \(name)"); XCTAssertEqual(cross.label, "Not now"); whole([cross]); cross.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5), "the cross does not close the prices"); XCTAssertTrue(Trip.until(page, "isHittable == true"), "the cross does not lead back to \(name)")
    }

    /// Each can be tapped, and is as large as a finger needs.
    private func whole(_ targets: [XCUIElement]) {
        for t in targets { let f = t.frame; XCTAssertTrue(t.isHittable, "\(t.label) cannot be tapped"); XCTAssertGreaterThanOrEqual(min(f.width, f.height), 43.9, "\(t.label) is a target of \(f.size)") }
    }
    /// Their sky goes from edge to edge, under the clock and down to the foot: no sheet, and nothing beside it.
    private func fills(_ app: XCUIApplication, _ name: String) {
        let d = Drawn(app, "prices \(name)", in: self), s = app.windows.firstMatch.frame
        let edges: [(CGFloat, CGFloat, SIMD3<Int>)] = [(100, 2, Self.high), (s.width - 100, 2, Self.high), (2, s.height * 0.75, Self.low), (s.width - 2, s.height * 0.75, Self.low), (100, s.height - 2, Self.low), (s.width - 100, s.height - 2, Self.low)]
        for (x, y, sky) in edges { let c = d.colour(x, y); XCTAssertTrue(Drawn.near(c, sky, 8), "\(name) another page shows at \(Int(x)), \(Int(y)): \(c)") }
    }
    /// The lines in a frame, read off the screen: what each says, and how high it stands in points.
    private func lines(_ d: Drawn, _ r: CGRect) -> [(words: String, high: CGFloat)] {
        guard let part = d.cg.cropping(to: CGRect(x: r.minX * d.k, y: r.minY * d.k, width: r.width * d.k, height: r.height * d.k)) else { return [] }
        let read = VNRecognizeTextRequest(); read.recognitionLevel = .accurate; read.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: part).perform([read])
        return (read.results ?? []).compactMap { o in o.topCandidates(1).first.map { (words: $0.string, high: o.boundingBox.height * r.height) } }
    }
}
