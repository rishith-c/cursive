import XCTest
@testable import Cursive

/// Audit finding 1: results, place, sky and ticket gave one place two opposite verdicts, one for an hour already
/// gone. Now one verdict per place and hour, from the same function and the same relief, and never a past hour.
final class OneVerdictTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func hour(_ h: Double, low: Double, mid: Double = 0.05, high: Double = 0.1) -> SkyHour {
        SkyHour(date: now + h * 3600, low: low, mid: mid, high: high, rain: 0, wind: 3, daylight: true)
    }

    func testThePastIsNeverTheAnswer() {
        // Seven hours ago was perfect; the best hour still ahead is only fair.
        let hours = [hour(-7, low: 0.95), hour(5, low: 0.65, mid: 0.25, high: 0.3)]
        let call = Sky.aboveClouds(hours, relief: 1_100, now: now)
        XCTAssertEqual(call.hour, now + 5 * 3600)
        XCTAssertEqual(call.chance, .fair)
        XCTAssertGreaterThan(call.hour!, now)
        XCTAssertEqual(Sky.aboveClouds([hour(-7, low: 0.95)], relief: 1_100, now: now).chance, .poor, "only a past hour fits")
    }

    func testEveryScreenGetsTheSameVerdict() {
        // Nine in the morning, and eight and noon of the next day: by day there.
        let hours = [hour(9, low: 0.95), hour(32, low: 0.65, mid: 0.25, high: 0.3), hour(36, low: 0.1)]
        // The summit is 784 m high but only 620 m above where you start: the call's relief is what everyone uses.
        let call = Sky.aboveClouds(hours, relief: 620, now: now)
        XCTAssertEqual(call.relief, 620)
        let gem = Gem(candidate: Candidate(id: "p", name: "East Peak", kind: .peak, metres: 25_000, latitude: 37.929, longitude: -122.578, ele: 784))
        for h in hours {
            // The sky screen's verdict for the hour, with the relief it now takes from the call.
            let sky = SkyMoment.at(h.date, lat: 37.929, lon: -122.578, hours: hours, relief: call.relief).verdict
            // The ticket's, for a plan made for that hour.
            let plan = PlanMath.make(place: gem, wish: Wish(), moment: h.date, momentName: "", legs: Legs(), sky: call, hours: hours)
            XCTAssertEqual(plan.chance, sky, "ticket and sky screen disagree at \(h.date)")
            if h.date == call.hour { XCTAssertEqual(plan.chance, call.chance, "results and ticket disagree at the answer's hour") }
        }
    }
}
