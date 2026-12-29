import XCTest
@testable import Cursive

/// What phone and watch say to each other arrives as it was said, and what one of them does not know yet does no harm.
final class WatchTalkTests: XCTestCase {
    let id = UUID(), now = Date(timeIntervalSince1970: 1_800_000_000)

    func testEverythingArrivesAsItWasSaid() {
        let place = Point(lat: 1.5, lon: 2.5), fix = Fix(time: now, point: place, accuracy: 5, motion: Fix.Motion(speed: 3, course: 90, speedAccuracy: 0.3, courseAccuracy: 5))
        let going = Going(id: id, name: "East Peak", kind: .hike, date: now, place: place, way: [place, place])
        let all: [Talk] = [
            .briefing(Briefing(id: id, kind: .run, name: "Morning run", start: now, units: .miles, autoPause: true, going: going, workout: Workout(kind: .run, aim: .time(600)))),
            .numbers(Numbers(at: now, metres: 1200, moving: 400, climb: 12, pace: 0.33, paused: true, resting: true)),
            .cue(.turn(.left, metres: 60, road: "Oak Street")), .cue(.home), .kept(id),
            .senses(Senses(at: now, heart: 142, heartAt: now, cadence: 170, energy: 88, fixes: [fix])), .inHealth(id), .pause(true, at: now), .finish(at: now),
        ]
        for talk in all { XCTAssertEqual(Talk(talk.data), talk) }
        let shelf = Shelf(member: true, units: .kilometres, autoPause: false, going: going, workouts: [Workout(kind: .ride)])
        XCTAssertEqual(Shelf(shelf.data), shelf)
    }

    /// A newer app on the other side: what is not known here is left out, and nothing else breaks.
    func testUnknownWordsAreHarmless() {
        for words in [#"{"cue":{"_0":{"thunder":{"minutes":5}}}}"#, #"{"dance":{}}"#, #"{"cue":{"title":"Left","body":""}}"#, "", "nonsense"] { XCTAssertNil(Talk(Data(words.utf8)), words) }
        // A watch that does not tell its speed yet.
        XCTAssertNotNil(try? JSONDecoder().decode(Fix.self, from: Data(#"{"time":0,"point":{"lat":1,"lon":2},"accuracy":5}"#.utf8)))
    }

    /// A cue holds no words: each device says it in its own language.
    func testATurnIsSaidByTheOneWhoShowsIt() {
        guard case .cue(.turn(let way, let metres, let road))? = Talk(Talk.cue(.turn(.right, metres: 61, road: "Oak Street")).data) else { return XCTFail("lost") }
        XCTAssertEqual(Turn.words(way, in: Units.miles.height(metres), .miles), "Right in 200 feet"); XCTAssertEqual(road, "Oak Street")
    }

    func testAnOutingFromTheWristIsSmallAndWhole() throws {
        var r = Recorder(start: now, kind: .run)
        for t in 0...3600 { r.heart = 140 + Double(t % 9); r.add(Fix(time: now + Double(t), point: Point(lat: 1, lon: 2).moved(east: Double(t) * 3, north: 0), accuracy: 5)) }
        r.finish(at: now + 3600); r.energy = 640
        let sent = FromWrist(run: Run(id: id, start: now, mode: "run", name: "Morning run", target: nil, r), plan: nil, workout: Workout(kind: .run), inHealth: true)
        let data = sent.data, back = try XCTUnwrap(FromWrist(data))
        XCTAssertLessThan(data.count, 400_000)
        XCTAssertEqual(back.run.metres, 10_800, accuracy: 10); XCTAssertEqual(back.run.energy, 640); XCTAssertEqual(back.run.id, id); XCTAssertTrue(back.inHealth)
        XCTAssertNil(FromWrist(Data("nonsense".utf8)))
    }

    /// Phone and watch say the same zone: the phone's where it knows the resting heart rate, else by the age alone.
    func testZonesOfTheHeart() {
        XCTAssertEqual(HeartZones(age: 30)?.starts, [94, 112, 131, 150, 168])
        XCTAssertEqual(HeartZones(age: 30, resting: 60)?.starts, [124, 136, 149, 162, 174])
        XCTAssertNil(HeartZones(age: nil)); XCTAssertNil(HeartZones(age: 3)); XCTAssertNil(HeartZones([100])); XCTAssertNil(HeartZones(nil as [Double]?))
        let z = HeartZones([124, 136, 149, 162, 174])
        XCTAssertNil(z?.zone(123)); XCTAssertEqual(z?.zone(124), 1); XCTAssertEqual(z?.zone(161), 3); XCTAssertEqual(z?.zone(200), 5)
        // A watch that was stocked before the zones were known.
        let old = try? JSONDecoder().decode(Shelf.self, from: JSONEncoder().encode(Shelf(member: true)))
        XCTAssertEqual(old?.member, true); XCTAssertNil(old?.zones)
    }
}
