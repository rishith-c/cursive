import StoreKitTest
import Vision
import XCTest

/// The prices are a page of their own and fill the whole screen. Without scrolling: the word, what the money buys,
/// Monthly beside Yearly, Lifetime under them across the page, the button, what will be charged and the links, in that order
/// and clear of each other, and the largest price is Lifetime's. Whoever only glances sees everything there is to know.
/// From inside the app a round cross leads back; on the way in there is none, and no way past them.
@MainActor final class ProTopTests: XCTestCase {
    /// Our own places and a made-up sky, for someone who has not paid.
    private static let unpaid = ["-noaccount", "-osmfixture", "-peaks", "-skyfixture", "good", "-notpro"]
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
        // The cross stands at the top right, over the heading's empty corner and clear of every line that is read.
        XCTAssertTrue(out.isHittable, "the way out cannot be tapped"); XCTAssertEqual(out.frame.maxX, screen.width - 24, accuracy: 1); XCTAssertLessThanOrEqual(out.frame.maxY, buys.minY, "the way out is not at the top")
        // Monthly and Yearly are as large as each other, side by side; Lifetime has the whole width.
        XCTAssertEqual(month.minY, year.minY, accuracy: 1, "Monthly and Yearly are not side by side"); XCTAssertLessThan(month.maxX, year.minX, "Monthly and Yearly touch")
        XCTAssertEqual(month.width, year.width, accuracy: 1); XCTAssertEqual(month.height, year.height, accuracy: 1); XCTAssertEqual(life.width, screen.width - 48, accuracy: 1, "Lifetime does not go across the page")
        // As drawn, not only as said: how high the line stands that says each price, and each name. A name shrinks where the
        // page leaves its plan too little height.
        let read = [month, year, life].map { lines(d, $0) }
        func high(_ words: [String]) -> [CGFloat] { zip(words, read).map { w, all in all.first { $0.words.contains(w) }?.high ?? 0 } }
        let prices = high(["9.99", "49.99", "80"]), names = high(["Monthly", "Yearly", "Lifetime"])
        XCTAssertGreaterThan(prices.min()!, 0, "a price cannot be read: \(prices)"); XCTAssertGreaterThan(prices[2], 1.5 * max(prices[0], prices[1]), "the largest price is not Lifetime's: \(prices)")
        XCTAssertGreaterThan(names[2], 0.9 * max(names[0], names[1]), "Lifetime's name is smaller than the others: \(names)")
        XCTAssertTrue(app.buttons["plan.lifetime"].firstMatch.isSelected, "Lifetime is not chosen from the start")
        whole(links)
    }

    /// The end of the way in, for whoever has not paid: nothing behind the prices and nothing beside them, whatever a finger
    /// tries. What they show besides, the demo, the small print and where a friend's invitation is typed, leads back to them.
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
        whole(ProPriceTests.links(app) + [any("Enter invite code", app)])
        for link in ["seeDemo", "Privacy", "Enter invite code"] {
            any(link, app).tap(); let close = app.buttons["Close"].firstMatch
            XCTAssertTrue(close.waitForExistence(timeout: 10), "\(link) opens nothing"); XCTAssertTrue(Trip.until(close, "isHittable == true")); close.tap()
            XCTAssertTrue(close.waitForNonExistence(timeout: 5), "\(link) does not close"); moment(); alone("after \(link)")
        }
    }

    /// Asked along by a friend, and never paid: who was here before starts on the prices, and types the code there.
    func testACodeOpensTheInvitation() {
        let app = Trip.open(Self.unpaid + ["-trybuy", "-step", "3"]), code = app.buttons["Enter invite code"].firstMatch
        XCTAssertTrue(code.waitForExistence(timeout: 30), "nowhere to type a friend's code"); moment(3); code.tap()
        let field = app.textFields["Link or code"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10)); XCTAssertTrue(app.staticTexts["Join a plan for free"].firstMatch.exists, "they may think it costs something")
        XCTAssertTrue(Trip.until(field, "isHittable == true")); field.tap(); field.typeText("aB3_defghi-1"); app.buttons["Open"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Sign in to reply"].waitForExistence(timeout: 10), "the invitation does not open")
    }

    /// Paid for: that they are in, and one way on. Nothing is sold any more, and no small print is needed.
    func testOnceTheyAreIn() {
        let app = Trip.open(["-noaccount", "-osmfixture", "-peaks", "-skyfixture", "good", "-pro", "-screen", "pro"]), title = app.staticTexts["prices"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 30)); moment(3); picture("in"); XCTAssertEqual(title.label, "You\u{2019}re in.")
        for id in ["seeDemo", "Restore", "Terms", "Privacy", "Enter invite code", "plan.lifetime"] { XCTAssertFalse(any(id, app).exists, "\(id) is there for someone who has paid") }
        whole([any("actionMain", app)])
    }

    /// From inside the app they cover everything just the same, and the cross leads back to the page one came from. Opened by a
    /// tap, not by `-screen pro`: that switch may open them again as Home comes back.
    func testTheCrossLeadsBack() {
        let app = Trip.open(Self.unpaid + ["-tab", "You", "-screen", "membership"]), see = app.buttons["See prices"].firstMatch
        let title = app.staticTexts["prices"].firstMatch, cross = app.buttons["notNow"].firstMatch
        XCTAssertTrue(see.waitForExistence(timeout: 30), "the member's page does not lead to the prices"); see.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 10), "the prices did not open"); moment(3.5); fills(app, "over the member's page")
        XCTAssertFalse(see.exists && see.isHittable, "the member's page can be touched behind the prices")
        XCTAssertTrue(cross.exists, "no way back"); XCTAssertEqual(cross.label, "Not now"); whole([cross]); cross.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5), "the cross does not close the prices"); XCTAssertTrue(Trip.until(see, "isHittable == true"), "the cross does not lead back to the member's page")
    }

    /// Each can be tapped, and is as large as a finger needs.
    private func whole(_ targets: [XCUIElement]) {
        for t in targets { let f = t.frame; XCTAssertTrue(t.isHittable, "\(t.label) cannot be tapped"); XCTAssertGreaterThanOrEqual(min(f.width, f.height), 43.9, "\(t.label) is a target of \(f.size)") }
    }
    /// Their ground goes from edge to edge, under the clock and down to the foot, whatever its colours: along the left side,
    /// where nothing stands, it changes only little by little, and at the other edges it is as there. A sheet would begin with
    /// a step.
    private func fills(_ app: XCUIApplication, _ name: String) {
        let d = Drawn(app, "prices \(name)", in: self), s = app.windows.firstMatch.frame, foot = s.height - 2
        let step = stride(from: CGFloat(3), through: foot, by: 1).first { !Drawn.near(d.colour(12, $0), d.colour(12, $0 - 1), 6) }
        XCTAssertNil(step, "\(name) they do not fill the screen: another ground begins at this height")
        let edges: [(CGFloat, CGFloat)] = [(100, 2), (s.width - 100, 2), (2, s.height * 0.75), (s.width - 2, s.height * 0.75), (100, foot), (s.width - 100, foot)]
        for (x, y) in edges { XCTAssertTrue(Drawn.near(d.colour(x, y), d.colour(12, y), 6), "\(name) another ground shows at \(Int(x)), \(Int(y)): \(d.colour(x, y))") }
    }
    /// The lines in a frame, read off the screen: what each says, and how high it stands in points.
    private func lines(_ d: Drawn, _ r: CGRect) -> [(words: String, high: CGFloat)] {
        guard let part = d.cg.cropping(to: CGRect(x: r.minX * d.k, y: r.minY * d.k, width: r.width * d.k, height: r.height * d.k)) else { return [] }
        let read = VNRecognizeTextRequest(); read.recognitionLevel = .accurate; read.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: part).perform([read])
        return (read.results ?? []).compactMap { o in o.topCandidates(1).first.map { (words: $0.string, high: o.boundingBox.height * r.height) } }
    }
}
