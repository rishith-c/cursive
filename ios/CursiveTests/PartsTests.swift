import XCTest
@testable import Cursive

/// Small parts that every page uses.
final class PartsTests: XCTestCase {
    /// "No goal" is long in Tamil: it takes the room it needs, and the others share the rest.
    func testNoWordInARowIsCut() {
        XCTAssertEqual(Shares.widths([60, 70, 50], in: 300), [100, 100, 100], "equal parts where all fit")
        let widths = Shares.widths([140, 70, 50], in: 300)
        XCTAssertEqual(widths.reduce(0, +), 300, accuracy: 0.01)
        for (width, need) in zip(widths, [140.0, 70, 50]) { XCTAssertGreaterThanOrEqual(width, need) }
        XCTAssertEqual(Shares.widths([], in: 300), [])
    }

    /// The way to a place and the walk there stand on one page: a mile is written the same in both.
    @MainActor func testADistanceIsWrittenOneWay() {
        let before = Tongue.code; defer { Tongue.use(before) }
        for code in Tongue.all {
            Tongue.use(code)
            func unit(_ text: String) -> String { String(text.unicodeScalars.filter { !CharacterSet.decimalDigits.contains($0) && !CharacterSet.whitespaces.contains($0) && !".,٫".unicodeScalars.contains($0) }) }
            XCTAssertEqual(unit(Say.distance(9_000)), unit(Gem.distance(9_000)), code)
        }
        Tongue.use("en")
        XCTAssertEqual(Say.distance(2_350), "1.46 mi"); XCTAssertEqual(Say.height(784), "2,572 ft"); XCTAssertEqual(Say.near(61), "200 ft")
    }

    /// Between two words, and between a day and its time, every language has its own sign.
    @MainActor func testTheSignsBetweenWords() {
        let before = Tongue.code; defer { Tongue.use(before) }
        let one = Date(timeIntervalSince1970: 1_798_990_200), zone = TimeZone(identifier: "America/Los_Angeles")!
        for (code, comma, time) in [("en", ", ", ", "), ("de", ", ", ", "), ("ar", "، ", "، "), ("ur", "، ", "، "), ("ja", "、", " "), ("zh-Hans", "、", " "), ("zh-HK", "、", " "), ("ko", ", ", " "), ("th", ", ", " ")] {
            Tongue.use(code)
            XCTAssertEqual(Tongue.comma, comma, code); XCTAssertEqual(Tongue.beforeTime, time, code)
            let said = BestMornings.brief(one, now: one, zone: zone)
            XCTAssertTrue(said.hasPrefix(BestMornings.weekday(one, now: one, zone: zone) + time), "\(code): \(said)")
        }
    }

    /// In Tromsø the sun of June stays up: its low light begins late in the evening and lasts until the day ends, and no
    /// morning is made up. In San Francisco it is two short whiles.
    func testLowLightWhereTheSunNeverSets() throws {
        var north = Calendar(identifier: .gregorian); north.timeZone = TimeZone(identifier: "Europe/Oslo")!
        let day = north.date(from: DateComponents(year: 2027, month: 6, day: 21, hour: 12))!, light = Sun.golden(on: day, lat: 69.65, lon: 18.96, calendar: north)
        XCTAssertNil(light.morning)
        let evening = try XCTUnwrap(light.evening)
        XCTAssertEqual(evening.upperBound, north.startOfDay(for: day) + 86_400)
        XCTAssertGreaterThan(evening.lowerBound, north.startOfDay(for: day) + 20 * 3600)
        var west = Calendar(identifier: .gregorian); west.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let noon = west.date(from: DateComponents(year: 2027, month: 6, day: 21, hour: 12))!, short = Sun.golden(on: noon, lat: 37.77, lon: -122.42, calendar: west)
        for part in [try XCTUnwrap(short.morning), try XCTUnwrap(short.evening)] {
            XCTAssertTrue((40 * 60...80 * 60).contains(part.upperBound.timeIntervalSince(part.lowerBound)), "\(part)")
        }
    }
}
