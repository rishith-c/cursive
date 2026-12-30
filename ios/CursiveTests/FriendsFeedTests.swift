import XCTest
@testable import Cursive

/// As much of our server as the friends' page needs: Ana, Ben and Cy, who is whose friend, and what they show each other. It
/// answers in the words of backend/supabase/not-applied/20261229130000_friends_feed.sql.
private final class PostServer: @unchecked Sendable {
    struct Comment { var id: String, author: UUID, text: String, at: Date }
    struct Shown { var id = UUID(), author: UUID, at: Date, feat: [String: Any], mark: String?, signs: [(who: UUID, sign: String)] = [], comments: [Comment] = [] }
    static let ana = UUID(), ben = UUID(), cy = UUID()
    static let names = [ana: "Ana", ben: "Ben", cy: "Cy"]

    private let lock = NSLock()
    var posts: [Shown] = []
    /// Who is a friend of whom, and who asks whom.
    var friends: [(UUID, UUID)] = [(ana, ben), (cy, ana)], asks: [(from: UUID, to: UUID)] = []
    private(set) var blocks: [(UUID, UUID)] = []
    /// Until when somebody has seen what is new.
    private(set) var seen: [UUID: Date] = [:]
    /// Whether it has the functions for posts.
    var knows = true, offline = false, loseAnswer = false
    /// What it says no to, by the name of the question, and in which words.
    var refuse: [String: String] = [:]
    /// Every question it was asked, with what was sent along.
    private(set) var asked: [(name: String, body: [String: Any], raw: String)] = []
    func count(_ name: String) -> Int { lock.withLock { asked.count { $0.name == name } } }
    func forget() { lock.withLock { asked = [] } }

    static let form = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    static func person(_ id: UUID) -> [String: Any] { ["id": id.uuidString.lowercased(), "handle": names[id]!.lowercased(), "name": names[id]!] }
    /// Something shown so many minutes before a moment some months ago.
    func add(_ who: UUID, _ minutes: Double, _ feat: [String: Any] = ["kind": "streak", "count": 3, "day": "2026-12-20"]) -> UUID {
        let p = Shown(author: who, at: Date(timeIntervalSince1970: 1_780_000_000) - minutes * 60, feat: feat, mark: UUID().uuidString); posts.append(p); return p.id
    }
    private func circle(_ me: UUID) -> Set<UUID> { Set(friends.compactMap { $0.0 == me ? $0.1 : $0.1 == me ? $0.0 : nil } + [me]) }
    private func hidden(_ a: UUID, _ b: UUID) -> Bool { blocks.contains { ($0.0 == a && $0.1 == b) || ($0.0 == b && $0.1 == a) } }
    private func json(_ p: Shown, _ me: UUID) -> [String: Any] {
        var j = p.feat; j["id"] = p.id.uuidString.lowercased(); j["at"] = p.at.formatted(Self.form); j["author"] = Self.person(p.author)
        if p.author == me { j["mark"] = p.mark }
        let signs = p.signs.filter { !hidden($0.who, me) }
        if !signs.isEmpty { j["signs"] = Dictionary(grouping: signs, by: \.sign).mapValues(\.count) }
        j["mine"] = signs.first { $0.who == me }?.sign; j["comments"] = p.comments.count { !hidden($0.author, me) }
        return j
    }
    private static func json(_ c: Comment) -> [String: Any] { ["id": c.id, "author": person(c.author), "text": c.text, "at": c.at.formatted(form)] }

    func answer(_ r: URLRequest) throws -> (Data, URLResponse) {
        lock.lock(); defer { lock.unlock() }
        if offline { throw URLError(.notConnectedToInternet) }
        let url = r.url!, path = url.path().replacingOccurrences(of: "/rest/v1/", with: ""), name = path.replacingOccurrences(of: "rpc/", with: "")
        let body = r.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any] ?? [:]
        asked.append((name, body, r.httpBody.map { String(decoding: $0, as: UTF8.self) } ?? ""))
        func give(_ x: Any, _ status: Int = 200) -> (Data, URLResponse) {
            (try! JSONSerialization.data(withJSONObject: x, options: .fragmentsAllowed), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
        func no(_ words: String) -> (Data, URLResponse) { give(["code": "P0001", "message": words], 400) }
        if path == "/auth/v1/verify" {
            let id = Self.names.first { $0.value.lowercased() == (body["email"] as! String).prefix { $0 != "@" } }!.key.uuidString
            return give(["access_token": id, "refresh_token": "r" + id, "expires_at": Date.now.timeIntervalSince1970 + 3_600, "user": ["id": id]])
        }
        let me = UUID(uuidString: (r.value(forHTTPHeaderField: "Authorization") ?? "").replacingOccurrences(of: "Bearer ", with: "")) ?? UUID()
        if path.hasPrefix("rpc/"), !knows { return give(["code": "PGRST202", "message": "Could not find the function public.\(name) in the schema cache"], 404) }
        if let words = refuse[name] { return no(words) }
        func one(_ key: String = "post") -> Int? { (body[key] as? String).flatMap(UUID.init).flatMap { id in posts.firstIndex { $0.id == id && circle(me).contains($0.author) } } }
        switch name {
        case "profiles": return give([Self.person(me)])
        case "friendships" where r.httpMethod == "GET":
            func row(_ a: UUID, _ b: UUID, _ status: String) -> [String: Any] { ["id": UUID(uuidString: "00000000-0000-4000-8000-" + a.uuidString.suffix(6) + b.uuidString.suffix(6))!.uuidString, "requester": a.uuidString, "addressee": b.uuidString, "status": status, "from": Self.person(a), "to": Self.person(b)] }
            return give((friends.map { row($0.0, $0.1, "accepted") } + asks.map { row($0.from, $0.to, "pending") }).filter { ($0["requester"] as? String) == me.uuidString || ($0["addressee"] as? String) == me.uuidString })
        case "friendships": friends.removeAll { circle in "\(url)".uppercased().contains(circle.0.uuidString.suffix(6) + circle.1.uuidString.suffix(6)) }; return give([:], 204)
        case "blocks":
            let who = UUID(uuidString: body["blocked"] as! String)!; blocks.append((me, who)); friends.removeAll { ($0.0 == me && $0.1 == who) || ($0.0 == who && $0.1 == me) }
            return give([:], 201)
        case "friends_feed":
            var all = posts.filter { circle(me).contains($0.author) }.sorted { $0.at > $1.at }
            if let before = body["before"] as? String { all = Array(all.drop { $0.id.uuidString != before }.dropFirst()) }
            let n = body["most"] as! Int, some = all.prefix(n)
            return give(["posts": some.map { json($0, me) }, "next": all.count > n ? some.last!.id.uuidString as Any : NSNull()])
        case "one_post":
            guard let i = one() else { return give(NSNull()) }
            return give(["post": json(posts[i], me), "comments": posts[i].comments.filter { !hidden($0.author, me) }.map(Self.json), "people": posts[i].signs.filter { !hidden($0.who, me) }.reversed().map { ["sign": $0.sign, "person": Self.person($0.who)] }])
        case "react_to_post":
            guard let i = one() else { return no("post not found") }
            posts[i].signs.removeAll { $0.who == me }; if let sign = body["given"] as? String { posts[i].signs.append((me, sign)) }
            return give(json(posts[i], me))
        case "comment_on_post":
            guard let i = one() else { return no("post not found") }
            let id = (body["comment"] as! String).lowercased()
            if !posts[i].comments.contains(where: { $0.id == id }) { posts[i].comments.append(Comment(id: id, author: me, text: body["said"] as! String, at: .now)) }
            if loseAnswer { loseAnswer = false; throw URLError(.networkConnectionLost) }
            return give(Self.json(posts[i].comments.first { $0.id == id }!))
        case "delete_comment":
            for i in posts.indices { let owner = posts[i].author; posts[i].comments.removeAll { $0.id == (body["comment"] as! String).lowercased() && [$0.author, owner].contains(me) } }
            return give(NSNull())
        case "share_post":
            var feat = body["post"] as! [String: Any]; let mark = feat.removeValue(forKey: "mark") as! String
            if !posts.contains(where: { $0.author == me && $0.mark == mark }) { posts.append(Shown(author: me, at: .now, feat: feat, mark: mark)) }
            if loseAnswer { loseAnswer = false; throw URLError(.networkConnectionLost) }
            return give(json(posts.first { $0.author == me && $0.mark == mark }!, me))
        case "take_back_post": posts.removeAll { $0.author == me && $0.id == UUID(uuidString: body["post"] as! String) }; return give(NSNull())
        case "my_notices":
            var all: [(at: Date, row: [String: Any])] = []
            for p in posts where p.author == me {
                for (n, s) in p.signs.enumerated() where s.who != me && !hidden(s.who, me) { all.append((p.at + Double(n + 1) * 60, ["id": "heart \(p.id) \(s.who)", "kind": "heart", "person": Self.person(s.who), "sign": s.sign, "post": p.feat.merging(["id": p.id.uuidString]) { a, _ in a }])) }
                for c in p.comments where c.author != me && !hidden(c.author, me) { all.append((c.at, ["id": "comment \(c.id)", "kind": "comment", "person": Self.person(c.author), "text": c.text, "post": p.feat.merging(["id": p.id.uuidString]) { a, _ in a }])) }
            }
            all.sort { $0.at > $1.at }
            return give(["mark": all.first.map { $0.at.formatted(Self.form) as Any } ?? NSNull(), "notices": all.map { $0.row.merging(["at": $0.at.formatted(Self.form), "new": $0.at > seen[me] ?? .distantPast]) { a, _ in a } }])
        case "saw_notices": seen[me] = try! Date(body["mark"] as! String, strategy: Self.form); return give(NSNull())
        case "reports": return give([:], 201)
        case "plans", "plan_members", "messages": return give([Any]())
        default: return give(["message": "no such path \(path)"], 404)
        }
    }
}

/// Holds one answer back until it is let go, so that it comes after a newer one.
private actor Late {
    private var name: String?, held = false
    private var answer: CheckedContinuation<Void, Never>?, came: CheckedContinuation<Void, Never>?
    func next(_ name: String) { self.name = name; held = false }
    func pass(_ r: URLRequest) async {
        guard let name, r.url?.path().hasSuffix(name) == true else { return }
        self.name = nil; held = true; came?.resume(); came = nil
        await withCheckedContinuation { answer = $0 }
    }
    func holds() async { if !held { await withCheckedContinuation { came = $0 } } }
    func letGo() { answer?.resume(); answer = nil }
}

@MainActor final class FriendsFeedTests: XCTestCase {
    private var vaults: [String] = [], suites: [String] = []
    override func tearDown() async throws { vaults.forEach(Vault.delete); suites.forEach { UserDefaults.standard.removePersistentDomain(forName: $0) } }

    /// A phone; the same `vault` and `suite` again is that phone with the app started anew.
    private func phone(_ server: PostServer, vault: String = UUID().uuidString, suite: String = "test " + UUID().uuidString, late: Late? = nil) -> Social {
        vaults.append(vault); suites.append(suite)
        let api = SocialAPI(vault: vault) { r in
            let answer = try server.answer(r)
            await late?.pass(r)
            return answer
        }
        return Social(api: api, defaults: UserDefaults(suiteName: suite)!, hush: { _ in })
    }
    private func signedIn(_ server: PostServer, as name: String = "ana", vault: String = UUID().uuidString, suite: String = "test " + UUID().uuidString, late: Late? = nil) async throws -> Social {
        let s = phone(server, vault: vault, suite: suite, late: late), there = try await s.enter(email: name + "@example.com", code: "123456")
        XCTAssertTrue(there); return s
    }
    private let day = "2026-12-20"

    // MARK: Reading what the server gives

    func testAPostAsTheServerSaysIt() throws {
        let one = #"{"id":"6F0E7D0C-0000-4000-8000-000000000001","at":"2026-12-29T05:14:42.123456+00:00","author":{"id":"6F0E7D0C-0000-4000-8000-000000000002","handle":"mayalin","name":"Maya Lin"},"kind":"outing","sport":"hike","metres":8690,"seconds":8640,"climb":268,"place":"Mount Livermore (Angel Island)","day":"2026-12-28","words":"The fog stayed\u202e under us","signs":{"heart":2,"sun":1,"firework":4},"mine":"heart","comments":3}"#
        let p = try SocialAPI.decode(Post.self, Data(one.utf8))
        XCTAssertEqual(p.feat.sport, .hike); XCTAssertEqual(p.feat.metres, 8_690); XCTAssertEqual(p.feat.place, "Mount Livermore"); XCTAssertEqual(p.author.name, "Maya Lin")
        XCTAssertEqual(p.feat.words, "The fog stayed under us", "a sign that turns the writing came through")
        XCTAssertEqual(p.cheers, 3, "a sign this version does not know is not counted"); XCTAssertEqual(p.given, [.heart, .sun]); XCTAssertEqual(p.mine, .heart); XCTAssertEqual(p.comments, 3)
        // Back from the phone's own copy, the same.
        XCTAssertEqual(try JSONDecoder().decode(Post.self, from: JSONEncoder().encode(p)), p)
    }
    /// A newer version shows things this one does not know: those are left out, and the rest is there.
    func testWhatIsNotKnownIsLeftOutAlone() throws {
        func row(_ feat: String) -> String { #"{"id":"\#(UUID())","at":"2026-12-29T05:14:42Z","author":{"id":"\#(UUID())"},"day":"2026-12-28",\#(feat)}"# }
        let rows = [row(#""kind":"streak","count":5"#), row(#""kind":"swim","metres":400"#), row(#""kind":"badge","badge":"onTheMoon""#), row(#""kind":"badge","badge":"fiveK""#), row(#""kind":"outing","sport":"hike""#),
                    row(#""kind":"record","record":"place","sport":"run","seconds":900"#), row(#""kind":"record","record":"fastest","sport":"run","seconds":900,"metres":5000"#)]
        let part = try SocialAPI.decode(FeedPart.self, Data(#"{"posts":[\#(rows.joined(separator: ","))],"next":null}"#.utf8))
        XCTAssertEqual(part.posts.compactMap(\.value).map(\.feat.kind), [.streak, .badge, .record]); XCTAssertNil(part.next)
        XCTAssertEqual(part.posts[0].value?.author.name, tr("Someone"), "somebody who does not want to be found is only a number")
    }
    func testAWordlessSentenceIsNone() throws {
        var f = Feat(.streak, key: "", day: day, count: 4); f.words = " \u{200B}\u{2800} "; f.place = "\u{2800}"
        XCTAssertNil(f.plain.words); XCTAssertNil(f.plain.place)
    }

    // MARK: What never leaves the phone

    /// The rule of rules: no position, no way, no hour and no heart rate, in what a post is made of and in what is sent.
    func testNoPositionAndNoHeartRateLeaveThePhone() async throws {
        let start = Date(timeIntervalSince1970: 1_799_999_800), run = Fake.run(start: start, metres: 2_345, seconds: 1_517, climb: 81)
        let o = try Outing(run, plan: Fake.plan(name: "Fake Hill (north)"), reached: true); XCTAssertFalse(run.route.isEmpty); XCTAssertNotNil(o.heart)
        let feat = try XCTUnwrap(o.feat), server = PostServer(), ana = try await signedIn(server)
        try await ana.feed.share(feat, words: " Windy up there ")
        let sent = try XCTUnwrap(server.asked.last { $0.name == "share_post" }), post = try XCTUnwrap(sent.body["post"] as? [String: Any])
        XCTAssertEqual(Set(post.keys), ["mark", "kind", "sport", "metres", "seconds", "climb", "place", "day", "words"]); XCTAssertEqual(sent.body.count, 1)
        XCTAssertEqual(post["place"] as? String, "Fake Hill"); XCTAssertEqual(post["metres"] as? Int, 2_345); XCTAssertEqual(post["seconds"] as? Int, 1_517); XCTAssertEqual(post["words"] as? String, "Windy up there")
        XCTAssertEqual((post["day"] as? String)?.count, 10, "the hour went with it")
        // Not one point of the way, however it is written, nor the number the outing has on this phone.
        for p in run.route { for n in [p.lat, p.lon] { XCTAssertFalse(sent.raw.contains(String(format: "%.4f", n)), "a coordinate went out") } }
        for word in ["lat", "lon", "point", "route", "start", "heart", "120", "zone", o.id.uuidString] { XCTAssertFalse(sent.raw.lowercased().contains("\"\(word.lowercased())\"") || sent.raw.uppercased().contains(o.id.uuidString), word) }
        // Every kind of post is made of the same fields.
        XCTAssertEqual(Set(Mirror(reflecting: feat).children.compactMap(\.label)), ["kind", "sport", "metres", "seconds", "climb", "place", "badge", "record", "count", "day", "words", "key"], "a new field: may friends see it?")
    }
    /// What was read from Apple Health stays on the phone (guideline 5.1.3), alone and in a sum.
    func testNothingFromHealthIsShown() throws {
        let past = Past(id: UUID(), kind: .run, start: Fake.start, end: Fake.start + 1_500, moving: 1_500, metres: 5_000, source: "Garmin")
        let theirs = try Outing(Fake.run(kind: .run), from: past), mine = try Outing(Fake.run(metres: 3_000, kind: .run), plan: nil, reached: false)
        XCTAssertNil(theirs.feat); XCTAssertNil(theirs.feat(.farthest, metres: 5_000))
        var c = Calendar(identifier: .gregorian); c.timeZone = .gmt
        let week = try XCTUnwrap([theirs, mine].weekFeat(of: Fake.start, calendar: c)); XCTAssertEqual(week.count, 1); XCTAssertEqual(week.metres, 3_000)
        XCTAssertNil([theirs].weekFeat(of: Fake.start, calendar: c)); XCTAssertNil([theirs].feat(.firstTracks, now: Fake.start + 86_400, calendar: c)); XCTAssertNotNil([theirs, mine].feat(.firstTracks, now: Fake.start + 86_400, calendar: c))
    }

    // MARK: Making one

    func testDaysInARowAndWeeks() throws {
        var c = Calendar(identifier: .gregorian); c.timeZone = .gmt; c.firstWeekday = 2
        func out(_ days: Double) -> Outing { try! Outing(Fake.run(start: Fake.start - days * 86_400), plan: nil, reached: false) }
        XCTAssertNil([out(0)].streakFeat(now: Fake.start + 3_600, calendar: c), "one day is no streak"); XCTAssertNil([Outing]().streakFeat(now: Fake.start, calendar: c))
        // Three days off end the row before it.
        let three = [out(0), out(1), out(2), out(6)], f = try XCTUnwrap(three.streakFeat(now: Fake.start + 3_600, calendar: c))
        XCTAssertEqual(f.count, 3); XCTAssertEqual(f.day, "2027-01-15"); XCTAssertTrue(f.known); XCTAssertTrue(f.parts.isEmpty)
        // A longer row of days is another thing to show, the same one is not.
        XCTAssertNotEqual(f.key, try XCTUnwrap(([out(3)] + three).streakFeat(now: Fake.start + 3_600, calendar: c)).key)
        XCTAssertEqual(f.key, try XCTUnwrap(three.streakFeat(now: Fake.start + 7_200, calendar: c)).key)
        let w = try XCTUnwrap(three.weekFeat(of: Fake.start, calendar: c)); XCTAssertEqual(w.count, 3); XCTAssertEqual(w.metres, 6_000); XCTAssertEqual(w.day, "2027-01-11"); XCTAssertEqual(w.parts, [.distance, .time])
    }
    func testARecordSaysWhatItIsOf() throws {
        let o = try Outing(Fake.run(kind: .run), plan: Fake.plan(), reached: true)
        let fast = try XCTUnwrap(o.feat(.fastest, metres: 1_609.344, seconds: 431.6)); XCTAssertEqual(fast.metres, 1_609); XCTAssertEqual(fast.seconds, 432); XCTAssertNil(fast.place, "where it was run is not what it is about")
        XCTAssertEqual(try XCTUnwrap(o.feat(.place, seconds: 900)).place, "Fake Hill")
        XCTAssertNil(o.feat(.fastest), "a record of nothing")
        XCTAssertNotEqual(fast.key, try XCTUnwrap(o.feat(.fastest, metres: 5_000, seconds: 1_661)).key)
    }
    /// What is left out is gone, and what is left still says something.
    func testLeavingThingsOut() throws {
        let o = try Outing(Fake.run(), plan: Fake.plan(), reached: true), f = try XCTUnwrap(o.feat); XCTAssertEqual(f.parts, [.place, .distance, .time, .climb])
        let less = f.without([.place, .climb]); XCTAssertNil(less.place); XCTAssertNil(less.climb); XCTAssertEqual(less.metres, 2_000); XCTAssertEqual(less.key, f.key)
        let bare = f.without(Set(Feat.Part.allCases)); XCTAssertEqual(bare.metres, 2_000, "an outing without how far or how long says nothing"); XCTAssertNil(bare.seconds); XCTAssertTrue(bare.known)
        // A walk around the house: not planned to a place, and its own name is not one.
        XCTAssertNil(try XCTUnwrap(Outing(Fake.run(), plan: nil, reached: false).feat).place)
        XCTAssertNil(try Outing(Fake.run(seconds: 30), plan: nil, reached: false).feat, "a slip of the finger")
    }
    /// The day is the one it was there, whatever clock the phone has now.
    func testTheDayIsThatOfThePlace() {
        let late = Date(timeIntervalSince1970: 1_800_000_000)   // 08:00 in London, 15 January 2027
        XCTAssertEqual(Feat.day(late, TimeZone(identifier: "Pacific/Honolulu")), "2027-01-14"); XCTAssertEqual(Feat.day(late, .gmt), "2027-01-15")
        let f = Feat(.streak, key: "", day: "2027-01-14", count: 2); XCTAssertEqual(f.date.map { Calendar(identifier: .gregorian).dateComponents([.day, .hour], from: $0) }, DateComponents(day: 14, hour: 12))
        XCTAssertNil(Feat(.streak, key: "", day: "soon", count: 2).date)
    }
    func testOneThingHasOneMark() {
        let a = Feat(.badge, key: "badge fiveK", day: day, badge: .fiveK), id = UUID(); var b = a; b.words = "At last"; b.day = "2026-12-21"
        XCTAssertEqual(a.mark(of: id), b.mark(of: id)); XCTAssertNotEqual(a.mark(of: id), a.mark(of: UUID())); XCTAssertNotEqual(a.mark(of: id), Feat(.badge, key: "badge tenK", day: day, badge: .tenK).mark(of: id))
    }

    // MARK: The list

    func testPagesInOrderAndNobodyTwice() async throws {
        let server = PostServer(); let ids = (0..<45).map { server.add(PostServer.ben, Double($0)) }
        let ana = try await signedIn(server), feed = ana.feed; XCTAssertTrue(feed.open)
        await feed.load(); XCTAssertEqual(feed.posts.map(\.id), Array(ids[..<20])); XCTAssertNotNil(feed.next)
        await feed.more(); await feed.more(); XCTAssertEqual(feed.posts.map(\.id), ids); XCTAssertNil(feed.next); let asked = server.count("friends_feed")
        await feed.more(); XCTAssertEqual(server.count("friends_feed"), asked, "there is nothing more to ask for")
        // Two new ones: they stand on top, and what was scrolled to stays.
        let new = [server.add(PostServer.ben, -2), server.add(PostServer.ben, -1)]; await feed.load()
        XCTAssertEqual(feed.posts.map(\.id), new + ids); XCTAssertNil(feed.next)
        await feed.load(whole: true); XCTAssertEqual(feed.posts.count, 20); XCTAssertNotNil(feed.next, "pulled down: from the top again")
        // So many new ones that the list has a gap: the old ones go, and come again from below.
        let many = (0..<30).map { server.add(PostServer.ben, -100 + Double($0)) }; await feed.load()
        XCTAssertEqual(feed.posts.map(\.id), Array(many[..<20])); await feed.more(); XCTAssertEqual(feed.posts.map(\.id), many + new + ids[..<8])
    }
    /// Only friends' posts, and one's own.
    func testOnlyFriends() async throws {
        let server = PostServer(), own = server.add(PostServer.ana, 1), bens = server.add(PostServer.ben, 2); _ = server.add(PostServer.cy, 3)
        let ben = try await signedIn(server, as: "ben"); await ben.feed.load(); XCTAssertEqual(ben.feed.posts.map(\.id), [own, bens])
    }

    // MARK: Hearts

    func testATapCountsAtOnce() async throws {
        let server = PostServer(), id = server.add(PostServer.ben, 1), late = Late(), ana = try await signedIn(server, late: late), feed = ana.feed; await feed.load()
        await late.next("react_to_post"); let sent = try XCTUnwrap(feed.tap(.heart, on: id))
        XCTAssertEqual(feed.post(id)?.mine, .heart); XCTAssertEqual(feed.post(id)?.cheers, 1); await late.holds(); await late.letGo(); await sent.value
        XCTAssertEqual(feed.post(id)?.cheers, 1, "counted twice"); XCTAssertEqual(server.posts[0].signs.map(\.sign), ["heart"]); XCTAssertNil(feed.problem)
        // Another sign instead, then none.
        await feed.tap(.peak, on: id)?.value; XCTAssertEqual(feed.post(id)?.signs, [.peak: 1])
        await feed.tap(.peak, on: id)?.value; XCTAssertEqual(feed.post(id)?.signs, [:]); XCTAssertNil(feed.post(id)?.mine); XCTAssertTrue(server.posts[0].signs.isEmpty)
    }
    func testARefusedTapIsTakenBack() async throws {
        let server = PostServer(), id = server.add(PostServer.ben, 1); server.posts[0].signs = [(PostServer.ben, "heart")]
        let ana = try await signedIn(server), feed = ana.feed; await feed.load(); XCTAssertEqual(feed.post(id)?.cheers, 1)
        server.offline = true; let sent = feed.tap(.heart, on: id); XCTAssertEqual(feed.post(id)?.cheers, 2); await sent?.value
        XCTAssertEqual(feed.post(id)?.cheers, 1); XCTAssertNil(feed.post(id)?.mine); XCTAssertEqual(feed.problem, SocialError.offline.words)
        server.offline = false; server.refuse = ["react_to_post": "slow down"]; await feed.tap(.sun, on: id)?.value; XCTAssertEqual(feed.post(id)?.signs, [.heart: 1]); XCTAssertNotEqual(feed.problem, SocialError.server.words)
        // The next tap that works says nothing of the last one.
        server.refuse = [:]; await feed.tap(.sun, on: id)?.value; XCTAssertNil(feed.problem); XCTAssertEqual(feed.post(id)?.signs, [.heart: 1, .sun: 1])
    }
    /// Somebody taps five times while the first is on its way: what counts is the last, and the server hears no more than it has to.
    func testManyTapsEndWhereTheyShould() async throws {
        let server = PostServer(), id = server.add(PostServer.ben, 1), late = Late(), ana = try await signedIn(server, late: late), feed = ana.feed; await feed.load()
        await late.next("react_to_post"); let sent = feed.tap(.heart, on: id); await late.holds()
        for _ in 0..<3 { XCTAssertNil(feed.tap(.heart, on: id)) }; XCTAssertNil(feed.tap(.clap, on: id)); XCTAssertEqual(feed.post(id)?.signs, [.clap: 1])
        await late.letGo(); await sent?.value; XCTAssertEqual(feed.post(id)?.signs, [.clap: 1]); XCTAssertEqual(server.posts[0].signs.map(\.sign), ["clap"]); XCTAssertEqual(server.count("react_to_post"), 2)
    }
    /// The list was asked for before the tap and comes after it: the heart stays.
    func testAnOlderListDoesNotUndoATap() async throws {
        let server = PostServer(), id = server.add(PostServer.ben, 1), late = Late(), ana = try await signedIn(server, late: late), feed = ana.feed; await feed.load()
        await late.next("friends_feed"); let list = Task { await feed.load() }; await late.holds()
        await feed.tap(.heart, on: id)?.value; await late.letGo(); await list.value; XCTAssertEqual(feed.post(id)?.mine, .heart); XCTAssertEqual(feed.post(id)?.cheers, 1)
        // The same with one shown meanwhile, and with one taken back.
        await late.next("friends_feed"); let next = Task { await feed.load() }; await late.holds()
        let own = try await feed.share(Feat(.streak, key: "s", day: day, count: 3)); await late.letGo(); await next.value; XCTAssertEqual(feed.posts.map(\.id), [own.id, id])
        await late.next("friends_feed"); let last = Task { await feed.load() }; await late.holds()
        try await feed.takeBack(own.id); await late.letGo(); await last.value; XCTAssertEqual(feed.posts.map(\.id), [id], "it came back")
    }
    func testAPostThatIsGone() async throws {
        let server = PostServer(), id = server.add(PostServer.ben, 1), ana = try await signedIn(server), feed = ana.feed; await feed.load(); server.posts = []
        await feed.tap(.heart, on: id)?.value; XCTAssertNil(feed.post(id)); XCTAssertTrue(feed.posts.isEmpty); XCTAssertEqual(feed.problem, SocialError.gone.words)
        let there = try await feed.look(at: id); XCTAssertFalse(there)
    }

    // MARK: Comments

    func testACommentStandsThereAtOnce() async throws {
        let server = PostServer(), id = server.add(PostServer.ben, 1), late = Late(), ana = try await signedIn(server, late: late), feed = ana.feed; await feed.load(); try await feed.look(at: id)
        await late.next("comment_on_post"); feed.drafts[id] = "Lovely light"; let sent = Task { try await feed.say("  Lovely light\n", on: id) }; await late.holds()
        let c = try XCTUnwrap(feed.talk(id)?.comments.first); XCTAssertEqual(c.text, "Lovely light"); XCTAssertTrue(feed.isGoing(c, under: id)); XCTAssertEqual(feed.post(id)?.comments, 1); XCTAssertNil(feed.drafts[id])
        await late.letGo(); try await sent.value
        XCTAssertEqual(feed.talk(id)?.comments.map(\.id), [c.id]); XCTAssertFalse(feed.isGoing(c, under: id)); XCTAssertEqual(feed.post(id)?.comments, 1)
    }
    func testARefusedCommentIsBackInTheField() async throws {
        let server = PostServer(), id = server.add(PostServer.ben, 1), ana = try await signedIn(server), feed = ana.feed; await feed.load(); try await feed.look(at: id); server.forget()
        func refused(_ text: String) async -> String? { do { try await feed.say(text, on: id); return nil } catch { return (error as? SocialError)?.words } }
        let bad = await refused("you k1ke"); XCTAssertEqual(bad, tr("That has words we do not allow.")); XCTAssertEqual(server.count("comment_on_post"), 0, "asked for nothing")
        server.refuse = ["comment_on_post": "slow down"]; let fast = await refused("Again"); XCTAssertNotNil(fast); XCTAssertEqual(feed.drafts[id], "Again"); XCTAssertEqual(feed.talk(id)?.comments, []); XCTAssertEqual(feed.post(id)?.comments, 0)
        server.refuse = [:]; server.offline = true; let off = await refused("Again"); XCTAssertEqual(off, SocialError.offline.words); XCTAssertEqual(feed.drafts[id], "Again")
        // Longer than the server takes: cut where it counts, not refused.
        server.offline = false; try await feed.say(String(repeating: "a", count: 400), on: id); XCTAssertEqual(server.posts[0].comments.last?.text.count, 300)
    }
    /// It arrived and only the answer was lost: the same words once more are not a second comment.
    func testALostAnswerIsNoSecondComment() async throws {
        let server = PostServer(), id = server.add(PostServer.ben, 1), ana = try await signedIn(server), feed = ana.feed; await feed.load(); try await feed.look(at: id)
        server.loseAnswer = true; do { try await feed.say("Hello", on: id); XCTFail("no error") } catch {}
        try await feed.say(feed.drafts[id] ?? "", on: id); XCTAssertEqual(server.posts[0].comments.count, 1); XCTAssertEqual(feed.talk(id)?.comments.count, 1)
        try await feed.say("Hello", on: id); XCTAssertEqual(server.posts[0].comments.count, 2, "said twice on purpose")
    }
    func testDeletingAComment() async throws {
        let server = PostServer(), id = server.add(PostServer.ana, 1)
        server.posts[0].comments = ["one", "two", "three"].enumerated().map { .init(id: UUID().uuidString.lowercased(), author: PostServer.ben, text: $1, at: .now - 100 + Double($0)) }
        let ana = try await signedIn(server), feed = ana.feed; await feed.load(); try await feed.look(at: id); let two = try XCTUnwrap(feed.talk(id)?.comments[1]); XCTAssertTrue(feed.mayDelete(two, under: id), "it stands under one's own")
        server.refuse = ["delete_comment": "no"]; do { try await feed.delete(two, under: id); XCTFail("no error") } catch {}
        XCTAssertEqual(feed.talk(id)?.comments.map(\.text), ["one", "two", "three"], "not back where it was"); XCTAssertEqual(feed.post(id)?.comments, 3)
        server.refuse = [:]; try await feed.delete(two, under: id); XCTAssertEqual(feed.talk(id)?.comments.map(\.text), ["one", "three"]); XCTAssertEqual(feed.post(id)?.comments, 2); XCTAssertEqual(server.posts[0].comments.count, 2)
        let ben = try await signedIn(server, as: "ben"); await ben.feed.load(); try await ben.feed.look(at: id); server.posts[0].comments.append(.init(id: UUID().uuidString.lowercased(), author: PostServer.cy, text: "four", at: .now)); try await ben.feed.look(at: id)
        XCTAssertEqual(try XCTUnwrap(ben.feed.talk(id)).comments.map { ben.feed.mayDelete($0, under: id) }, [true, true, false], "somebody else's under somebody else's post")
    }

    // MARK: Showing, and taking back

    func testTheSameThingIsShownOnce() async throws {
        let server = PostServer(), ana = try await signedIn(server), feed = ana.feed, f = Feat(.badge, key: "badge fiveK", day: day, badge: .fiveK); await feed.load(); XCTAssertNil(feed.shared(f))
        server.loseAnswer = true; do { try await feed.share(f); XCTFail("no error") } catch {}; XCTAssertNil(feed.shared(f)); XCTAssertTrue(feed.posts.isEmpty)
        let p = try await feed.share(f, words: "At last"); XCTAssertEqual(server.posts.count, 1); XCTAssertEqual(feed.shared(f), p.id); XCTAssertEqual(feed.posts.map(\.id), [p.id])
        do { try await feed.share(Feat(.badge, key: "badge tenK", day: day, badge: .tenK), words: "you k1ke"); XCTFail("no error") } catch { XCTAssertEqual(error as? SocialError, SocialError(words: tr("That has words we do not allow."))) }
        server.refuse = ["share_post": "enough for today"]; do { try await feed.share(Feat(.badge, key: "badge tenK", day: day, badge: .tenK)); XCTFail("no error") } catch { XCTAssertNotEqual((error as? SocialError)?.words, SocialError.server.words) }
    }
    func testTakingBack() async throws {
        let server = PostServer(), one = server.add(PostServer.ben, 1); server.posts[0].at = .now + 60; let old = server.add(PostServer.ben, 9), f = Feat(.badge, key: "badge fiveK", day: day, badge: .fiveK)
        let ana = try await signedIn(server), feed = ana.feed; await feed.load(); let own = try await feed.share(f); XCTAssertEqual(feed.posts.map(\.id), [one, own.id, old], "where it belongs by its time")
        server.refuse = ["take_back_post": "no"]; do { try await feed.takeBack(own.id); XCTFail("no error") } catch {}; XCTAssertEqual(feed.posts.map(\.id), [one, own.id, old]); XCTAssertEqual(feed.shared(f), own.id)
        server.refuse = [:]; try await feed.takeBack(own.id); XCTAssertEqual(feed.posts.map(\.id), [one, old]); XCTAssertNil(feed.shared(f)); XCTAssertEqual(server.posts.count, 2)
        // And shown once more, if they change their mind.
        try await feed.share(f); XCTAssertEqual(feed.posts.count, 3)
    }

    // MARK: Who may be here

    func testABlockedPersonsThingsAreGone() async throws {
        let server = PostServer(), own = server.add(PostServer.ana, 1), bens = server.add(PostServer.ben, 2), cys = server.add(PostServer.cy, 3)
        for i in [0, 2] { server.posts[i].signs = [(PostServer.ben, "heart")]; server.posts[i].comments = [.init(id: UUID().uuidString.lowercased(), author: PostServer.ben, text: "Hi", at: .now)] }
        server.posts[0].signs.append((PostServer.cy, "heart"))
        let ana = try await signedIn(server), feed = ana.feed; await feed.load(); for id in [own, cys] { try await feed.look(at: id) }; await feed.hear()
        XCTAssertEqual(feed.posts.map(\.id), [own, bens, cys]); XCTAssertEqual(feed.notices.count, 2); XCTAssertEqual(feed.post(own)?.cheers, 2)
        let ben = try XCTUnwrap(ana.friends.first { $0.name == "Ben" })
        // On the phone at once, without asking the server again.
        feed.forget(ben.id, blocked: true)
        XCTAssertEqual(feed.posts.map(\.id), [own, cys]); XCTAssertEqual(feed.post(own)?.cheers, 1); XCTAssertEqual(feed.post(own)?.comments, 0); XCTAssertEqual(feed.talk(own)?.comments, []); XCTAssertEqual(feed.talk(own)?.people.map(\.person.name), ["Cy"])
        XCTAssertEqual(feed.post(cys)?.cheers, 0); XCTAssertEqual(feed.talk(cys)?.comments, []); XCTAssertEqual(feed.notices.map(\.people.count), [1], "Ben is still named in what is new")
        // And with the server's word for it.
        try await ana.block(ben); await feed.load(); XCTAssertEqual(feed.posts.map(\.id), [own, cys]); XCTAssertEqual(feed.post(own)?.comments, 0); XCTAssertFalse(feed.notices.contains { $0.people.contains { $0.id == ben.id } })
    }
    /// No friend any more: their posts go, and what they said under yours. Under somebody else's they still may speak.
    func testWhenAFriendshipEnds() async throws {
        let server = PostServer(), own = server.add(PostServer.ana, 1), bens = server.add(PostServer.ben, 2), cys = server.add(PostServer.cy, 3)
        for i in [0, 2] { server.posts[i].comments = [.init(id: UUID().uuidString.lowercased(), author: PostServer.ben, text: "Hi", at: .now)] }
        let ana = try await signedIn(server), feed = ana.feed; await feed.load(); for id in [own, cys] { try await feed.look(at: id) }
        // Ben ended it, on his phone: the next look at the list of friends is enough.
        server.friends.removeAll { $0.1 == PostServer.ben }; await ana.refresh(); XCTAssertEqual(feed.posts.map(\.id), [own, cys]); XCTAssertNil(feed.post(bens))
        feed.forget(PostServer.ben); XCTAssertEqual(feed.talk(own)?.comments, []); XCTAssertEqual(feed.talk(cys)?.comments.count, 1)
    }
    func testAReportNamesOneThing() async throws {
        let server = PostServer(), id = server.add(PostServer.ben, 1), ana = try await signedIn(server); await ana.feed.load(); let comment = UUID()
        try await ana.feed.report(post: id, reason: "Reported from a post"); try await ana.feed.report(comment: comment, reason: "Reported from a comment")
        let sent = server.asked.filter { $0.name == "reports" }; XCTAssertEqual(sent.map { Set($0.body.keys) }, [["reporter", "post_id", "reason"], ["reporter", "comment_id", "reason"]])
    }

    // MARK: A server that does not know yet, and none

    /// The app is out before the server's half is: nothing is offered, nothing is wrong, and what the phone knows by itself is there.
    func testAServerThatDoesNotKnowPostsYet() async throws {
        let server = PostServer(); server.knows = false; server.asks = [(PostServer.cy, PostServer.ben)]
        let ben = try await signedIn(server, as: "ben"), feed = ben.feed; await feed.load()
        XCTAssertFalse(feed.open); XCTAssertTrue(feed.loaded); XCTAssertTrue(feed.posts.isEmpty); XCTAssertNil(feed.trouble, "nothing there yet is no error"); XCTAssertNil(feed.problem)
        XCTAssertEqual(feed.notices.map(\.kind), [.request]); XCTAssertEqual(feed.new, 1); XCTAssertEqual(feed.notices.first?.people.first?.name, "Cy")
        await feed.saw(); XCTAssertEqual(feed.new, 0); XCTAssertEqual(server.count("saw_notices"), 0)
        // Asked once, and then left alone for a while.
        let asked = server.count("my_notices"); await ben.refresh(); await ben.refresh(); XCTAssertEqual(server.count("my_notices"), asked)
        // It learns, and the page finds out by itself.
        server.knows = true; _ = server.add(PostServer.ana, 1); await feed.load(); XCTAssertTrue(feed.open); XCTAssertEqual(feed.posts.count, 1)
        // Answered: no question any more.
        server.friends.append((PostServer.cy, PostServer.ben)); server.asks = []; await ben.refresh(); XCTAssertTrue(feed.notices.isEmpty)
    }
    func testKeptOnThePhone() async throws {
        let server = PostServer(), vault = UUID().uuidString, suite = "test " + UUID().uuidString, ids = (0..<30).map { server.add(PostServer.ben, Double($0)) }; server.posts[0].comments = [.init(id: UUID().uuidString.lowercased(), author: PostServer.ben, text: "Hi", at: .now)]
        let own = server.add(PostServer.ana, -5); server.posts[30].signs = [(PostServer.ben, "sun")]
        let ana = try await signedIn(server, vault: vault, suite: suite); await ana.feed.load(); await ana.feed.more(); try await ana.feed.look(at: ids[0]); XCTAssertEqual(ana.feed.posts.count, 31); await ana.feed.saw()
        // The app is opened again without a connection: the first part is there, with its comments, and goes on where it ended.
        server.offline = true; let again = phone(server, vault: vault, suite: suite); await again.refresh(); await again.feed.load()
        XCTAssertEqual(again.feed.posts.map(\.id), [own] + ids[..<19]); XCTAssertEqual(again.feed.talk(ids[0])?.comments.map(\.text), ["Hi"]); XCTAssertEqual(again.feed.new, 0); XCTAssertEqual(again.feed.notices.first?.sign, .sun); XCTAssertTrue(again.feed.open)
        XCTAssertNil(again.feed.problem); server.offline = false; await again.feed.more(); XCTAssertEqual(again.feed.posts.map(\.id), [own] + ids)
        // Signed out: nothing is left for whoever comes next.
        await again.signOut(); XCTAssertTrue(again.feed.posts.isEmpty); XCTAssertTrue(again.feed.notices.isEmpty); XCTAssertNil(UserDefaults(suiteName: suite)?.data(forKey: "friends feed"))
        _ = try await again.enter(email: "cy@example.com", code: "123456"); await again.feed.load(); XCTAssertEqual(again.feed.posts.map(\.id), [own])
    }
    /// The copy on the phone is another account's: it is not shown.
    func testSomebodyElsesCopyIsNotShown() async throws {
        let server = PostServer(), suite = "test " + UUID().uuidString; _ = server.add(PostServer.ana, 1); let ana = try await signedIn(server, suite: suite); await ana.feed.load(); XCTAssertEqual(ana.feed.posts.count, 1)
        let d = try XCTUnwrap(UserDefaults(suiteName: suite)), cy = Profile(id: PostServer.cy, handle: "cy", name: "Cy"); d.set(try JSONEncoder().encode(cy), forKey: "me"); server.offline = true
        XCTAssertTrue(phone(server, suite: suite).feed.posts.isEmpty)
    }
    func testOfflineWithNothingYetSaysWhy() async throws {
        let server = PostServer(), ana = try await signedIn(server); server.offline = true; ana.feed.clear(); await ana.feed.load(); XCTAssertEqual(ana.feed.trouble, SocialError.offline.words); XCTAssertFalse(ana.feed.loaded)
        server.offline = false; await ana.feed.load(); XCTAssertNil(ana.feed.trouble); XCTAssertTrue(ana.feed.loaded)
    }

    // MARK: What is new

    func testWhatIsNew() async throws {
        let server = PostServer(), id = server.add(PostServer.ana, 100); server.posts[0].signs = [(PostServer.ben, "heart"), (PostServer.cy, "peak")]
        let when = server.posts[0].at + 3_600; server.posts[0].comments = [.init(id: UUID().uuidString.lowercased(), author: PostServer.cy, text: "So high", at: when)]
        let ana = try await signedIn(server), feed = ana.feed; await feed.hear()
        XCTAssertEqual(feed.notices.map(\.kind), [.comment, .heart], "the newest first, and two hearts under one post are one line"); XCTAssertEqual(feed.notices[1].people.map(\.name), ["Cy", "Ben"]); XCTAssertEqual(feed.new, 2); XCTAssertEqual(feed.notices[0].post, id); XCTAssertEqual(feed.notices[0].feat?.count, 3)
        await feed.saw(); XCTAssertEqual(feed.new, 0); XCTAssertEqual(server.seen[PostServer.ana], when, "the server's own time, back as it came")
        // Another heart: new, and not hidden among those that were read.
        server.posts[0].signs = [(PostServer.ben, "heart")]; server.posts[0].comments.append(.init(id: UUID().uuidString.lowercased(), author: PostServer.ben, text: "Next time with me", at: when + 60)); await feed.hear()
        XCTAssertEqual(feed.new, 1); XCTAssertEqual(feed.notices.map(\.new), [true, false, false])
    }
    /// Seen without a connection: it stays seen, and the server hears of it later.
    func testSeenWithoutAConnection() async throws {
        let server = PostServer(); _ = server.add(PostServer.ana, 100); server.posts[0].signs = [(PostServer.ben, "heart")]
        let ana = try await signedIn(server), feed = ana.feed; await feed.hear(); XCTAssertEqual(feed.new, 1)
        server.offline = true; await feed.saw(); XCTAssertEqual(feed.new, 0); XCTAssertNil(server.seen[PostServer.ana])
        server.offline = false; await feed.hear(); XCTAssertEqual(feed.new, 0); XCTAssertNotNil(server.seen[PostServer.ana])
    }
    /// A heart that is taken back is no news any more, and opening the page twice asks nothing twice.
    func testNothingNewAsksNothing() async throws {
        let server = PostServer(); _ = server.add(PostServer.ana, 100); server.posts[0].signs = [(PostServer.ben, "heart")]
        let ana = try await signedIn(server), feed = ana.feed; await feed.hear(); await feed.saw(); await feed.saw(); XCTAssertEqual(server.count("saw_notices"), 1)
        server.posts[0].signs = []; await feed.hear(); XCTAssertTrue(feed.notices.isEmpty)
    }
}
