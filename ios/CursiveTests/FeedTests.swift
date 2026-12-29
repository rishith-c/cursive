import CoreLocation
import XCTest
@testable import Cursive

/// Discover's ladder, lead and saved feed (docs/brief-v1.md 5A2, 5A6, 5A7), against a server that answers by the radius
/// and photo switch it is asked for.
final class FeedTests: XCTestCase {
    final class Server: @unchecked Sendable {
        var asked: [(km: Double, photo: Bool)] = []
        let answer: (Double, Bool) -> [String]
        init(_ answer: @escaping (Double, Bool) -> [String]) { self.answer = answer }
        var api: PlacesAPI {
            PlacesAPI(base: URL(string: "https://example.test"), key: "k") { r in
                let b = try JSONSerialization.jsonObject(with: r.httpBody!) as! [String: Any]
                let km = b["radius_km"] as! Double, photo = b["photo_only"] as! Bool
                self.asked.append((km, photo))
                return (Data(("[" + self.answer(km, photo).joined(separator: ",") + "]").utf8), HTTPURLResponse(url: r.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
        }
    }
    static func row(_ id: String, _ kind: String = "peak", photo: Bool, quality: Double = 0.3, km: Double = 5) -> String {
        #"{"id":"\#(id)","kind":"\#(kind)","name":"Place \#(id)","lat":37.8,"lon":-122.4,"photo_file":\#(photo ? "\"P\(id).jpg\"" : "null"),"quality":\#(quality),"distance_km":\#(km)}"#
    }

    /// Dallas: no photo place near, a few far. Near places worth seeing come first; the rest stay rows; far ones say
    /// "Weekend trip", never a bare distance.
    func testNearWorthSeeingBeforeFar() async throws {
        let s = Server { km, photo in
            photo ? (km == Feed.near ? [] : [Self.row("rock", photo: true, km: 316)])
                  : [Self.row("pond", photo: false, quality: 0.3), Self.row("falls", photo: false, quality: 0.7)]
        }
        let f = try await Feed.find(here, api: s.api)
        XCTAssertEqual(f.cards.map(\.id), ["falls", "rock"]); XCTAssertEqual(f.rows.map(\.id), ["pond"])
        XCTAssertTrue(f.cards[1].reach.hasPrefix("Weekend trip · "), f.cards[1].reach)
        var g = f.cards[1]; g.drive = 3 * 3600 + 10 * 60
        XCTAssertEqual(g.reach, "Weekend trip · 3 h 10 min drive")
        XCTAssertFalse(f.cards[0].reach.contains("Weekend"))
    }
    let here = CLLocation(latitude: 37.77, longitude: -122.42)

    func testManyPhotosNearOneAsk() async throws {
        let s = Server { km, photo in photo ? (0..<10).map { Self.row("p\($0)", photo: true) } : [Self.row("n1", photo: false), Self.row("p0", photo: true)] }
        let f = try await Feed.find(here, api: s.api)
        XCTAssertEqual(f.cards.count, 10); XCTAssertEqual(f.rows.map(\.id), ["n1"])
        XCTAssertFalse(s.asked.contains { $0.km == Feed.far }, "enough near: no wider ask")
    }

    func testOnePhotoWidens() async throws {
        let s = Server { km, photo in photo ? (km == Feed.near ? [Self.row("p0", photo: true)] : [Self.row("p0", photo: true), Self.row("far", photo: true)]) : [] }
        let f = try await Feed.find(here, api: s.api)
        XCTAssertEqual(f.cards.map(\.id), ["p0", "far"], "no repeat from the wider ask")
        XCTAssertTrue(s.asked.contains { $0.km == Feed.far && $0.photo })
    }

    /// Dallas today: no photo place within 400 km. The best without a photo become cards, which show their land.
    func testNoPhotosAnywhere() async throws {
        let s = Server { _, photo in photo ? [] : (0..<9).map { Self.row("n\($0)", photo: false) } }
        let f = try await Feed.find(here, api: s.api)
        XCTAssertEqual(f.cards.count, 6); XCTAssertEqual(f.rows.count, 3)
        XCTAssertTrue(f.cards.allSatisfy { $0.candidate.photoFile == nil })
    }

    func testNothingAtAll() async throws {
        let s = Server { _, _ in [] }
        let f = try await Feed.find(here, api: s.api, maps: false)
        XCTAssertEqual(f, Feed.Found(cards: [], rows: []))
        XCTAssertTrue(s.asked.contains { $0.km == Feed.far && !$0.photo }, "looked wider without photos too")
    }

    func testFailureIsThrown() async {
        let api = PlacesAPI(base: URL(string: "https://example.test"), key: "k") { _ in throw URLError(.notConnectedToInternet) }
        do { _ = try await Feed.find(here, api: api); XCTFail() } catch { XCTAssertEqual(error as? PlacesError, .offline) }
    }

    /// Houston: Tranquility Park, a downtown plaza, led. A park never leads while another kind is there.
    /// A taste left on this simulator by a first run would ask for more.
    override func setUp() { UserDefaults.standard.removeObject(forKey: Taste.key) }

    func testTheSummitIsHighWorthItAndNoAlpineClimb() {
        func row(_ name: String, _ ele: Double?, _ q: Double, _ km: Double = 20) -> PlaceRow { PlaceRow(id: name, kind: "peak", name: name, lat: 37, lon: -122, ele_m: ele, quality: q, distance_km: km) }
        XCTAssertEqual(Feed.summit([row("Hill", 240, 0.9), row("Black", 849, 0.72, 56), row("Constance", 2_360, 0.95, 65), row("Tam", 784, 0.95), row("Grays", 4_352, 0.95), row("Unknown", nil, 1)])?.name, "Tam")
        XCTAssertNil(Feed.summit([row("Grays", 4_352, 0.95), row("Unknown", nil, 1)])); XCTAssertNil(Feed.summit([]))
    }

    func testAParkDoesNotLead() {
        func g(_ id: String, _ k: Kind) -> Gem { Gem(candidate: Candidate(id: id, name: id, kind: k, metres: 0, latitude: 0, longitude: 0)) }
        XCTAssertEqual(Feed.lead([g("plaza", .park), g("garden", .garden), g("falls", .waterfall)]).map(\.id), ["falls", "plaza", "garden"])
        XCTAssertEqual(Feed.lead([g("plaza", .park)]).map(\.id), ["plaza"], "with nothing else it may")
    }

    /// A peak's height is said only when it tells something: not "0 ft high" or "10 ft high".
    func testLowHeightIsNotSaid() {
        func g(_ ele: Double?) -> Gem { var c = Candidate(id: "p", name: "p", kind: .peak, metres: 0, latitude: 0, longitude: 0); c.ele = ele; return Gem(candidate: c) }
        XCTAssertNil(g(0).height); XCTAssertNil(g(10).height); XCTAssertNil(g(nil).height)
        XCTAssertNotNil(g(784).height)
    }

    func testFreshComeInBelow() {
        func g(_ id: String) -> Gem { Gem(candidate: Candidate(id: id, name: id, kind: .peak, metres: 0, latitude: 0, longitude: 0)) }
        XCTAssertEqual(Feed.merge(shown: [g("a"), g("b"), g("gone")], fresh: [g("new"), g("b"), g("a")]).map(\.id), ["a", "b", "new"])
    }

    func testSavedFeedReads() throws {
        let gem = Gem(candidate: Candidate(id: "x", name: "East Peak", kind: .volcano, metres: 10, latitude: 1, longitude: 2), area: "Mill Valley")
        let s = Feed.Saved(cards: [gem], rows: [], city: "SF", lat: 37.77, lon: -122.42)
        let back = try JSONDecoder().decode(Feed.Saved.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back.cards, [gem])
        XCTAssertTrue(Feed.sameTown(back, here)); XCTAssertFalse(Feed.sameTown(back, CLLocation(latitude: 40.7, longitude: -74)))
    }

    /// The thumbnail address from the file name alone, as Commons lays them out.
    func testThumbnailAddress() {
        XCTAssertEqual(Photos.thumb("Example.jpg", width: 330).absoluteString, "https://upload.wikimedia.org/wikipedia/commons/thumb/a/a9/Example.jpg/330px-Example.jpg")
        XCTAssertEqual(Photos.width(for: 393, scale: 3), 1280); XCTAssertEqual(Photos.width(for: 170, scale: 3), 500)
        XCTAssertEqual(Photos.width(filling: CGSize(width: 393, height: 376), scale: 3, shot: nil), 1920, "a wide photo fills the header by its height")
        XCTAssertEqual((0..<9).filter(Feed.large), [0, 1, 7])
    }
}

/// Wishes only where the land allows them (coordinator, 2026-12-21).
final class WishOfferTests: XCTestCase {
    private func g(_ k: Kind, ele: Double? = nil, km: Double = 20) -> Gem {
        var c = Candidate(id: "\(k)\(ele ?? 0)", name: "x", kind: k, metres: km * 1_000, latitude: 0, longitude: 0); c.ele = ele; return Gem(candidate: c)
    }
    @MainActor func testAboveTheCloudsNeedsAHighPeak() {
        XCTAssertEqual(Finder.wishes([g(.peak, ele: 784)]).first, "Above the clouds")
        XCTAssertFalse(Finder.wishes([g(.peak, ele: 214), g(.beach)]).contains("Above the clouds"), "Chicago's 702 ft hill")
        XCTAssertFalse(Finder.wishes([g(.peak, ele: 900, km: 300)]).contains("Above the clouds"), "too far")
        XCTAssertEqual(Finder.wishes([g(.beach), g(.lighthouse)]).prefix(2), ["A quiet beach", "Sunrise by the ocean"])
        XCTAssertEqual(Finder.wishes([]), ["Somewhere nobody goes", "Easy and pretty"])
        // Heights count from the ground here: Dallas's Pilot Knob (253 m, town about 130 m) is no peak for sunset.
        XCTAssertFalse(Finder.wishes([g(.peak, ele: 253)], ground: 130).contains("A peak for sunset"), "Dallas's 830 ft knob")
        XCTAssertEqual(Finder.wishes([g(.peak, ele: 784)], ground: 10).prefix(2), ["Above the clouds", "A peak for sunset"])
    }
    func testIndoorsIsNotACard() {
        XCTAssertTrue(Feed.indoors("Lookout Bar")); XCTAssertTrue(Feed.indoors("Starlight Room")); XCTAssertFalse(Feed.indoors("Bernal Heights Summit"))
        XCTAssertFalse(Feed.indoors("Barnabe Peak"))
    }
    func testWideViewsLeadAndPicksComeFirst() {
        func c(_ id: String, _ k: Kind) -> Gem { Gem(candidate: Candidate(id: id, name: id, kind: k, metres: 0, latitude: 0, longitude: 0)) }
        let here = CLLocation(latitude: 0, longitude: 0)
        XCTAssertEqual(Feed.order([c("creek", .river), c("hill", .historicSite), c("top", .peak), c("light", .lighthouse)], here: here).map(\.id).prefix(2), ["top", "light"])
        let areas = [Picks.Area(area: "x", lat: 0, lon: 0, km: 10, ids: ["b", "a"])]
        XCTAssertEqual(Picks.ids(near: here, in: areas), ["b", "a"])
        XCTAssertEqual(Picks.ids(near: CLLocation(latitude: 5, longitude: 5), in: areas), [])
    }
}
