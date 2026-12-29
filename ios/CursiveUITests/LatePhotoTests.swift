import XCTest

/// A25 option 2: a late photo shows its small softened copy first, then the sharp one. Until either is there the card is a
/// morning's sky, never grey, beige or a flat colour. `-photo` holds the photos back; they still come from Wikimedia, so
/// without a network the sharp one is not asked for.
@MainActor final class LatePhotoTests: XCTestCase {
    /// The upper part of the first card under Nearby, above its words. `spread`: the brightest less the darkest of a 6 by 6
    /// grid (a flat fill has none). `detail`: the usual step between neighbouring points (a small copy has little).
    /// `varies`: how much it changes from left to right (a photo does, a sky does not).
    private func look(_ app: XCUIApplication, _ name: String) -> (spread: Double, detail: Double, varies: Double) {
        let f = app.buttons["nearby"].firstMatch.frame, d = Drawn(app, name, in: self)
        let r = CGRect(x: f.minX + 24, y: f.minY + 16, width: f.width - 48, height: f.height * 0.45), px = 1 / d.k
        var means: [Double] = [], steps = 0.0, n = 0.0
        for gy in 0..<6 { for gx in 0..<6 {
            var sum = 0.0, m = 0.0
            for y in stride(from: r.minY + CGFloat(gy) * r.height / 6, to: r.minY + CGFloat(gy + 1) * r.height / 6, by: 2 * px) {
                for x in stride(from: r.minX + CGFloat(gx) * r.width / 6, to: r.minX + CGFloat(gx + 1) * r.width / 6, by: 2 * px) {
                    let v = d.light(x, y); sum += v; m += 1; steps += abs(v - d.light(x + px, y)) + abs(v - d.light(x, y + px)); n += 2
                }
            }
            means.append(sum / max(1, m))
        } }
        return (means.max()! - means.min()!, steps / max(1, n), d.varies(r))
    }
    /// True once the card is this sharp.
    private func sharpens(_ app: XCUIApplication, past detail: Double, within: Double) -> Bool {
        let end = Date.now + within
        while Date.now < end { if look(app, "waiting").detail > detail { return true }; moment() }
        return false
    }

    private func run(_ mode: String) throws {
        let app = XCUIApplication(); app.launchArguments = FloatingBarTests.home + ["-fresh", "-photo", mode]; app.launch()
        let card = app.buttons["nearby"].firstMatch, bar = app.buttons["Home"].firstMatch
        XCTAssertTrue(app.buttons["morning"].firstMatch.waitForExistence(timeout: 30), "no Home")
        // In steps shorter than a card, so the first one is not passed.
        for _ in 0..<8 where !card.exists || card.frame.maxY > bar.frame.minY {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.7))
            from.press(forDuration: 0.01, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -260)), withVelocity: .fast, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(card.exists, "no card")
        var soft = look(app, "\(mode), first")
        XCTAssertGreaterThan(soft.spread, 6, "\(mode): the waiting card is a flat fill")
        // The small copy comes 3 s after it was asked for.
        for _ in 0..<5 where soft.varies < 4 { moment(); soft = look(app, "\(mode), small") }
        try XCTSkipIf(soft.varies < 4, "no network: no copy of the photo came")
        if mode == "slow" { XCTAssertTrue(sharpens(app, past: soft.detail * 1.5, within: 15), "the sharp photo did not come in") }
        else {
            XCTAssertFalse(sharpens(app, past: soft.detail * 1.5 + 0.5, within: 6), "something sharp came")
            XCTAssertGreaterThan(look(app, "\(mode), later").spread, 6, "the small copy was not kept")
        }
    }

    func testSlowNetwork() throws { try run("slow") }
    func testPhotoNeverArrives() throws { try run("never") }
}
