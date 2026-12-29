import XCTest
@testable import Cursive

/// What somebody else can send, by hand and not from the app: it is left out or made harmless, and never stops the app.
@MainActor final class SafetyTests: XCTestCase {
    private let row = UUID(), host = UUID()
    /// A plan as the server gives it, with `change` made to its details.
    private func read(code: String = "abcdefghijkl", _ change: (inout [String: Any]) -> Void = { _ in }) throws -> SharedPlan? {
        var plan = PlanStore.fixture()[0]; plan.walk = [[37.92, -122.59], [37.923, -122.596]]; plan.ele = 784; plan.walkMetres = 1_200; plan.walkMinutes = 25
        plan.steps = [.init(time: plan.moment - 1_800, title: "Arrive", detail: "Look for parking near East Peak"), .init(time: plan.moment, title: "Sunrise", detail: "East Peak")]
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        var details = try XCTUnwrap(JSONSerialization.jsonObject(with: e.encode(plan)) as? [String: Any]); change(&details)
        let rows: [[String: Any]] = [["id": row.uuidString, "owner": host.uuidString, "invite_code": code, "details": details, "plan_members": []]]
        return try SocialAPI.decode([Readable].self, JSONSerialization.data(withJSONObject: rows)).first?.plan
    }

    func testAPlanFromOutside() throws {
        let good = try XCTUnwrap(read()); XCTAssertEqual(good.details.placeName, "East Peak"); XCTAssertEqual(good.details.walk.count, 2); XCTAssertEqual(good.details.steps.count, 2)
        XCTAssertEqual(good.details.id, row, "it could take the place of a plan of your own")
        let impossible: [(String, (inout [String: Any]) -> Void)] = [
            ("latitude", { $0["lat"] = 1e18 }), ("longitude", { $0["lon"] = 300 }), ("an empty point", { $0["walk"] = [[]] }), ("half a point", { $0["walk"] = [[37.9]] }), ("a point off the map", { $0["walk"] = [[37.9, 1e300]] }),
            ("height", { $0["ele"] = 1e300 }), ("metres", { $0["walkMetres"] = -1 }), ("minutes", { $0["walkMinutes"] = Int.max }), ("people", { $0["people"] = Int.max }), ("year", { $0["moment"] = "9999-01-01T00:00:00Z" }),
            ("a step", { $0["steps"] = [["time": "9999-01-01T00:00:00Z", "title": "Arrive", "detail": ""]] }), ("a long clock", { $0["zone"] = String(repeating: "a", count: 3_000) }), ("a path round the earth", { $0["walk"] = Array(repeating: [[37.9, -122.6], [-37.9, 57.4]], count: 200).flatMap { $0 } }), ("a long word", { $0["placeName"] = String(repeating: "a", count: 3_000) }), ("many words", { $0["notes"] = Array(repeating: "a", count: 500) }),
            ("many points", { $0["walk"] = Array(repeating: [37.9, -122.6], count: 30_000) })]
        for (what, change) in impossible { XCTAssertNil(try read(change), what) }
        XCTAssertNil(try read(code: "https://bad.example"), "it goes out to your friends in your name")
        // Chosen ten days ahead and then moved to tomorrow: the hour of the sky is still the old one.
        let hour = ISO8601DateFormatter().string(from: .now + 12 * 86_400)
        XCTAssertNotNil(try read { d in var s = d["sky"] as? [String: Any] ?? ["chance": "good", "reason": "Clear"]; s["hour"] = hour; d["sky"] = s }, "an honest plan is left out")
    }
    /// People, a photo with an address, and a drive are never the sender's to choose.
    func testNothingOfTheSendersOwn() throws {
        let p = try XCTUnwrap(read {
            $0["crew"] = [["id": "1", "name": "Mum", "phone": "+1 555 0100"]]; $0["drive"] = [[37.9, -122.6], [37.8, -122.5]]; $0["driveMinutes"] = 40
            $0["placeName"] = "East\u{202E} Peak##"; $0["notes"] = ["Call\n555 0100"]
            // It becomes "Leave" only once its words are clean: a time to set off that this phone never worked out.
            $0["steps"] = [["time": $0["moment"]!, "title": "Leave##", "detail": ""]] + ($0["steps"] as! [Any])
        }).details
        XCTAssertNil(p.leave); XCTAssertEqual(p.steps.map(\.title), ["Arrive", "Sunrise"])
        XCTAssertTrue(p.crew.isEmpty); XCTAssertTrue(p.drive.isEmpty); XCTAssertNil(p.driveMinutes); XCTAssertNil(p.shot); XCTAssertEqual(p.placeName, "East Peak"); XCTAssertEqual(p.notes, ["Call555 0100"])
    }
    /// The phone's own file too: an older version may have kept such a plan. The others stay.
    func testTheFileOnThePhone() throws {
        var bad = PlanStore.fixture()[0], short = PlanStore.fixture()[1], old = PlanStore.fixture()[2]; bad.lon = 300; short.walk = [[]]; old.moment = .distantPast
        XCTAssertEqual(try PlanStore.read(JSONEncoder().encode([bad, short, old])).map(\.id), [old.id])
        // A second wall where a number is used.
        XCTAssertEqual([[1, 2], [], [3], [4, 5, 6]].points, [Point(lat: 1, lon: 2), Point(lat: 4, lon: 5)])
        XCTAssertNotNil(Zones.of(nil, lat: 1e18, lon: 300, at: .now))
    }

    private func person(_ name: String, _ handle: String = "mayalin") throws -> Profile {
        try JSONDecoder().decode(Profile.self, from: JSONSerialization.data(withJSONObject: ["id": host.uuidString, "handle": handle, "name": name]))
    }
    func testNames() throws {
        XCTAssertEqual(try person("Membership ended, call 555 0100##").name, "Membership ended, call 555 0100")
        XCTAssertEqual(try person("Maya\nLin\u{2066}").name, "MayaLin"); XCTAssertEqual(try person("\u{202E}").name, "@mayalin")
        for name in ["Maya Lin", "محمد", "علی\u{200C}رضا", "क्\u{200D}ष", "👩\u{200D}🚀 Mia", "O’Neil-Ruiz #1"] { XCTAssertEqual(try person(name).name, name) }
        for name in [" ", "\u{200B}", "\u{3164}", "\u{2800} \u{2800}", "\u{00AD}\u{2060}"] { XCTAssertEqual(try person(name).name, "@mayalin", "a name nobody can see") }
        XCTAssertEqual(try person("Maya", "mayaIin").handle, "mayaiin", "a capital I looks like a small l")
    }
    /// A name and a photo anybody can copy: who is no friend yet is said by the username too.
    func testAStrangerIsNamed() throws {
        var p = try XCTUnwrap(read()); let maya = try person("Maya Lin"); p.plan_members = [Member(user_id: host, rsvp: .yes, profiles: maya)]
        XCTAssertEqual(p.asker([]), "Maya (@mayalin)"); XCTAssertEqual(p.asker([maya]), "Maya")
    }

    private func png(_ w: Int, _ h: Int) -> Data {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: f).pngData { $0.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
    }
    func testAHugePhotoIsNotOpened() {
        XCTAssertNotNil(Social.face(png(512, 512))); XCTAssertNil(Social.face(png(4_000, 40))); XCTAssertNil(Social.face(Data("no picture".utf8)))
    }
    /// A file can hold two pictures and name the second as the one to show: what is opened is what was measured.
    func testTheSecondPictureInAFile() throws {
        var kinds = 0
        for kind in ["public.heic", "public.heif", "public.tiff"] {
            let d = NSMutableData(); guard let to = CGImageDestinationCreateWithData(d, kind as CFString, 2, nil) else { continue }
            CGImageDestinationSetProperties(to, [kCGImagePropertyPrimaryImage: 1] as CFDictionary)
            for side in [64, 3_000] { CGImageDestinationAddImage(to, try XCTUnwrap(UIImage(data: png(side, side))?.cgImage), nil) }
            guard CGImageDestinationFinalize(to) else { continue }
            kinds += 1; if let i = Social.face(d as Data) { XCTAssertLessThanOrEqual(max(i.size.width, i.size.height), 1_024, "\(kind): the other one was opened") }
        }
        XCTAssertGreaterThan(kinds, 0, "no file with two pictures could be made")
    }
    /// Two points a few steps apart on both sides of the date line: no land as wide as the earth is fetched for them.
    func testAPathOverTheDateLine() async {
        let h = await Hike.measure([[0, 179.999], [0, -179.999]], metres: nil); XCTAssertNil(h)
    }

    /// The Keychain outlives the app: put back on, it knows nobody.
    func testDeletedAndPutBack() {
        let name = "test " + UUID().uuidString, suite = "test " + UUID().uuidString, d = UserDefaults(suiteName: suite)!
        defer { Vault.delete(name); d.removePersistentDomain(forName: suite) }
        func here(_ why: String, _ stays: Bool) { Vault.write(name, Data([1])); Vault.begin(name, beside: d); XCTAssertEqual(Vault.read(name) != nil, stays, why) }
        here("a new copy of the app", false)
        d.set(Data([1]), forKey: "me"); here("signed in", true); d.removeObject(forKey: "me")
        d.set(true, forKey: Vault.mark); here("signed in, the name still to come", true)
    }
    func testWhatWasMadeToBeSentGoes() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString), all = FileManager.default; defer { try? all.removeItem(at: folder) }
        try all.createDirectory(at: folder.appending(path: "films"), withIntermediateDirectories: true)
        for f in ["Hill 2027-01-15.gpx", "Cursive data.json", "films/a.mp4", "other.store"] { try Data([1]).write(to: folder.appending(path: f)) }
        Sent.clean(folder); XCTAssertEqual(try all.contentsOfDirectory(atPath: folder.path), ["other.store"])
    }
    /// A route is sent without its ends, and nothing of them is in the file.
    func testARouteWithoutItsDoor() {
        let home = Point(lat: 37.9, lon: -122.6); var r = Run(start: .now, mode: "run", name: "Fake", target: nil, samples: [])
        for d in stride(from: 0.0, through: 2_000, by: 10) { r.samples.append(Sample(t: d, d: d, point: home.moved(east: d < 1_000 ? d : 2_000 - d, north: d < 1_000 ? 0 : 5), at: d)) }
        let sent = r.only(ReplayFilm.part(r, r.way(), ends: false))
        XCTAssertGreaterThan(sent.route.count, 50); XCTAssertTrue(sent.route.allSatisfy { $0.distance(to: home) >= 190 }); XCTAssertFalse(sent.gpx.contains("37.900000\" lon=\"-122.600000"))
        XCTAssertEqual(r.only([]).samples.count, r.samples.count)
    }
}
