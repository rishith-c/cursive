import XCTest
@testable import Cursive

/// The places call against replies as the server sends them (docs/brief-v1.md 5A): good, empty, "slow down", a timeout,
/// no network, a kind this build does not know, and empty fields.
final class PlacesAPITests: XCTestCase {
    static let good = #"""
    [{"id":"osm:node/358772160","kind":"peak","name":"East Peak","lat":37.9293,"lon":-122.5776,"ele_m":784,"region":"US-CA","quality":0.91,"known":true,"photo_file":"Gardner Lookout plaque, wide view (cropped).jpg","photo_author":"Frank Schulenburg","photo_license":"CC BY-SA 4.0","distance_km":21.4,"score":1.7},
     {"id":"wd:Q1","kind":"hot_spring","name":"Sykes Hot Springs","lat":36.2,"lon":-121.6,"ele_m":null,"region":"US-CA","quality":0.6,"known":false,"photo_file":null,"photo_author":null,"photo_license":null,"distance_km":160.2,"score":1.1}]
    """#
    static let odd = #"""
    [{"id":"x1","kind":"sea_stack","name":"Arch Rock","lat":37.0,"lon":-122.0,"ele_m":null,"region":null,"quality":null,"known":null,"photo_file":null,"photo_author":null,"photo_license":null,"distance_km":null,"score":null},
     {"id":"x2","kind":"peak","name":null,"lat":37.0,"lon":-122.0},
     {"id":"x3","kind":"nature_reserve","name":"Elkhorn Slough","lat":36.8,"lon":-121.7}]
    """#

    /// A server that answers from a list, one reply per call, and counts the calls.
    final class Replies: @unchecked Sendable {
        var list: [Result<(Int, String), URLError>]
        var calls = 0
        var bodies: [Data] = []
        var urls: [URL] = []
        init(_ list: [Result<(Int, String), URLError>]) { self.list = list }
        var api: PlacesAPI {
            PlacesAPI(base: URL(string: "https://example.test"), key: "publishable") { r in
                self.calls += 1; self.bodies.append(r.httpBody ?? Data()); self.urls.append(r.url!)
                XCTAssertEqual(r.value(forHTTPHeaderField: "apikey"), "publishable")
                XCTAssertEqual(r.timeoutInterval, PlacesAPI.limit)
                switch self.list.removeFirst() {
                case .success(let (status, body)): return (Data(body.utf8), HTTPURLResponse(url: r.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
                case .failure(let e): throw e
                }
            }
        }
    }
    let near = PlacesAPI.Search(near_lat: 37.77, near_lon: -122.42, photo_only: true)

    func testGood() async throws {
        let s = Replies([.success((200, Self.good))])
        let rows = try await s.api.search(near)
        XCTAssertEqual(rows.map(\.name), ["East Peak", "Sykes Hot Springs"])
        let c = Candidate(rows[0])
        XCTAssertEqual(c.kind, .peak); XCTAssertEqual(c.ele, 784); XCTAssertEqual(c.metres, 21_400, accuracy: 1); XCTAssertTrue(c.famous)
        XCTAssertEqual(c.photoFile, "Gardner Lookout plaque, wide view (cropped).jpg"); XCTAssertEqual(c.photoLicense, "CC BY-SA 4.0")
        XCTAssertEqual(Candidate(rows[1]).kind, .hotSpring)
        XCTAssertNil(Candidate(rows[1]).photoFile)
        // The position goes in the body, never in the address.
        XCTAssertEqual(s.urls[0].absoluteString, "https://example.test/rest/v1/rpc/search_places")
        let body = try JSONSerialization.jsonObject(with: s.bodies[0]) as! [String: Any]
        XCTAssertEqual(body["near_lat"] as? Double, 37.77); XCTAssertEqual(body["photo_only"] as? Bool, true)
    }

    func testEmpty() async throws {
        let rows = try await Replies([.success((200, "[]"))]).api.search(near)
        XCTAssertEqual(rows, [])
    }

    func testSlowDownIsNotRetried() async {
        let s = Replies([.success((400, #"{"code":"P0001","details":null,"hint":null,"message":"slow down"}"#))])
        await XCTAssertThrows(PlacesError.slowDown) { try await s.api.search(self.near) }
        XCTAssertEqual(s.calls, 1)
    }

    func testTimeoutTriesOnceMore() async throws {
        let s = Replies([.failure(URLError(.timedOut)), .success((200, Self.good))])
        let rows = try await s.api.search(near)
        XCTAssertEqual(rows.count, 2); XCTAssertEqual(s.calls, 2)
        let t = Replies([.failure(URLError(.timedOut)), .failure(URLError(.timedOut))])
        await XCTAssertThrows(PlacesError.unreachable) { try await t.api.search(self.near) }
        XCTAssertEqual(t.calls, 2)
    }

    func testNoNetwork() async {
        let s = Replies([.failure(URLError(.notConnectedToInternet))])
        await XCTAssertThrows(PlacesError.offline) { try await s.api.search(self.near) }
        XCTAssertEqual(s.calls, 1)
    }

    func testServerErrorTriesOnceMore() async {
        let s = Replies([.success((503, "")), .success((503, ""))])
        await XCTAssertThrows(PlacesError.unreachable) { try await s.api.search(self.near) }
        XCTAssertEqual(s.calls, 2)
    }

    func testUnknownKindAndEmptyFields() async throws {
        let rows = try await Replies([.success((200, Self.odd))]).api.search(near)
        // The row with no name is left out; the others read.
        XCTAssertEqual(rows.map(\.id), ["x1", "x3"])
        XCTAssertEqual(Candidate(rows[0]).kind, .place)
        XCTAssertEqual(Candidate(rows[0]).metres, 0); XCTAssertNil(Candidate(rows[0]).ele)
        XCTAssertEqual(Candidate(rows[1]).kind, .natureReserve)
        XCTAssertEqual(Kind.place.noun, "place")
    }

    func testEveryDatabaseKindReads() {
        let all = ["peak","volcano","view","waterfall","hot_spring","geyser","arch","cave","beach","lighthouse","park","nature_reserve","garden",
                   "trail","pier","bridge","historic_site","island","lake","wetland","cape","canyon","river","spring"]
        for k in all {
            let kind = Kind(server: k)
            XCTAssertNotEqual(kind, .place, k); XCTAssertEqual(kind.server, [k], k)
        }
        XCTAssertEqual(Kind(server: "cafe"), .place, "cafés are Apple Maps' only")
    }

    func testNotSetUp() async {
        let api = PlacesAPI(base: nil, key: nil) { _ in XCTFail("no call without a key"); throw URLError(.badURL) }
        await XCTAssertThrows(PlacesError.notSetUp) { try await api.search(self.near) }
    }
}

func XCTAssertThrows(_ expected: PlacesError, file: StaticString = #filePath, line: UInt = #line, _ body: () async throws -> some Any) async {
    do { _ = try await body(); XCTFail("no error", file: file, line: line) }
    catch { XCTAssertEqual(error as? PlacesError, expected, file: file, line: line) }
}
