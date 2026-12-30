import CoreLocation
import SwiftData
import XCTest
@testable import Cursive

extension String {
    /// Without what the region of the phone alone decides: "8,4" for "8.4", "7:22" for "7:22 AM", a comma before "and".
    var anywhere: String {
        replacing(/(\d)[.,'’\u{202F}\u{00A0}](?=\d)/) { "\($0.1)." }.replacing(/\s?AM\b/, with: "").replacing(", and ", with: " and ")
    }
}

/// Miles or kilometres, Fahrenheit or Celsius: what each choice means in each region, the texts, and that all of them change
/// at once, also those of an outing under way.
@MainActor final class MeasuresTests: XCTestCase {
    private var before = Measuring.Choice(), tongue = "en"
    override func setUp() async throws { before = Measuring.choice; tongue = Tongue.code; Tongue.use("en") }
    override func tearDown() async throws { Measuring.choose(distance: before.distance); Measuring.choose(temperature: before.temperature); Tongue.use(tongue) }
    private func region(_ id: String) -> Locale.MeasurementSystem { Locale(identifier: id).measurementSystem }

    // MARK: The choice

    /// Nothing chosen: as the phone's region has it. Britain goes by miles, measures heights in metres and has Celsius.
    func testAutomaticIsWhatTheRegionSays() {
        let c = Measuring.Choice()
        for (id, units, heights, warm) in [("en_US", Units.miles, Units.miles, true), ("en_GB", .miles, .kilometres, false), ("de_DE", .kilometres, .kilometres, false)] {
            let system = c.system(in: region(id))
            XCTAssertEqual(Measuring.units(system), units, id); XCTAssertEqual(Measuring.heights(system), heights, id); XCTAssertEqual(c.fahrenheit(on: Locale(identifier: id)), warm, id)
        }
    }
    /// Not every land that measures in metres reads its weather in Celsius: Puerto Rico and the Bahamas do not.
    func testTheTemperatureIsTheOneOfThePhonesWeather() {
        for (id, warm) in [("es_PR", true), ("en_BS", true), ("en_CA", false), ("fr_FR", false), ("ja_JP", false)] {
            XCTAssertEqual(Measuring.Choice().fahrenheit(on: Locale(identifier: id)), warm, id)
        }
        Measuring.choose(temperature: .automatic)
        let own = Measurement(value: 20, unit: UnitTemperature.celsius).formatted(.measurement(width: .narrow, usage: .weather).locale(.current))
        XCTAssertEqual(Trail.degrees(20).filter(\.isNumber), own.filter(\.isNumber), "as iOS itself writes it on this phone")
    }
    func testEachChoiceCountsInEachRegion() {
        for id in ["en_US", "en_GB", "de_DE", "ja_JP"] {
            let r = region(id)
            XCTAssertEqual(Measuring.units(Measuring.Choice(distance: .miles).system(in: r)), .miles, id)
            XCTAssertEqual(Measuring.units(Measuring.Choice(distance: .kilometers).system(in: r)), .kilometres, id)
            XCTAssertEqual(Measuring.heights(Measuring.Choice(distance: .kilometers).system(in: r)), .kilometres, id)
            XCTAssertTrue(Measuring.Choice(temperature: .fahrenheit).fahrenheit(on: Locale(identifier: id)), id); XCTAssertFalse(Measuring.Choice(temperature: .celsius).fahrenheit(on: Locale(identifier: id)), id)
        }
        XCTAssertEqual(Measuring.heights(Measuring.Choice(distance: .miles).system(in: region("de_DE"))), .miles, "miles come with feet")
        XCTAssertEqual(Measuring.heights(Measuring.Choice(distance: .miles).system(in: region("en_GB"))), .kilometres, "but not in Britain")
        // One does not change the other: miles and Celsius go together.
        XCTAssertFalse(Measuring.Choice(distance: .miles, temperature: .celsius).fahrenheit(on: Locale(identifier: "en_US")))
    }
    func testTheChoiceIsKept() throws {
        let name = "measures-test", store = try XCTUnwrap(UserDefaults(suiteName: name)); defer { store.removePersistentDomain(forName: name) }
        XCTAssertEqual(Measuring.read(store), Measuring.Choice())
        store.set("kilometers", forKey: "unitsDistance"); store.set("fahrenheit", forKey: "unitsTemperature")
        XCTAssertEqual(Measuring.read(store), Measuring.Choice(distance: .kilometers, temperature: .fahrenheit))
        store.set("leagues", forKey: "unitsDistance"); XCTAssertEqual(Measuring.read(store).distance, .automatic, "an unknown word")
        Measuring.choose(distance: .kilometers); Measuring.choose(temperature: .celsius)
        XCTAssertEqual(Measuring.read(.standard), Measuring.choice)
    }

    // MARK: The texts

    /// The app runs on: the same calls say the other unit.
    func testTheTextsChangeWhileTheAppRuns() {
        let rain = SkyHour(date: .now, low: 0, mid: 0, high: 0, rain: 0.4, wind: 5, daylight: true)
        func said() -> [String] {
            [Gem.distance(20_900), Say.distance(2_350), Say.height(784), Sky.height(1_000), Say.near(61), Trail.speed(10), PlanMath.weather(rain),
             Trail.degrees(20), Trail.degrees(-5), Say.pace(0.36), "\(Say.speed(0.12)) \(Say.speedUnit)", Measuring.words].map(\.anywhere)
        }
        Measuring.choose(distance: .miles); Measuring.choose(temperature: .fahrenheit)
        // Where miles come with metres of height the two heights are metres.
        let feet = Measuring.region != .uk
        XCTAssertEqual(said(), ["13 mi", "1.46 mi", feet ? "2,572 ft" : "784 m", feet ? "3,281 ft" : "1,000 m", "200 ft", "22 mph", "Rain 40%, wind 11 mph", "68°", "23°", "9:39 /mi", "18.6 mph", "Miles, °F"].map(\.anywhere))
        Measuring.choose(distance: .kilometers)
        XCTAssertEqual(said(), ["21 km", "2.35 km", "784 m", "1,000 m", "60 m", "36 km/h", "Rain 40%, wind 18 km/h", "68°", "23°", "6:00 /km", "30.0 km/h", "Kilometers, °F"].map(\.anywhere))
        Measuring.choose(temperature: .celsius)
        XCTAssertEqual(said().suffix(5), ["20°", "-5°", "6:00 /km", "30.0 km/h", "Kilometers, °C"])
    }
    func testSplitsFollow() {
        let run = Fake.run(metres: 3_300, seconds: 1_188)
        Measuring.choose(distance: .miles)
        XCTAssertEqual(run.splits(Say.units.metres).count, 3); XCTAssertEqual(Say.split(0, run.splits(Say.units.metres)[0]), "Mile 1")
        XCTAssertEqual(Say.split(2, run.splits(Say.units.metres)[2]).anywhere, "Last 0.05 mi")
        Measuring.choose(distance: .kilometers)
        let splits = run.splits(Say.units.metres)
        XCTAssertEqual(splits.count, 4); XCTAssertEqual(Say.split(0, splits[0]), tr("Kilometre \(1)")); XCTAssertEqual(Say.split(3, splits[3]).anywhere, "Last 0.30 km")
        XCTAssertEqual(splits[0].seconds, 360)
    }
    /// Dates and numbers stay as they were: only the units of the locale are others.
    func testTheClockStaysAsItWas() {
        let time = Date(timeIntervalSince1970: 1_800_000_000)
        func said() -> [String] { [Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Tongue.locale).format(time), FloatingPointFormatStyle<Double>(locale: Tongue.locale).format(1_234.5), "\(Tongue.locale.firstDayOfWeek)"] }
        Measuring.choose(distance: .automatic)
        let own = said()
        for d in [Measuring.Distance.miles, .kilometers] {
            Measuring.choose(distance: d)
            XCTAssertEqual(Tongue.locale.measurementSystem, Measuring.system); XCTAssertEqual(said(), own)
        }
        Tongue.use("de")
        XCTAssertEqual(Tongue.locale.measurementSystem, .metric, "another language keeps the choice")
        Measuring.choose(distance: .miles); XCTAssertNotEqual(Tongue.locale.measurementSystem, .metric)
    }
    /// What draws a page: whoever read a unit is told that it changed.
    func testWhoReadItIsTold() {
        Measuring.choose(distance: .miles); Measuring.choose(temperature: .celsius)
        let distance = expectation(description: "a distance"), warmth = expectation(description: "a temperature")
        withObservationTracking { _ = Gem.distance(5_000) } onChange: { distance.fulfill() }
        Measuring.choose(distance: .kilometers); wait(for: [distance], timeout: 1)
        withObservationTracking { _ = Trail.degrees(12) } onChange: { warmth.fulfill() }
        Measuring.choose(temperature: .fahrenheit); wait(for: [warmth], timeout: 1)
    }

    // MARK: An outing under way

    /// Two miles are behind; from then on kilometres are told: the fourth comes next, with its own time.
    func testTheNextWholeOneIsToldAfterAChange() throws {
        var coach = Coach(Workout(kind: .run, aim: .open), units: .miles), heard: [Cue] = []
        func go(_ seconds: ClosedRange<Int>) { for s in seconds { heard += coach.update(seconds: Double(s), metres: Double(s) * 3) } }
        go(0...1_180); XCTAssertEqual(heard.count, 2)
        coach.count(in: .kilometres) { $0 / 3 }
        heard = []; go(1_181...1_400)
        guard heard.count == 1, case .unit(let n, let took, let total) = heard[0] else { return XCTFail("\(heard)") }
        XCTAssertEqual(n, 4); XCTAssertEqual(took, 1_000 / 3, accuracy: 0.5); XCTAssertEqual(total, 4_000 / 3, accuracy: 0.5)
        // Back again on the way: the third mile, not the first.
        coach.count(in: .miles) { $0 / 3 }
        heard = []; go(1_401...1_700)
        guard heard.count == 1, case .unit(let m, let mile, _) = heard[0] else { return XCTFail("\(heard)") }
        XCTAssertEqual(m, 3); XCTAssertEqual(mile, 1_609.344 / 3, accuracy: 0.5)
    }
    func testTheOutingUnderWayAndItsCardChange() async throws {
        Measuring.choose(distance: .miles)
        let folder = Fake.folder(), card = LockScreen()
        let t = Tracker(ModelContext(try .cursive(at: folder.appending(path: "cursive.store"))), file: folder.appending(path: "outing"), asking: FakeAsking(), health: FakeHealth())
        await t.start(Fake.plan(walk: 1000))
        let live = try XCTUnwrap(t.live)
        var time = live.start
        for m in stride(from: -1000.0, through: -200, by: 10) { time += 7; live.take([CLLocation(Fake.top.moved(east: 0, north: m), at: time)]) }
        live.tick(at: time)
        XCTAssertEqual(card.state(live, sure: false).unit, "mi"); XCTAssertEqual(live.value(.distance).0, Units.miles.distance(live.distance))
        Measuring.choose(distance: .kilometers)
        XCTAssertEqual(live.units, .kilometres); XCTAssertEqual(card.state(live, sure: false).unit, "km")
        XCTAssertEqual(card.state(live, sure: false).distance, Units.kilometres.distance(live.distance)); XCTAssertEqual(live.value(.distance).0, Units.kilometres.distance(live.distance))
        t.finish()
    }
}
