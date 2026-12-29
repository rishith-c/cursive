import XCTest
@testable import Cursive

/// The demo's morning: the hours are the sun's own, every word fits its hour, and it can be stopped, stepped and drawn
/// along without anything jumping.
@MainActor final class DemoTests: XCTestCase {
    private func said(_ t: Double) -> String { let i = DemoDay.moment(at: t), w = DemoDay.walked(at: t); return "\(DemoDay.clock(i, walked: w)) \(DemoDay.sentence(i, walked: w))".replacingOccurrences(of: "\u{202f}", with: " ") }

    /// Made up are the friend and the forecast. The sunrise is not.
    func testTheSunRisesWhenItSays() throws {
        var mountains = Calendar(identifier: .gregorian); mountains.timeZone = DemoDay.zone
        let rise = try XCTUnwrap(Sun.crossings(-0.833, on: DemoDay.sunrise, lat: Mountain.first.lat, lon: Mountain.first.lon, calendar: mountains).rise)
        XCTAssertEqual(rise.timeIntervalSince(DemoDay.sunrise), 0, accuracy: 60)
    }

    func testWhatIsSaidAndWhen() throws {
        try XCTSkipUnless(Say.units == .miles, "the words here are in miles")
        XCTAssertEqual(said(0), "7:00 PM Sunrise looks good. Leave by 5:10 AM.")
        XCTAssertEqual(said(4), "7:06 PM Maya’s in. “I’ll bring coffee.”")
        XCTAssertEqual(said(7), "5:10 AM Time to leave. Feels like 46°.")
        XCTAssertEqual(said(10), "6:59 AM 0.4 mi to the lookout.")
        XCTAssertEqual(said(13.1), "7:05 AM 0.2 mi to the lookout.")
        XCTAssertEqual(said(14.9), "7:10 AM 0.1 mi to the lookout.")
        XCTAssertEqual(said(15), "7:11 AM At the lookout.")
        XCTAssertEqual(said(DemoDay.ends), "7:21 AM You beat sunrise by 10 minutes.")
        // Ten minutes from the lookout to the sun, as it says.
        XCTAssertEqual(DemoDay.pose(at: 15.9).minute, -10); XCTAssertEqual(DemoDay.pose(at: DemoDay.ends).minute, 0)
        for s in DemoDay.sentences { XCTAssertLessThanOrEqual(s.split(separator: " ").count, 8, s) }
    }

    /// The land never jumps from one picture to the next, and the walk's line is whole while the point goes along it.
    func testNothingJumps() {
        var last = DemoDay.pose(at: 0)
        for t in stride(from: 0.0, through: DemoDay.ends, by: 1 / 60.0) {
            let p = DemoDay.pose(at: t)
            XCTAssertLessThan(abs(p.cloud - last.cloud), 0.012, "\(t)"); XCTAssertLessThan(abs(p.turn - last.turn), 0.012, "\(t)")
            if DemoDay.walk.contains(t) { XCTAssertEqual(DemoDay.part(at: t), 0...1) }
            last = p
        }
        XCTAssertNil(DemoDay.part(at: 9)); XCTAssertNil(DemoDay.part(at: 17))
        for i in 0...100 { XCTAssertTrue((0...1).contains(DemoDay.height(Double(i) / 100))) }
    }

    private func run(_ p: DemoPlayer, _ seconds: Double) { for _ in 0..<Int(seconds * 60) { p.tick(1 / 60.0) } }

    func testItPlaysToItsEnd() {
        let p = DemoPlayer(); p.open(lift: 0); XCTAssertFalse(p.begun)
        p.begin(paused: false); defer { p.stop() }
        run(p, 5); XCTAssertEqual(p.moment, 1); XCTAssertFalse(p.ended)
        run(p, 15.1); XCTAssertTrue(p.ended); XCTAssertEqual(p.moment, 4); XCTAssertFalse(p.covering, "there is no morning of their own to open on")
        p.replay(); XCTAssertFalse(p.ended); XCTAssertEqual(p.moment, 0); run(p, 1); XCTAssertEqual(p.pose, DemoDay.moments[0].pose)
    }

    /// With a morning of their own under it, the cloud closes before it is over.
    func testItEndsUnderTheCloud() {
        let p = DemoPlayer(); p.own = true; p.open(lift: nil); XCTAssertEqual(p.pose.cloud, 1.3)
        p.begin(paused: false); defer { p.stop() }
        run(p, 1); XCTAssertEqual(p.pose.cloud, 0.6, accuracy: 0.001)
        run(p, 19.1); XCTAssertTrue(p.covering); XCTAssertFalse(p.over)
        run(p, 0.5); XCTAssertTrue(p.over); XCTAssertEqual(p.pose.cloud, 1.3)
    }

    func testPausedNothingMoves() {
        let p = DemoPlayer(); p.open(lift: 0); p.begin(paused: false); defer { p.stop() }
        run(p, 7); p.pause()
        let pose = p.pose, drift = p.drift, words = p.sentence
        run(p, 3); XCTAssertEqual(p.pose, pose); XCTAssertEqual(p.drift, drift); XCTAssertEqual(p.sentence, words)
        // Stepped while it stands: seen as it comes to rest, and it stays there.
        p.next(); run(p, 2); XCTAssertEqual(p.moment, 3); XCTAssertEqual(p.pose, DemoDay.moments[3].pose); XCTAssertEqual(p.walked, 0)
        p.next(); run(p, 1); XCTAssertTrue(p.ended); XCTAssertEqual(p.pose, DemoDay.moments[4].pose)
        p.previous(); XCTAssertEqual(p.moment, 3); XCTAssertFalse(p.ended)
        p.resume(); run(p, 0.5); XCTAssertNotEqual(p.drift, drift)
    }

    /// The walk by hand: the hour, the distance and the light go with the finger, time waits, and it goes on from there.
    func testTheWalkByHand() throws {
        try XCTSkipUnless(Say.units == .miles, "the words here are in miles")
        let p = DemoPlayer(); p.open(lift: 0); p.begin(paused: false); defer { p.stop() }
        p.walk(to: 0.5); XCTAssertEqual(p.walked, 0, "there is no walk yet")
        for _ in 0..<3 { p.next() }
        p.walk(to: 0.75); run(p, 2)
        XCTAssertEqual(p.walked, 0.75, accuracy: 0.001); XCTAssertEqual(p.sentence, "0.1 mi to the lookout."); XCTAssertEqual(p.pose.minute, -13, accuracy: 0.01)
        p.drop(); run(p, 0.5); XCTAssertGreaterThan(p.walked, 0.8)
        p.walk(to: 0); XCTAssertEqual(p.walked, 0); p.drop()
    }

    /// Reduce Motion: five still pictures. Only the light changes, and the point stays where it is put.
    func testReduceMotion() {
        let p = DemoPlayer(); p.still = true; p.open(lift: nil); p.begin(paused: false); defer { p.stop() }
        let turn = p.pose.turn, cloud = p.pose.cloud, drift = p.drift
        for _ in 0..<21 * 60 { p.tick(1 / 60.0); XCTAssertEqual(p.pose.turn, turn); XCTAssertEqual(p.pose.cloud, cloud); XCTAssertEqual(p.drift, drift); XCTAssertEqual(p.walked, 0) }
        XCTAssertTrue(p.ended); XCTAssertEqual(p.pose.minute, 0)
        p.previous(); p.walk(to: 0.5); XCTAssertEqual(p.walked, 0.5); p.drop(); p.tick(1 / 60.0); XCTAssertEqual(p.walked, 0.5)
    }
}
