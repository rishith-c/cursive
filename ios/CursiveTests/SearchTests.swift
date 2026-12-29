import CoreLocation
import XCTest
@testable import Cursive

/// Looking a place up by name, and what a sentence says about where to look.
final class SearchTests: XCTestCase {
    private func ours(_ name: String, _ place: String = "CA", km: Double = 30, score: Double = 1, kind: Kind = .peak) -> PlaceSearch.Hit {
        let gem = Gem(candidate: Candidate(id: "osm:\(name)\(place)", name: name, kind: kind, metres: km * 1_000, latitude: 37, longitude: -122))
        return .init(what: .ours(gem), name: name, place: place, score: score, id: gem.id)
    }
    private func maps(_ name: String, _ place: String) -> PlaceSearch.Hit { .init(what: .maps, name: name, place: place, id: "maps \(name)|\(place)") }
    private func town(_ name: String, _ land: String) -> PlaceSearch.Hit { .init(what: .town(.init(name: name, land: land)), name: name, place: land, id: "town \(name)\(land)") }

    func testHowWellANameFits() {
        XCTAssertEqual(PlaceSearch.fit("mission peak", "Mission Peak"), 3)
        XCTAssertEqual(PlaceSearch.fit("mt diablo", "Mount Diablo"), 3, "a map writes it out")
        XCTAssertEqual(PlaceSearch.fit("são jorge", "Sao Jorge"), 3, "accents are often left out")
        XCTAssertEqual(PlaceSearch.fit("malibu", "Malibu, CA"), 3)
        XCTAssertEqual(PlaceSearch.fit("miss", "Mission Peak"), 2)
        XCTAssertEqual(PlaceSearch.fit("peak mis", "Mission Peak"), 1)
        XCTAssertEqual(PlaceSearch.fit("dome", "Kingdome Park"), 0, "a word is not looked for inside another")
        XCTAssertEqual(PlaceSearch.fit("", "Mission Peak"), 0)
        XCTAssertEqual(PlaceSearch.whole("mt fuji"), "mount fuji")
        XCTAssertEqual(PlaceSearch.whole("mt"), "mt", "it may become another word")
    }

    func testTheListIsInOrder() {
        let names = { (h: [PlaceSearch.Hit]) in h.map(\.name) }
        XCTAssertEqual(names(PlaceSearch.merged("mission", ours: [ours("Mission Creek"), ours("Mission")], maps: [maps("Mission Dolores Park", "San Francisco, CA")], towns: [])),
                       ["Mission", "Mission Creek", "Mission Dolores Park"])
        XCTAssertEqual(names(PlaceSearch.merged("lisb", ours: [], maps: [maps("Lisbon Castle", "Lisbon, Portugal")], towns: [town("Lisbon", "Portugal")])), ["Lisbon", "Lisbon Castle"], "a town half typed is meant")
        XCTAssertEqual(names(PlaceSearch.merged("mt fuji", ours: [ours("Mount Fuji", "WI", km: 2_600)], maps: [maps("Mount Fuji", "Shizuoka, Japan")], towns: [])).count, 2)
        if case .maps = PlaceSearch.merged("mt fuji", ours: [ours("Mount Fuji", "WI", km: 2_600)], maps: [maps("Mount Fuji", "Shizuoka, Japan")], towns: [])[0].what {} else { XCTFail("the hill in Wisconsin is not meant") }
    }

    func testNoPlaceTwice() {
        let once = PlaceSearch.merged("half dome", ours: [ours("Half Dome")], maps: [maps("Half Dome", "Yosemite Valley, CA")], towns: [])
        XCTAssertEqual(once.count, 1); XCTAssertEqual(once[0].id, "osm:Half DomeCA", "ours knows more about it")
        XCTAssertEqual(PlaceSearch.merged("half dome", ours: [ours("Half Dome"), ours("Half Dome", "SD")], maps: [], towns: []).count, 2, "two mountains of one name")
    }

    func testASlipIsForgivenAndNonsenseIsNot() {
        XCTAssertEqual(PlaceSearch.merged("yosemity falls", ours: [ours("Yosemite Falls", score: 0.74)], maps: [], towns: []).count, 1)
        XCTAssertEqual(PlaceSearch.merged("blue bottle", ours: [ours("Blue Butte", score: 0.69)], maps: [], towns: []).count, 0)
    }

    /// As friends read a home town: the town and one word more.
    @MainActor func testATownIsShort() {
        let us = Locale.current.localizedString(forRegionCode: "US") ?? "United States"
        for (name, land, short) in [("San Jose, CA", us, "San Jose, CA"), ("San Juan", "PR, \(us)", "San Juan, PR"), ("Paris", "France", "Paris, France"),
                                    ("Cabo San Lucas", "B.C.S., Mexico", "Cabo San Lucas, Mexico"), ("Singapore", "", "Singapore")] {
            XCTAssertEqual(Towns.Town(name: name, land: land).short, short)
        }
    }
    func testWhereItIsIsShort() {
        XCTAssertEqual(PlaceSearch.brief("500 Hampton Rd, Piedmont, CA 94611, United States", home: ["United States"]), "Piedmont, CA")
        XCTAssertEqual(PlaceSearch.brief("Shizuoka, Japan", home: ["United States"]), "Shizuoka, Japan")
        XCTAssertEqual(PlaceSearch.brief("Portugal", home: []), "Portugal")
        XCTAssertEqual(PlaceSearch.brief("", home: []), "")
    }

    func testWhatANameSaysItIs() {
        for (name, kind) in [("Mount Fuji", Kind.peak), ("Lake Tahoe", .lake), ("Lisbon Cathedral", .historicSite), ("Praia da Marinha", .beach), ("Golden Gate Bridge", .bridge), ("Mission Peak Regional Preserve", .park),
                             ("Yosemite National Park", .nationalPark), ("Upper Yosemite Fall", .waterfall), ("Zugspitze", .peak), ("Bodensee", .lake), ("Lago di Como", .lake), ("富士山", .peak), ("Phare de la Vieille", .lighthouse)] {
            XCTAssertEqual(Kind(named: name), kind, name)
        }
        for name in ["Half Dome Village", "Beach Street", "Lisbon", "Kingdome"] { XCTAssertNil(Kind(named: name), name) }
    }

    /// This is for going out, not for eating or errands.
    func testFirmsStayOut() {
        for name in ["Mt Fuji Hibachi & Sushi Lounge", "Peak Fitness Studio", "Alpine Tours GmbH", "Lake View Hotel", "Coffee Bar"] { XCTAssertFalse(Abroad.outdoors(name), name) }
        for name in ["Mount Fuji", "Barney Falls", "Lands End", "Lake Merritt"] { XCTAssertTrue(Abroad.outdoors(name), name) }
        XCTAssertFalse(Abroad.says("Beach"), "a kind alone is no name"); XCTAssertTrue(Abroad.says("Baker Beach"))
    }

    func testWhereASentenceLooks() {
        for (typed, near, said) in [("quiet lake near tahoe", "tahoe", true), ("sunset spots around Big Sur this weekend", "Big Sur", true), ("castle in portugal", "portugal", false), ("waterfalls yosemite", "yosemite", false),
                                    ("a hike in the morning near Point Reyes with friends", "Point Reyes", true)] {
            let w = Wish.template(typed)
            XCTAssertEqual(w.near, near, typed); XCTAssertEqual(w.said, said, typed)
        }
        for typed in ["I want a peak so I can post on my Insta, I want to be above the clouds.", "hike near me", "a quiet beach", "3 mile run", "sunrise in the morning", "somewhere nobody goes"] { XCTAssertNil(Wish.template(typed).near, typed) }
    }

    func testAWishAndAName() {
        for typed in ["quiet lake", "sunset", "waterfall nearby", "easy hike tomorrow"] { XCTAssertTrue(Wish.plain(typed), typed) }
        for typed in ["mission peak", "tahoe", "half dome", "quiet lake near tahoe"] { XCTAssertFalse(Wish.plain(typed), typed) }
    }

    /// One day by its name, hours with minutes, number words, and numbers nobody can mean.
    func testDaysAndNumbers() {
        XCTAssertEqual(Wish.template("sunrise on Sunday").weekday, 1); XCTAssertEqual(Wish.template("sunrise on Sunday").when, .week)
        XCTAssertEqual(Wish.template("hike friday").weekday, 6); XCTAssertEqual(Wish.template("hike friday").parts.last, "Friday")
        XCTAssertEqual(Wish.template("Saturday or Sunday").when, .weekend); XCTAssertNil(Wish.template("Saturday or Sunday").weekday)
        XCTAssertNil(Wish.template("monday or tuesday").weekday)
        XCTAssertEqual(Wish.template("beach the day after tomorrow").weekday, Calendar.current.component(.weekday, from: Clock.now + 2 * 86_400))
        XCTAssertEqual(Wish.template("beach tomorrow").when, .tomorrow); XCTAssertEqual(Wish.template("a lake now").when, .today); XCTAssertEqual(Wish.template("snow").when, .week)
        for (said, minutes) in [("lake within 1 hour 30 minutes", 90), ("lake half an hour away", 30), ("lake an hour and 20 minutes away", 80), ("lake two hours away", 120), ("lake 45 min away", 45), ("a lake 99999999999999999999 hours away", 1_440)] {
            XCTAssertEqual(Wish.template(said).driveMinutes, minutes, said)
        }
        XCTAssertEqual(Wish.template("a three mile run").miles, 3); XCTAssertNil(Wish.template("五 km run").miles)
        XCTAssertEqual(Wish.template("a peak with a couple of friends").people, 3); XCTAssertEqual(Wish.template("a peak with 9223372036854775807 friends").people, 51)
        XCTAssertEqual(Wish.template("somewhere no one goes").mood, .quiet)
    }

    func testWhatWasUnderstoodIsShort() {
        var w = Wish.template("quiet lake near tahoe this weekend")
        XCTAssertEqual(w.parts, ["Lakes", "quiet", "near Tahoe", "this weekend"])
        w.spot = .init(name: "Lake Tahoe", lat: 39, lon: -120)
        XCTAssertEqual(w.parts[2], "near Lake Tahoe")
        w = Wish.template("castle in portugal"); w.spot = .init(name: "Portugal", lat: 39, lon: -8, wide: 250_000)
        XCTAssertEqual(w.parts, ["Castles", "in Portugal"]); XCTAssertEqual(w.reach(), 250_000)
        XCTAssertEqual(Wish.template("above the clouds").parts, ["Above the clouds"])
    }

    func testNamesHaveNoBrackets() throws {
        XCTAssertEqual("Black Mountain (Milpitas)".bare, "Black Mountain"); XCTAssertEqual("Half Dome".bare, "Half Dome")
        XCTAssertEqual("(untitled)".bare.isEmpty, false, "a name is never empty")
        XCTAssertEqual(Gem(candidate: Candidate(id: "a", name: "Black Mountain (near West Santa Clara)", kind: .peak, metres: 1, latitude: 0, longitude: 0)).name, "Black Mountain")
    }

    func testTheWayInGoogleMaps() {
        XCTAssertEqual(Maps.google(37.745_912_345, -119.5332).absoluteString, "https://www.google.com/maps/dir/?api=1&destination=37.745912,-119.5332")
        XCTAssertEqual(Maps.google(-33, 151).absoluteString, "https://www.google.com/maps/dir/?api=1&destination=-33,151")
    }

    /// Whole minutes and metres on foot as Apple Maps gave them, and the drive to the end of the road asked for by itself.
    func testTheDriveIsNotTheWalk() {
        for (name, whole, feet, drive) in [("Half Dome", 256.0, 2_199.0, 228.0), ("Mount Tamalpais", 74, 2_298, 45), ("Mission Peak", 84, 1_958, 59), ("Mount Whitney", 1_027, 44_517, 459)] {
            XCTAssertEqual(Planner.driven(whole: whole * 60, onFoot: feet) / 60, drive, accuracy: 2, name)
        }
        XCTAssertEqual(Planner.driven(whole: 600, onFoot: 5_000), 60)
    }

    func testATownWithItsCountryIsThatTown() {
    XCTAssertEqual(Wish.Spot.fit("Lisbon, Portugal", "Lisbon"), 3)
    XCTAssertEqual(Wish.Spot.fit("San Jose, CA, United States", "San Jose"), 3)
    XCTAssertEqual(Wish.Spot.fit("Portland Oregon", "Portland"), 3)
    XCTAssertEqual(Wish.Spot.fit("St. Louis, MO, United States", "St. Louis"), 3)
    XCTAssertEqual(Wish.Spot.fit("tahoe", "Lake Tahoe"), 1)
    XCTAssertEqual(Wish.Spot.fit("Lisbon, Portugal", "Porto"), 0)
    }

    @MainActor func testOursAcrossTheBorderComeOnce() {
    func g(_ id: String, _ name: String) -> Gem { Gem(candidate: Candidate(id: id, name: name, kind: .peak, metres: 0, latitude: 49, longitude: -123)) }
    XCTAssertEqual(Abroad.others([g("a", "Mount Baker"), g("b", "Point Roberts")], than: [g("c", "Mount Baker"), g("d", "Grouse Mountain")]).map(\.id), ["b"])
    }

    // into SearchTests (CursiveTests/SearchTests.swift)
    /// Something to eat or drink on the way is no town: the places stay around the person.
    func testCoffeeIsNoTown() {
        for typed in ["hike then coffee", "sunset and coffee", "coffee with a view", "beach near a cafe", "walk to a bakery", "waterfall then lunch", "sunset hike and dinner"] {
            let w = Wish.template(typed)
            XCTAssertNil(w.near, typed); XCTAssertNil(w.said, typed); XCTAssertTrue(Wish.plain(typed), typed)
        }
    }
}
