import ImageIO
import XCTest
@testable import Cursive

/// A server for tests: the same tables and rules the app leans on, for any number of phones.
private final class FakeServer: @unchecked Sendable {
    private let lock = NSLock()
    private var profiles: [String: [String: Any]] = [:], friendships: [[String: Any]] = [], plans: [[String: Any]] = [], members: [[String: Any]] = [], messages: [[String: Any]] = []
    private(set) var renewals = 0
    /// Codes sent on to Apple as an account was deleted.
    private(set) var left: [String] = []
    /// Who has an account, by the way in: their address, or what Apple or Google says they are.
    private var people: [String: String] = [:]
    /// What was asked, and under whose key.
    private(set) var heard: [(who: String, what: String)] = []
    private var blocks: [(by: String, whom: String)] = [], homes: [String: String] = [:]
    func has(_ handle: String) -> Bool { profiles.values.contains { $0["handle"] as? String == handle } }
    var reason = "refresh_token_not_found"
    /// The photos on it, by path.
    var photos: Set<String> = []
    var offline = false, loseAnswer = false, refuseRenewal = false
    /// The half-done sign-ins have stood for more than ten minutes.
    var late = false
    /// Questions it fails on now, as "DELETE plans".
    var refuse: Set<String> = []
    /// What it says then.
    var says = "down"
    /// Seconds a new key lasts.
    var lasts = 3_600.0
    /// The key has run out here, whatever the phone thinks; until it is renewed, or for good.
    var stale = false, staysStale = false
    /// The second steps by their id: whose, and whether they were finished. Their code is "654321".
    private(set) var factors: [String: (owner: String, done: Bool)] = [:]
    /// The questions for a second code that have no right answer yet, by their id: the step each is for.
    private var questions: [String: String] = [:]
    /// It clears away second steps nobody finished: after five minutes one that no question was asked about, after a day any.
    func clearAway(afterADay: Bool) { factors = factors.filter { f in f.value.done || !afterADay && questions.values.contains(f.key) } }
    /// Whether it keeps people to their second step, and says so.
    var enforces = true
    /// What it answers to a sign-in and to a renewal leaves the second step out.
    var quiet = false
    /// Its clean-up is late: who has asked ten times still stands half way in, and only the right code is refused.
    var slow = false
    /// It says that something failed, and not what.
    var mum = false
    /// The day is over: what was asked before counts no more.
    func nextDay() { questions = [:] }
    /// The key has run out at these questions, once at each, as "POST plans".
    var runsOut: Set<String> = []
    /// Names of second steps it was given: each has to be a new one.
    private var called: Set<String> = []
    /// Somebody writes to it by hand: what every plan on it says of itself.
    func tamper(_ change: (inout [String: Any]) -> Void) { for i in plans.indices { var d = plans[i]["details"] as? [String: Any] ?? [:]; change(&d); plans[i]["details"] = d } }

    func answer(_ r: URLRequest) throws -> (Data, URLResponse) {
        lock.lock(); defer { lock.unlock() }
        if offline { throw URLError(.notConnectedToInternet) }
        let url = r.url!, path = url.path().replacingOccurrences(of: "/rest/v1/", with: ""), method = r.httpMethod!
        let q = Dictionary((URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { a, _ in a }
        let any = r.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) }, body = any as? [String: Any] ?? [:]
        // A key is the person's id; one that went through both steps is a signed one, "h.<what it says>.<id>".
        let shown = (r.value(forHTTPHeaderField: "Authorization") ?? "").replacingOccurrences(of: "Bearer ", with: ""), both = shown.hasPrefix("h.")
        let me = (shown.split(separator: ".").last.map(String.init) ?? "").uppercased()
        func give(_ x: Any, _ status: Int = 200) -> (Data, URLResponse) {
            (try! JSONSerialization.data(withJSONObject: x, options: .fragmentsAllowed), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
        func person(_ id: String) -> [String: Any] {
            let steps = factors.filter { $0.value.owner == id.uppercased() }.map { ["id": $0.key, "factor_type": "totp", "status": $0.value.done ? "verified" : "unverified"] }
            let email = people.first { $0.value == id && $0.key.contains("@") }?.key
            return ["id": id, "email": email as Any? ?? NSNull(), "factors": steps]
        }
        func session(_ id: String, both: Bool = false) -> [String: Any] {
            let key = both ? "h." + Data(#"{"aal":"aal2"}"#.utf8).base64url + "." + id : id
            let user: [String: Any] = quiet ? ["id": id] : person(id)
            return ["access_token": key, "refresh_token": "r" + key, "expires_at": Date.now.timeIntervalSince1970 + lasts, "user": user]
        }
        /// In by any first step: the account is made if there is none, and nobody comes in who has asked ten times that day.
        func enter(_ way: String, _ said: [String: Any] = [:]) -> (Data, URLResponse) {
            let id = people[way] ?? UUID().uuidString; people[way] = id
            if shut(id) { return give(mum ? ["code": "unexpected_failure", "message": "Database error granting user"] : ["code": "P0001", "message": "error granting user: too many second codes"], 500) }
            var s = session(id); s["user"] = (s["user"] as! [String: Any]).merging(said) { _, b in b }; return give(s)
        }
        func eq(_ name: String) -> String { (q[name] ?? "").replacingOccurrences(of: "eq.", with: "").uppercased() }
        func same(_ a: Any?, _ b: String) -> Bool { (a as? String)?.uppercased() == b }
        func inside(_ plan: String) -> Bool { members.contains { same($0["plan_id"], plan) && same($0["user_id"], me) && ["in", "maybe"].contains($0["rsvp"] as? String ?? "") } }
        func time(_ a: Any?) -> Date? { (a as? String).flatMap { try? Date($0.replacingOccurrences(of: "gt.", with: ""), strategy: .iso8601) } }
        /// Ten questions without a right answer: whoever stands half way is out, and nobody comes that far again that day.
        func shut(_ id: String) -> Bool { factors.contains { f in f.value.owner == id && f.value.done && questions.values.count(where: { $0 == f.key }) >= 10 } }
        heard.append((me, "\(method) \(path)"))
        if refuse.contains("\(method) \(path)") { return give(["message": says], 500) }
        if runsOut.remove("\(method) \(path)") != nil { return give(["message": "JWT expired"], 401) }
        if stale, !path.hasPrefix("/auth") { return give(["message": "JWT expired"], 401) }
        if enforces, !both, !path.hasPrefix("/auth"), factors.values.contains(where: { $0.owner == me && $0.done }) { return give(["code": "PT403", "message": "second step needed"], 403) }
        switch (method, path) {
        case ("POST", "/auth/v1/otp"): return give([:])
        case ("POST", "/auth/v1/verify"):
            guard body["token"] as? String == "123456" else { return give(["error_code": "otp_expired"], 403) }
            return enter(body["email"] as! String)
        case ("POST", "/token") where url.host() == "oauth2.googleapis.com":
            let form = Dictionary(uniqueKeysWithValues: (URLComponents(string: "?" + String(decoding: r.httpBody ?? Data(), as: UTF8.self))?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
            return form["code"] == "good" && form["code_verifier"]?.count == 43 && form["client_secret"] == nil ? give(["id_token": "note"]) : give([:], 400)
        case ("POST", "/auth/v1/token") where q["grant_type"] == "id_token":
            guard body["id_token"] as? String == (body["provider"] as? String == "apple" ? "apple note" : "note"), (body["nonce"] as? String)?.count == 43 else { return give([:], 400) }
            return body["provider"] as? String == "apple" ? enter("apple", ["app_metadata": ["provider": "apple"]]) : enter("google", ["app_metadata": ["provider": "google"], "user_metadata": ["full_name": "Ana Ruiz"]])
        case ("POST", "/auth/v1/token") where q["grant_type"] == "password":
            guard body["email"] as? String == Review.email, body["password"] as? String == "right" else { return give(["error_code": "invalid_credentials"], 400) }
            return enter(Review.email)
        case ("POST", "/functions/v1/leave-apple"): left.append(body["code"] as? String ?? ""); return give([:], 502)
        case ("POST", "/auth/v1/logout"): return give([:])
        case ("POST", "/storage/v1/object/list/avatars"):
            let folder = (body["prefix"] as? String ?? "") + "/"
            return give(photos.filter { $0.hasPrefix(folder) }.map { ["name": String($0.dropFirst(folder.count))] })
        case ("POST", _) where path.hasPrefix("/storage/v1/object/avatars/"):
            let new = String(path.dropFirst("/storage/v1/object/avatars/".count)), folder = new.split(separator: "/")[0] + "/"
            guard photos.count(where: { $0.hasPrefix(folder) }) < 10 else { return give(["message": "new row violates row-level security policy"], 403) }
            photos.insert(new); return give([:])
        case ("GET", _) where path.hasPrefix("/storage/v1/object/authenticated/avatars/"):
            let picture = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).jpegData(withCompressionQuality: 0.8) { $0.fill(CGRect(x: 0, y: 0, width: 8, height: 8)) }
            return (picture, HTTPURLResponse(url: url, statusCode: photos.contains(String(path.dropFirst("/storage/v1/object/authenticated/avatars/".count))) ? 200 : 404, httpVersion: nil, headerFields: nil)!)
        case ("DELETE", "/storage/v1/object/avatars"): photos.subtract(body["prefixes"] as? [String] ?? []); return give([:])
        case ("POST", "/auth/v1/token"):
            renewals += 1; stale = staysStale
            let old = String((body["refresh_token"] as! String).dropFirst()), id = String(old.split(separator: ".").last ?? "")
            return refuseRenewal ? give(["error_code": reason], 400) : give(session(id, both: old.hasPrefix("h.") && factors.values.contains { $0.owner == id.uppercased() && $0.done }))
        case ("GET", "/auth/v1/user"): return give(person(me))
        case ("POST", "/auth/v1/factors"):
            guard body["factor_type"] as? String == "totp", body["issuer"] as? String == "Cursive", let name = body["friendly_name"] as? String, called.insert(name).inserted else { return give(["error_code": "mfa_factor_name_conflict"], 422) }
            let id = UUID().uuidString; factors[id] = (me, false)
            return give(["id": id.lowercased(), "type": "totp", "totp": ["qr_code": "<svg/>", "secret": "JBSWY3DPEHPK3PXP", "uri": "otpauth://totp/Cursive:ana@example.com?secret=JBSWY3DPEHPK3PXP&issuer=Cursive"]])
        case ("POST", _) where path.hasPrefix("/auth/v1/factors/"):
            let parts = path.split(separator: "/").map(String.init), id = parts[3].uppercased(), asks = parts[4] == "challenge"
            if late || asks && !both && !slow && shut(me) { return give(["code": 403, "error_code": "session_not_found", "msg": "Session from session_id claim in JWT does not exist"], 403) }
            guard factors[id]?.owner == me else { return give(["error_code": "mfa_factor_not_found"], 404) }
            if asks { let new = UUID().uuidString; questions[new] = id; return give(["id": new.lowercased(), "type": "totp", "expires_at": Date.now.timeIntervalSince1970 + 300]) }
            // Only a question that was asked about this step, and that has had no right answer yet.
            guard questions[(body["challenge_id"] as? String ?? "").uppercased()] == id else { return give(["error_code": "mfa_factor_not_found", "msg": "MFA factor with the provided challenge ID not found"], 422) }
            guard body["code"] as? String == "654321" else { return give(["error_code": "mfa_verification_failed"], 422) }
            // This one is counted too, and it is no wrong one.
            if questions.values.count(where: { $0 == id }) > 10 { return give(mum ? ["code": "unexpected_failure", "message": "Unexpected failure, please check server logs for more information"] : ["code": "P0001", "message": "too many second codes"], 500) }
            // A right answer forgives the wrong ones before it.
            questions = questions.filter { $0.value != id }; factors[id] = (me, true); return give(session(me, both: true))
        case ("DELETE", _) where path.hasPrefix("/auth/v1/factors/"):
            let id = String(path.split(separator: "/").last ?? "").uppercased()
            guard factors[id]?.owner == me else { return give(["error_code": "mfa_factor_not_found"], 404) }
            if factors[id]?.done == true, !both { return give(["error_code": "insufficient_aal"], 422) }
            factors[id] = nil; return give(["id": id.lowercased()])
        case ("GET", "rpc/second_step_enforced"): return enforces ? give(true) : give(["message": "no such function"], 404)
        case ("POST", "profiles"):
            if profiles.values.contains(where: { $0["handle"] as? String == body["handle"] as? String }) { return give(["message": "duplicate key value violates unique constraint \"profiles_handle_key\""], 409) }
            profiles[me] = body; return give([:], 201)
        case ("PATCH", "profiles"):
            guard eq("id") == me, profiles[me] != nil else { return give([:]) }
            profiles[me]!.merge(body) { _, b in b }; return give([:])
        case ("GET", "profiles"): return give(eq("id") == me ? profiles[me].map { [$0] } ?? [] : [])
        case ("GET", "profile_private"): return give(eq("user_id") == me && homes[me] != nil ? [["user_id": me, "home_area": homes[me]!]] : [])
        case ("POST", "profile_private"): homes[me] = body["home_area"] as? String; return give([:], 201)
        case ("POST", "rpc/my_blocks"): return give(blocks.filter { $0.by == me }.compactMap { profiles[$0.whom] })
        case ("POST", "rpc/find_profile"): return give(profiles.values.filter { $0["handle"] as? String == body["h"] as? String })
        case ("GET", "friendships"):
            return give(friendships.filter { same($0["requester"], me) || same($0["addressee"], me) }.map { f in
                f.merging(["from": profiles[(f["requester"] as! String).uppercased()] ?? NSNull(), "to": profiles[(f["addressee"] as! String).uppercased()] ?? NSNull()]) { a, _ in a }
            })
        case ("POST", "friendships"): friendships.append(body.merging(["id": UUID().uuidString, "status": "pending"]) { a, _ in a }); return give([:], 201)
        case ("PATCH", "friendships"): for i in friendships.indices where same(friendships[i]["id"], eq("id")) && same(friendships[i]["addressee"], me) { friendships[i]["status"] = "accepted" }; return give([:])
        case ("DELETE", "friendships"): friendships.removeAll { same($0["id"], eq("id")) }; return give([:], 204)
        case ("POST", "plans"):
            plans.append(body.merging(["invite_code": "aB3_defghi-1"]) { a, _ in a }); members.append(["plan_id": body["id"]!, "user_id": me, "rsvp": "in"]); return give([:], 201)
        case ("GET", "plans"):
            let since = time(q["starts_at"]) ?? .distantPast
            return give(plans.filter { p in time(p["starts_at"]) ?? .distantFuture > since && members.contains { same($0["plan_id"], (p["id"] as! String).uppercased()) && same($0["user_id"], me) && $0["rsvp"] as? String != "out" } }.map { p in
                p.merging(["plan_members": members.filter { same($0["plan_id"], (p["id"] as! String).uppercased()) }.map { m in m.merging(["profiles": profiles[(m["user_id"] as! String).uppercased()] ?? NSNull()]) { a, _ in a } }]) { a, _ in a }
            })
        case ("POST", "rpc/join_plan"):
            guard let p = plans.first(where: { $0["invite_code"] as? String == body["code"] as? String }) else { return give(NSNull()) }
            members.append(["plan_id": p["id"]!, "user_id": me, "rsvp": "invited"]); return give(p["id"]!)
        // As the real one: a plan that is not yours stays, and the answer is the same. What hangs on yours goes with it.
        case ("DELETE", "plans"):
            let gone = plans.filter { same($0["id"], eq("id")) && same($0["owner"], me) }.map { ($0["id"] as! String).uppercased() }
            func of(_ row: [String: Any], _ key: String) -> Bool { gone.contains { same(row[key], $0) } }
            plans.removeAll { of($0, "id") }; members.removeAll { of($0, "plan_id") }; messages.removeAll { of($0, "plan_id") }
            return give([:], 204)
        case ("GET", "plan_members"): return give(members.filter { same($0["user_id"], me) && eq("user_id") == me && (q["plan_id"] ?? "").uppercased().contains(($0["plan_id"] as! String).uppercased()) })
        // Whoever is blocked is out of the plans of whoever blocks them.
        case ("POST", "blocks"):
            blocks.append((me, (body["blocked"] as! String).uppercased()))
            members.removeAll { m in same(m["user_id"], (body["blocked"] as! String).uppercased()) && plans.contains { same($0["id"], (m["plan_id"] as! String).uppercased()) && same($0["owner"], me) } }
            return give([:], 201)
        case ("DELETE", "blocks"): return give([:], 204)
        case ("POST", "plan_members"):
            // One row that is there already refuses them all.
            if (any as! [[String: Any]]).contains(where: { n in members.contains { same($0["plan_id"], (n["plan_id"] as! String).uppercased()) && same($0["user_id"], (n["user_id"] as! String).uppercased()) } }) { return give(["message": "duplicate key"], 409) }
            for m in any as! [[String: Any]] { members.append(m.merging(["rsvp": "invited"]) { a, _ in a }) }; return give([:], 201)
        case ("PATCH", "plans"): for i in plans.indices where same(plans[i]["id"], eq("id")) && members.contains(where: { same($0["plan_id"], eq("id")) && same($0["user_id"], me) }) && same(members.first { same($0["plan_id"], eq("id")) }?["user_id"], me) { plans[i].merge(body) { _, new in new } }; return give([:])
        case ("PATCH", "plan_members"): for i in members.indices where same(members[i]["plan_id"], eq("plan_id")) && same(members[i]["user_id"], eq("user_id")) && eq("user_id") == me { members[i]["rsvp"] = body["rsvp"] }; return give([:])
        case ("POST", "messages"):
            guard inside((body["plan_id"] as! String).uppercased()), !messages.contains(where: { same($0["id"], (body["id"] as! String).uppercased()) }) else { return give(["message": "refused"], 403) }
            messages.append(body.merging(["created_at": "2026-12-24T05:14:42.\(100_000 + messages.count)+00:00"]) { a, _ in a })
            if loseAnswer { loseAnswer = false; throw URLError(.networkConnectionLost) }
            return give([:], 201)
        case ("GET", "messages"): return give(inside(eq("plan_id")) ? Array(messages.filter { same($0["plan_id"], eq("plan_id")) }.reversed()) : [])
        case ("POST", "rpc/delete_account"): profiles[me] = nil; messages.removeAll { same($0["sender"], me) }; return give(NSNull())
        default: return give(["message": "no such path \(method) \(path)"], 404)
        }
    }
}

/// Holds one answer back until it is let go, so that it comes after a newer one: the next to a question with this method
/// and this in its address.
private actor Gate {
    private let method: String, part: String
    private var armed = false, held = false
    private var answer: CheckedContinuation<Void, Never>?, came: CheckedContinuation<Void, Never>?
    init(_ method: String, _ part: String) { self.method = method; self.part = part }
    func arm() { armed = true }
    func pass(_ r: URLRequest) async {
        guard armed, r.httpMethod == method, r.url?.absoluteString.contains(part) == true else { return }
        armed = false; held = true; came?.resume(); came = nil
        await withCheckedContinuation { answer = $0 }
    }
    /// Until the answer is here and waits.
    func holds() async { if !held { await withCheckedContinuation { came = $0 } } }
    func letGo() { answer?.resume(); answer = nil }
}

/// A clock that can be put forward.
private final class HandClock: @unchecked Sendable {
    private let lock = NSLock()
    private var ahead: TimeInterval = 0
    var now: Date { lock.withLock { .now + ahead } }
    func pass(_ seconds: TimeInterval) { lock.withLock { ahead += seconds } }
}

private extension Social {
    /// A new person: in by email, then a name.
    func join(name: String, handle: String, email: String = UUID().uuidString + "@example.com") async throws {
        if await api.user == nil { _ = try await enter(email: email, code: "123456") }
        try await introduce(name: name, handle: handle)
    }
}

@MainActor final class SocialTests: XCTestCase {
    private var vaults: [String] = [], suites: [String] = []
    override func tearDown() async throws {
        vaults.forEach(Vault.delete); suites.forEach { UserDefaults.standard.removePersistentDomain(forName: $0) }
        PlanStore.fixture().forEach { PlanStore.remove($0.id) }
    }
    /// The same `vault` and `suite` again is the same phone, with the app started anew. `gate` can hold back one answer;
    /// `hush` hears which messages are taken back.
    private func phone(_ server: FakeServer, vault: String = UUID().uuidString, suite: String = "test " + UUID().uuidString, gate: Gate? = nil, hush: @escaping ([String]) -> Void = { _ in }) -> Social {
        vaults.append(vault); suites.append(suite)
        let api = SocialAPI(vault: vault) { r in
            let answer = try server.answer(r)
            await gate?.pass(r)
            return answer
        }
        return Social(api: api, defaults: UserDefaults(suiteName: suite)!, hush: hush)
    }
    private func has(_ plan: Plan) -> Bool { PlanStore.all().contains { $0.id == plan.id } }
    /// The plan goes on the server from one phone, and the other says it comes.
    private func bring(_ guest: Social, to plan: Plan, of host: Social) async throws {
        let shared = try await host.share(plan), opened = try await guest.open(shared.invite_code)
        try await guest.answer(.yes, to: try XCTUnwrap(opened))
    }
    /// Each phone keeps its own plans. Here they share one file, so what the host's phone took away is put back for the friend.
    private func putBack(_ plan: Plan) { PlanStore.save(plan.forFriends, fromFriend: true) }

    /// A host changes a plan by hand to one that cannot be, after somebody said yes: that phone keeps what it had, and is
    /// not told that the plan is off.
    func testATamperedPlanChangesNothing() async throws {
        let server = FakeServer(), a = phone(server), b = phone(server); try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben")
        let plan = PlanStore.fixture()[0]; try await bring(b, to: plan, of: a); XCTAssertNotNil(b.shared(plan))
        server.tamper { $0["lon"] = 300 }; await b.refresh()
        XCTAssertNil(b.shared(plan)); XCTAssertEqual(b.calledOff, []); XCTAssertTrue(has(plan)); XCTAssertEqual(PlanStore.all().first { $0.id == plan.id }?.lon, plan.lon)
    }
    /// The next person to sign in on a phone does not find the plans of the one before.
    func testFriendsPlansGoWithTheAccount() async throws {
        let server = FakeServer(), a = phone(server), b = phone(server); try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben")
        let plan = PlanStore.fixture()[0], own = PlanStore.fixture()[1]; PlanStore.save(own); try await bring(b, to: plan, of: a); XCTAssertTrue(has(plan))
        await b.signOut(); XCTAssertFalse(has(plan), "a friend's plan stays for the next account"); XCTAssertTrue(has(own), "your own is the phone's")
    }

    /// The second step: on after the first right code, asked on the next phone, and gone when it is turned off.
    func testSecondStep() async throws {
        let server = FakeServer(), old = phone(server), email = "ana@example.com"; try await old.join(name: "Ana", handle: "ana", email: email)
        let before = await old.second(); XCTAssertEqual(before, false, "no second step yet, and one is offered")
        // Begun and left, then begun again: the first one is gone.
        _ = try await old.beginSecond()
        let s = try await old.beginSecond()
        XCTAssertEqual(server.factors.count, 1, "what was begun and left goes"); XCTAssertEqual(s.link?.absoluteString, "apple-otpauth://totp/Cursive:ana@example.com?secret=JBSWY3DPEHPK3PXP&issuer=gocursive.vercel.app"); XCTAssertEqual(s.key, "JBSWY3DPEHPK3PXP")
        do { try await old.finishSecond(s, code: "111111"); XCTFail("a wrong code turned it on") } catch let e as SocialError { XCTAssertEqual(e.words, "That code is wrong or too old.") }
        let wrong = await old.second(); XCTAssertEqual(wrong, false, "a wrong code turns nothing on")
        try await old.finishSecond(s, code: "654321")
        let after = await old.second(); XCTAssertEqual(after, true)
        await old.refresh(); XCTAssertEqual(old.me?.handle, "ana", "the phone that turned it on stays in")

        // A new phone: the first step alone is no way in, also not after the app starts anew.
        let vault = UUID().uuidString, new = phone(server, vault: vault)
        do { _ = try await new.enter(email: email, code: "123456"); XCTFail("in with one step") } catch let e as SocialError { XCTAssertEqual(e, .second) }
        let user = await new.api.user, again = await phone(server, vault: vault).api.user
        XCTAssertNil(user, "one step is no account"); XCTAssertNil(again, "and nothing is kept of it")
        do { _ = try await new.enter(second: "111111"); XCTFail("in with a wrong second code") } catch let e as SocialError { XCTAssertEqual(e.words, "That code is wrong or too old.") }
        let known = try await new.enter(second: "654321")
        XCTAssertTrue(known); XCTAssertEqual(new.me?.handle, "ana")
        let kept = await phone(server, vault: vault).api.user; XCTAssertNotNil(kept, "both steps are kept")

        try await new.endSecond()
        let off = await new.second(); XCTAssertEqual(off, false); XCTAssertTrue(server.factors.isEmpty)
        let third = phone(server), straight = try await third.enter(email: email, code: "123456"); XCTAssertTrue(straight, "one step is enough again")
    }

    /// Half way in: after ten minutes the server ends it, and after too many of them in a day it lets no more begin.
    func testHalfwayDoesNotLast() async throws {
        let server = FakeServer(), old = phone(server), email = "ana@example.com"; try await old.join(name: "Ana", handle: "ana", email: email)
        let s = try await old.beginSecond(); try await old.finishSecond(s, code: "654321")
        let new = phone(server); do { _ = try await new.enter(email: email, code: "123456"); XCTFail("in with one step") } catch let e as SocialError { XCTAssertEqual(e, .second) }
        // A server in trouble is not the end of it, nor is a wrong code.
        server.refuse = ["POST /auth/v1/factors/\(s.id.uuidString.lowercased())/challenge"]; server.says = "down"
        do { _ = try await new.enter(second: "654321"); XCTFail("no question, and still an answer") } catch let e as SocialError { XCTAssertEqual(e, .server) }
        server.refuse = []; do { _ = try await new.enter(second: "111111"); XCTFail("in with a wrong code") } catch {}
        var half = await new.api.isHalfway; XCTAssertTrue(half)
        server.late = true
        do { _ = try await new.enter(second: "654321"); XCTFail("in though it had ended") } catch let e as SocialError { XCTAssertEqual(e.words, "That took too long. Sign in again.") }
        half = await new.api.isHalfway; XCTAssertFalse(half, "the page would go on asking for a code that opens nothing")
        // Begun again, a lost connection is not the end of it: what the server said before is over.
        server.late = false; do { _ = try await new.enter(email: email, code: "123456"); XCTFail("in with one step") } catch let e as SocialError { XCTAssertEqual(e, .second) }
        server.offline = true; do { _ = try await new.enter(second: "654321"); XCTFail("in without a connection") } catch let e as SocialError { XCTAssertEqual(e, .offline) }
        server.offline = false; half = await new.api.isHalfway; XCTAssertTrue(half); _ = try await new.enter(second: "654321"); await new.signOut()
        // Its own words, or only that it failed.
        for says in ["error granting user: too many second codes", "Database error granting user", "too many second codes"] {
            server.refuse = ["POST /auth/v1/verify"]; server.says = says
            do { _ = try await new.enter(email: email, code: "123456"); XCTFail("one more that day") } catch let e as SocialError { XCTAssertEqual(e, .wait, says) }
        }
    }

    /// Ten wrong codes are enough for a day: the server ends the sign-in, and the phone says to wait and is back at the start.
    /// The right code comes too late then, and no other sign-in begins; whoever was in stays in.
    func testTenWrongCodes() async throws {
        let server = FakeServer(), old = phone(server), new = phone(server), email = "ana@example.com", wait = "That did not work. After too many wrong codes, wait a day."
        try await old.join(name: "Ana", handle: "ana", email: email); try await old.finishSecond(try await old.beginSecond(), code: "654321")
        do { _ = try await new.enter(email: email, code: "123456"); XCTFail("in with one step") } catch let e as SocialError { XCTAssertEqual(e, .second) }
        for n in 1...10 {
            do { _ = try await new.enter(second: "111111"); XCTFail("in with a wrong code") } catch let e as SocialError { XCTAssertEqual(e.words, "That code is wrong or too old.", "after \(n)") }
            let half = await new.isHalfway(); XCTAssertTrue(half, "back at the start after \(n)")
        }
        do { _ = try await new.enter(second: "654321"); XCTFail("in after ten wrong codes") } catch let e as SocialError { XCTAssertEqual(e.words, wait) }
        let half = await new.isHalfway(); XCTAssertFalse(half, "the page would go on asking for a code that opens nothing")
        do { _ = try await new.enter(email: email, code: "123456"); XCTFail("one more that day") } catch let e as SocialError { XCTAssertEqual(e.words, wait) }
        let user = await new.api.user; XCTAssertNil(user); await old.refresh(); XCTAssertEqual(old.me?.handle, "ana", "wrong codes elsewhere put this phone out")
    }

    /// Nine wrong codes and then the right one: in, and the nine count no more. After nine the next time, a sign-in that stood
    /// too long is only that, and nobody has to wait a day.
    func testTheRightCodeForgivesTheWrongOnes() async throws {
        let server = FakeServer(), a = phone(server), email = "ana@example.com"
        try await a.join(name: "Ana", handle: "ana", email: email); try await a.finishSecond(try await a.beginSecond(), code: "654321")
        func nineWrong() async throws {
            await a.signOut(); do { _ = try await a.enter(email: email, code: "123456"); XCTFail("in with one step") } catch let e as SocialError { XCTAssertEqual(e, .second) }
            for n in 1...9 { do { _ = try await a.enter(second: "111111"); XCTFail("in with a wrong code") } catch let e as SocialError { XCTAssertEqual(e.words, "That code is wrong or too old.", "after \(n)") } }
        }
        try await nineWrong(); let known = try await a.enter(second: "654321"); XCTAssertTrue(known, "nine are not ten")
        try await nineWrong(); server.late = true
        do { _ = try await a.enter(second: "654321"); XCTFail("in though it had ended") } catch let e as SocialError { XCTAssertEqual(e.words, "That took too long. Sign in again.") }
    }

    /// The second step is turned off on another phone while this one waits for its code: there is nothing left to ask for, so
    /// it starts again, and one step is enough.
    func testTheSecondStepGoesWhileHalfway() async throws {
        let server = FakeServer(), old = phone(server), new = phone(server), email = "ana@example.com"
        try await old.join(name: "Ana", handle: "ana", email: email); try await old.finishSecond(try await old.beginSecond(), code: "654321")
        do { _ = try await new.enter(email: email, code: "123456"); XCTFail("in with one step") } catch let e as SocialError { XCTAssertEqual(e, .second) }
        try await old.endSecond()
        do { _ = try await new.enter(second: "654321"); XCTFail("in by a step that is gone") } catch let e as SocialError { XCTAssertEqual(e, .server) }
        let half = await new.isHalfway(); XCTAssertFalse(half, "the page would go on asking for a code nobody has any more")
        let known = try await new.enter(email: email, code: "123456"); XCTAssertTrue(known); XCTAssertEqual(new.me?.handle, "ana")
    }

    /// Begun, and gone on the server before its first code: the phone knows that its key opens nothing any more (`lost`), stays
    /// signed in, and begins again with a new one. The few minutes in their other app are no reason for it to go.
    func testAnUnfinishedSecondStepIsGone() async throws {
        let server = FakeServer(), a = phone(server); try await a.join(name: "Ana", handle: "ana")
        let s = try await a.beginSecond(); server.clearAway(afterADay: false); XCTAssertEqual(server.factors.count, 1, "gone while they were in their other app")
        do { try await a.finishSecond(s, code: "111111"); XCTFail("a wrong code turned it on") } catch let e as SocialError { XCTAssertEqual(e.words, "That code is wrong or too old.") }
        var lost = await a.api.lost; XCTAssertFalse(lost, "a wrong code is no reason for a new key")
        server.clearAway(afterADay: true)
        do { try await a.finishSecond(s, code: "654321"); XCTFail("on, and the server has none") } catch let e as SocialError { XCTAssertEqual(e, .server) }
        lost = await a.api.lost; XCTAssertTrue(lost, "the page would go on asking for a code of a key that opens nothing")
        let user = await a.api.user, off = await a.second(); XCTAssertNotNil(user); XCTAssertEqual(off, false)
        try await a.finishSecond(try await a.beginSecond(), code: "654321")
        lost = await a.api.lost; let on = await a.second(); XCTAssertFalse(lost); XCTAssertEqual(on, true)
    }

    /// Someone starts over: what the first step gave is forgotten, and a second code alone opens nothing.
    func testStartingOverForgetsTheFirstStep() async throws {
        let server = FakeServer(), old = phone(server), email = "ana@example.com"; try await old.join(name: "Ana", handle: "ana", email: email)
        try await old.finishSecond(try await old.beginSecond(), code: "654321")
        let new = phone(server); do { _ = try await new.enter(email: email, code: "123456"); XCTFail("in with one step") } catch let e as SocialError { XCTAssertEqual(e, .second) }
        await new.api.startOver()
        do { _ = try await new.enter(second: "654321"); XCTFail("in with the second step alone") } catch let e as SocialError { XCTAssertEqual(e, .server) }
        let user = await new.api.user; XCTAssertNil(user)
    }

    /// A phone that was in before the second step was turned on elsewhere is out at its next question, and comes back with both.
    func testAnOldKeyIsOutOnceThereIsASecondStep() async throws {
        let server = FakeServer(), a = phone(server), b = phone(server), email = "ana@example.com"; try await a.join(name: "Ana", handle: "ana", email: email); _ = try await b.enter(email: email, code: "123456")
        try await a.finishSecond(try await a.beginSecond(), code: "654321")
        await b.refresh()
        let out = await b.api.user; XCTAssertNil(out, "a key from the first step alone is no longer good")
        do { _ = try await b.enter(email: email, code: "123456"); XCTFail("in with one step") } catch let e as SocialError { XCTAssertEqual(e, .second) }
        let back = try await b.enter(second: "654321"); XCTAssertTrue(back)
    }

    /// Where our server does not keep people to it, or for App Review, the second step is not offered.
    func testNoSecondStepWithoutTheServer() async throws {
        let server = FakeServer(), a = phone(server); server.enforces = false; try await a.join(name: "Ana", handle: "ana")
        let offered = await a.second(); XCTAssertNil(offered)
    }

    /// What the key itself says of its steps; nonsense says nothing.
    func testTheLevelOfAKey() {
        XCTAssertEqual(SocialAPI.level("h." + Data(#"{"sub":"x","aal":"aal2"}"#.utf8).base64url + ".s"), "aal2")
        XCTAssertEqual(SocialAPI.level("h." + Data(#"{"aal":"aal1","name":"Zoë?>"}"#.utf8).base64url + ".s"), "aal1")
        for bad in ["", "a", "a.b", "a.b.c", "a..c", "h.e30.s", "h." + Data("[]".utf8).base64url + ".s"] { XCTAssertNil(SocialAPI.level(bad), bad) }
        XCTAssertEqual(SecondStepPage.spaced("JBSWY3DPEHPK3PXPAB"), "JBSW Y3DP EHPK 3PXP AB")
    }

    /// The same email on another phone is the same person; signing out leaves the account; a wrong code says so.
    func testEmailIsTheAccount() async throws {
        let server = FakeServer(), old = phone(server), new = phone(server)
        do { _ = try await old.enter(email: "ana@example.com", code: "999999"); XCTFail("a wrong code went in") } catch { XCTAssertEqual((error as? SocialError)?.words, "That code is wrong or too old.") }
        let first = try await old.enter(email: "ana@example.com", code: "123456"); XCTAssertFalse(first)
        try await old.introduce(name: "Ana", handle: "ana")
        let known = try await new.enter(email: "ana@example.com", code: "123456"); XCTAssertTrue(known)
        XCTAssertEqual(new.me, old.me)
        await new.signOut(); XCTAssertNil(new.me); let gone = await new.api.user; XCTAssertNil(gone)
        let back = try await new.enter(email: "ana@example.com", code: "123456"); XCTAssertTrue(back)
    }
    /// Google is asked by the app itself, never through our server's address, and only this phone and this visit can use
    /// the answer; the name it gives is where the name page starts.
    func testGoogle() async throws {
        let a = phone(FakeServer()), secret = SocialAPI.secret(), nonce = SocialAPI.secret(), url = SocialAPI.google(secret: secret, nonce: nonce, state: "s1")
        let q = Dictionary(uniqueKeysWithValues: URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!.map { ($0.name, $0.value!) })
        XCTAssertEqual(url.host(), "accounts.google.com"); XCTAssertFalse(url.absoluteString.contains("supabase"))
        XCTAssertEqual(q["redirect_uri"], SocialAPI.googleScheme + ":/signed-in"); XCTAssertEqual(q["code_challenge"]?.count, 43); XCTAssertEqual(q["nonce"]?.count, 64); XCTAssertEqual(q["state"], "s1")
        XCTAssertFalse(url.absoluteString.contains(secret)); XCTAssertFalse(url.absoluteString.contains(nonce)); XCTAssertNotEqual(secret, SocialAPI.secret())
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        XCTAssertTrue(types.contains { ($0["CFBundleURLSchemes"] as? [String])?.contains(SocialAPI.googleScheme) == true }, "the way back from Google is not this app's")
        do { _ = try await a.enter(google: "bad", secret: secret, nonce: nonce); XCTFail("a wrong answer went in") } catch {}
        do { _ = try await a.enter(google: "good", secret: secret, nonce: "short"); XCTFail("another visit's note went in") } catch {}
        let known = try await a.enter(google: "good", secret: secret, nonce: nonce); XCTAssertFalse(known)
        let given = await a.api.givenName; XCTAssertEqual(given, "Ana Ruiz")
    }
    /// Apple's note and its name go in; deleting tells Apple first, and a refusal there does not keep the account alive.
    func testApple() async throws {
        let server = FakeServer(), a = phone(server), nonce = SocialAPI.secret()
        do { _ = try await a.enter(apple: "forged", nonce: nonce, name: nil); XCTFail("a wrong note went in") } catch {}
        let known = try await a.enter(apple: "apple note", nonce: nonce, name: "Ana Ruiz"); XCTAssertFalse(known)
        let given = await a.api.givenName, way = await a.api.account.way; XCTAssertEqual(given, "Ana Ruiz"); XCTAssertEqual(way, .apple)
        XCTAssertEqual(SocialAPI.hashed("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        try await a.introduce(name: "Ana Ruiz", handle: "ana"); try await a.deleteAccount(apple: "fresh")
        XCTAssertEqual(server.left, ["fresh"]); XCTAssertNil(a.me); let gone = await a.api.user; XCTAssertNil(gone)
    }
    /// App Review goes in with a password; a wrong one says so.
    func testReview() async throws {
        let a = phone(FakeServer())
        do { _ = try await a.enter(review: "wrong"); XCTFail("a wrong password went in") } catch { XCTAssertEqual((error as? SocialError)?.words, "That password is wrong.") }
        let known = try await a.enter(review: "right"); XCTAssertFalse(known)
    }
    /// A photo leaves the phone small, square and with nothing the camera wrote into it.
    func testPhotoIsPlain() throws {
        let wide = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 700)).image { c in UIColor.green.setFill(); c.fill(CGRect(x: 0, y: 0, width: 1200, height: 700)) }
        let data = Social.square(wide), made = try XCTUnwrap(UIImage(data: data))
        XCTAssertEqual(made.size, CGSize(width: 512, height: 512)); XCTAssertLessThan(data.count, 2_097_152)
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil)), facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        XCTAssertNil(facts[kCGImagePropertyGPSDictionary])
    }
    /// The policy and the terms are in the app, with an address to write to.
    @MainActor func testWordsAreThere() {
        for page in [WordsPage.Page.privacy, .terms] {
            XCTAssertGreaterThan(page.lines.count, 12); XCTAssertTrue(page.lines.contains { $0.contains("cursive-support@googlegroups.com") })
        }
    }

    /// The whole way: two people, a friendship, a plan, an invitation, an answer, and a chat both can read.
    func testTwoPeopleTalk() async throws {
        let server = FakeServer(), maya = phone(server), eli = phone(server)
        try await maya.join(name: "Maya Lin", handle: "mayalin"); try await eli.join(name: "Eli Park", handle: "elipark")
        let found = try await maya.find("@EliPark"); XCTAssertEqual(found?.name, "Eli Park")
        try await maya.ask(try XCTUnwrap(found)); await eli.refresh()
        XCTAssertEqual(eli.asking.count, 1); XCTAssertTrue(eli.friends.isEmpty)
        try await eli.accept(eli.asking[0]); await maya.refresh()
        XCTAssertEqual(maya.friends.map(\.handle), ["elipark"]); XCTAssertEqual(eli.friends.map(\.handle), ["mayalin"])

        let plan = PlanStore.fixture()[0], shared = try await maya.share(plan)
        try await maya.invite(maya.friends.map(\.id), to: shared); await eli.refresh()
        XCTAssertEqual(eli.invitations.map(\.id), [plan.id]); XCTAssertEqual(eli.invitations.first?.host?.name, "Maya Lin")
        await maya.say("Bring a torch", in: plan.id); await eli.refresh()
        XCTAssertTrue(eli.messages(plan.id).isEmpty, "someone who has not answered reads the chat")
        try await eli.answer(.yes, to: eli.invitations[0])
        XCTAssertEqual(eli.messages(plan.id).map(\.body), ["Bring a torch"]); XCTAssertEqual(eli.unread(plan.id), 1)
        eli.seen(plan.id); XCTAssertEqual(eli.unread(plan.id), 0)
        XCTAssertTrue(PlanStore.all().contains { $0.id == plan.id }, "the plan is not on Eli's phone")
        await eli.say("  Will do  ", in: plan.id); await maya.read(plan.id)
        XCTAssertEqual(maya.messages(plan.id).map(\.body), ["Bring a torch", "Will do"]); XCTAssertEqual(maya.unread(plan.id), 1)
        try await eli.answer(.no, to: try XCTUnwrap(eli.shared(plan)))
        XCTAssertFalse(PlanStore.all().contains { $0.id == plan.id }); XCTAssertTrue(eli.messages(plan.id).isEmpty)
    }

    /// Your own plan is never lost to a friend's: not for the same sunrise, and not by opening your own link.
    func testYourOwnPlanStays() async throws {
        let server = FakeServer(), a = phone(server), b = phone(server)
        try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben")
        var mine = PlanStore.fixture()[0]; mine.id = UUID(); mine.notes = ["mine"]; PlanStore.save(mine); defer { PlanStore.remove(mine.id) }
        let theirs = PlanStore.fixture()[0], shared = try await a.share(theirs)
        let opened = try await b.open(shared.invite_code); try await b.answer(.yes, to: try XCTUnwrap(opened))
        XCTAssertTrue(PlanStore.all().contains { $0.id == mine.id }, "a friend's plan took the place of mine"); XCTAssertTrue(PlanStore.all().contains { $0.id == theirs.id })
        PlanStore.remove(theirs.id); let own = try await a.share(mine)
        try await a.answer(.no, to: own); try await a.answer(.yes, to: own)
        XCTAssertEqual(PlanStore.all().first { $0.id == mine.id }?.notes, ["mine"], "the host's own link changed the plan")
        let asked = try await a.invite([try XCTUnwrap(b.me?.id)], to: try XCTUnwrap(a.shared(theirs))); XCTAssertEqual(asked, 0)
    }

    /// After the meeting time the plan and its chat are still listed; a plan of your own for a few hours, for whoever is late.
    func testTheChatStaysOnTheWay() async throws {
        let server = FakeServer(), a = phone(server); try await a.join(name: "Ana", handle: "ana")
        let plan = PlanStore.fixture()[0]; PlanStore.save(plan); _ = try await a.share(plan)
        XCTAssertTrue(a.listed(plan.moment.addingTimeInterval(1_800)).contains { $0.id == plan.id })
        XCTAssertTrue(phone(server).listed(plan.moment.addingTimeInterval(1_800)).contains { $0.id == plan.id })
        XCTAssertFalse(phone(server).listed(plan.moment.addingTimeInterval(Social.late + 60)).contains { $0.id == plan.id })
        XCTAssertEqual(a.listed().filter { $0.id == plan.id }.count, 1)
        XCTAssertEqual(Plan.countdown(to: plan.moment, now: plan.moment.addingTimeInterval(1)), "Started")
    }

    /// A refusal that is not about this account's key keeps the account.
    func testAWrongAppKeyKeepsTheAccount() async throws {
        let server = FakeServer(), a = phone(server); server.lasts = 30
        try await a.join(name: "Ana", handle: "ana"); server.refuseRenewal = true; server.reason = "invalid_api_key"
        await a.refresh(); XCTAssertNotNil(a.me); let user = await a.api.user; XCTAssertNotNil(user)
    }

    /// The friends a member brings come free: in for their plan, not for their own, and only until a day after it.
    func testAskedAlong() async throws {
        let server = FakeServer(), a = phone(server), b = phone(server)
        try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben")
        let plan = PlanStore.fixture()[0], shared = try await a.share(plan)
        XCTAssertFalse(a.asked(), "the host is not a guest"); XCTAssertFalse(b.asked())
        let opened = try await b.open(shared.invite_code), theirs = try XCTUnwrap(opened)
        XCTAssertTrue(b.asked(), "asked, and not answered yet")
        XCTAssertTrue(b.asked(plan.moment.addingTimeInterval(80_000))); XCTAssertFalse(b.asked(plan.moment.addingTimeInterval(90_000)), "long over")
        try await b.answer(.yes, to: theirs); XCTAssertTrue(b.asked()); XCTAssertFalse(a.asked())
        try await b.answer(.no, to: theirs); XCTAssertFalse(b.asked(), "turned down")
    }

    func testAnInvitationByCode() async throws {
        let server = FakeServer(), a = phone(server), b = phone(server)
        try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben")
        let shared = try await a.share(PlanStore.fixture()[0]), again = try await a.share(PlanStore.fixture()[0])
        XCTAssertEqual(shared.id, again.id)
        let text = shared.details.message(code: shared.invite_code)
        let code = try XCTUnwrap(Social.code(in: text.split(separator: "\n").first { $0.hasPrefix("http") }.map(String.init) ?? ""))
        XCTAssertEqual(code, shared.invite_code); XCTAssertEqual(Social.code(in: "cursive://join/\(code)"), code); XCTAssertEqual(Social.code(in: " \(code) "), code)
        XCTAssertNil(Social.code(in: "hello")); XCTAssertNil(Social.code(in: "cursive://plan/run"))
        XCTAssertEqual(Social.code(in: text), code, "the whole message, pasted")
        let opened = try await b.open(code); XCTAssertEqual(opened?.answer(of: b.me?.id), .invited)
        let wrong = try await b.open("zzzzzzzzzzzz"); XCTAssertNil(wrong)
    }

    /// No connection: the message waits, marked not sent, and goes once when sent again.
    func testAMessageThatDidNotGo() async throws {
        let server = FakeServer(), a = phone(server)
        try await a.join(name: "Ana", handle: "ana"); let plan = try await a.share(PlanStore.fixture()[0])
        server.offline = true; await a.say("Hello", in: plan.id)
        let m = try XCTUnwrap(a.messages(plan.id).first); XCTAssertTrue(a.failed.contains(m.id))
        server.offline = false; await a.post(m)
        XCTAssertEqual(a.messages(plan.id).map(\.body), ["Hello"]); XCTAssertTrue(a.waiting.isEmpty); XCTAssertTrue(a.failed.isEmpty)
        // It arrived, only the answer was lost: there once, and not marked as failed.
        server.loseAnswer = true; await a.say("Twice?", in: plan.id)
        XCTAssertEqual(a.messages(plan.id).map(\.body), ["Hello", "Twice?"]); XCTAssertTrue(a.failed.isEmpty)
    }

    /// Several questions at once with an old key renew it once; a refused renewal signs out.
    func testTheKeyRenewsOnce() async throws {
        let server = FakeServer(), a = phone(server); server.lasts = 30
        try await a.join(name: "Ana", handle: "ana"); let before = server.renewals
        server.lasts = 3_600; await a.refresh()
        XCTAssertEqual(server.renewals - before, 1, "each question renewed the key for itself")
        let b = phone(server); server.lasts = 30; server.refuseRenewal = true
        do { try await b.join(name: "Ben", handle: "ben"); XCTFail("went on without a key") } catch {}
        await b.refresh(); XCTAssertNil(b.me); let user = await b.api.user; XCTAssertNil(user)
    }

    func testTheAccountComesBackAndCanGo() async throws {
        let server = FakeServer(), vault = UUID().uuidString, a = phone(server, vault: vault)
        try await a.join(name: "Ana", handle: "ana")
        let again = phone(server, vault: vault); XCTAssertNil(again.me); await again.refresh(); XCTAssertEqual(again.me?.handle, "ana")
        try await again.deleteAccount(); XCTAssertNil(again.me); XCTAssertNil(Vault.read(vault))
        let b = phone(server); try await b.join(name: "Ana", handle: "ana2")
        let c = phone(server)
        do { try await c.join(name: "C", handle: "ana2"); XCTFail("two of one username") } catch { XCTAssertEqual((error as? SocialError)?.words, "That username is taken.") }
    }

    /// The host moves the plan and the guest's copy follows; a guest cannot move it.
    func testMovingAPlan() async throws {
        let server = FakeServer(), a = phone(server), b = phone(server)
        try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben")
        let plan = PlanStore.fixture()[0], shared = try await a.share(plan)
        let opened = try await b.open(shared.invite_code); try await b.answer(.yes, to: try XCTUnwrap(opened))
        let later = plan.moved(to: plan.moment + 86_400, hours: [])
        try await b.move(later); await a.refresh()
        XCTAssertEqual(a.shared(plan)?.details.moment.timeIntervalSince(plan.moment) ?? 99, 0, accuracy: 1, "a guest moved it")
        try await a.move(later); await b.refresh()
        XCTAssertEqual(b.shared(plan)?.details.moment.timeIntervalSince(later.moment) ?? 99, 0, accuracy: 1)
        XCTAssertEqual(PlanStore.all().first { $0.id == plan.id }?.moment.timeIntervalSince(later.moment) ?? 99, 0, accuracy: 1)
        XCTAssertTrue(a.mayMove(plan)); XCTAssertFalse(b.mayMove(plan))
    }

    // MARK: Cancelling

    /// A plan nobody was asked to leaves this phone, with all that was kept for it; the server is not needed.
    func testCancelAPlanOfYourOwn() async throws {
        let server = FakeServer(); var hushed: [String] = []
        let a = phone(server) { hushed += $0 }; try await a.join(name: "Ana", handle: "ana")
        let plan = PlanStore.fixture()[0], other = PlanStore.fixture()[1]
        PlanStore.save(plan); PlanStore.save(other); a.savedToCalendar(plan)
        XCTAssertTrue(a.inCalendar(plan)); XCTAssertFalse(a.inCalendar(other)); XCTAssertTrue(a.mayMove(plan)); XCTAssertFalse(a.isShared(plan))
        server.offline = true
        try await a.cancel(plan)
        XCTAssertFalse(has(plan)); XCTAssertTrue(has(other)); XCTAssertEqual(a.listed().filter { [plan.id, other.id].contains($0.id) }.map(\.id), [other.id])
        XCTAssertFalse(a.inCalendar(plan)); XCTAssertEqual(Set(hushed), [TripWatch.id(plan.id), "chat \(plan.id)", "invite \(plan.id)"])
    }

    /// The host calls it off: neither the server nor the host's phone has anything of it. The friend's next look finds it
    /// gone, says so until it has been read, also after a start, and lets a guest in that long.
    func testTheHostCallsItOff() async throws {
        let server = FakeServer(), vault = UUID().uuidString, suite = "test " + UUID().uuidString; var hushed: [String] = []
        let a = phone(server), b = phone(server, vault: vault, suite: suite) { hushed += $0 }
        try await a.join(name: "Ana Ruiz", handle: "ana"); try await b.join(name: "Ben", handle: "ben")
        let plan = PlanStore.fixture()[0]; PlanStore.save(plan); try await bring(b, to: plan, of: a)
        await a.say("Bring a torch", in: plan.id); await b.refresh()
        XCTAssertEqual(b.messages(plan.id).count, 1); XCTAssertTrue(a.isShared(plan)); XCTAssertEqual(b.calledOff, [])

        try await a.cancel(plan)
        XCTAssertNil(a.shared(plan)); XCTAssertTrue(a.messages(plan.id).isEmpty); XCTAssertFalse(has(plan)); XCTAssertFalse(a.listed().contains { $0.id == plan.id })
        await a.refresh(); XCTAssertNil(a.shared(plan), "the server still has it"); XCTAssertEqual(a.calledOff, [], "the host is told of their own plan")

        putBack(plan); await b.refresh()
        let line = try XCTUnwrap(b.calledOff.first); XCTAssertEqual(b.calledOff.count, 1)
        XCTAssertEqual(line.place, plan.placeName); XCTAssertEqual(line.host, "Ana"); XCTAssertEqual(line.moment.timeIntervalSince(plan.moment), 0, accuracy: 1)
        XCTAssertEqual(line.words, "\(plan.called) is off.")
        XCTAssertFalse(has(plan)); XCTAssertFalse(b.listed().contains { $0.id == plan.id }); XCTAssertTrue(b.messages(plan.id).isEmpty); XCTAssertTrue(hushed.contains(TripWatch.id(plan.id)))
        XCTAssertFalse(b.mayMove(plan), "a ticket still open would offer to cancel it")
        await b.refresh(); XCTAssertEqual(b.calledOff.count, 1, "said twice"); XCTAssertEqual(phone(server, vault: vault, suite: suite).calledOff, [line])
        XCTAssertTrue(b.asked(), "the prices would hide that it is off")
        b.putAway(line); XCTAssertEqual(b.calledOff, []); XCTAssertFalse(b.asked())
        await b.refresh(); XCTAssertEqual(b.calledOff, [], "said again after it was read")
    }

    /// No connection, or a server that says no: the plan, its chat and its friends are all still there. With its list not
    /// here either, the server is asked all the same.
    func testCancellingThatFails() async throws {
        let server = FakeServer(), vault = UUID().uuidString, suite = "test " + UUID().uuidString, a = phone(server, vault: vault, suite: suite)
        try await a.join(name: "Ana", handle: "ana")
        let plan = PlanStore.fixture()[0]; PlanStore.save(plan); try await a.share(plan); await a.say("Hello", in: plan.id)
        func fails(_ phone: Social, _ why: SocialError) async {
            do { try await phone.cancel(plan); XCTFail("only this phone knows it is off") } catch { XCTAssertEqual(error as? SocialError, why) }
            XCTAssertTrue(has(plan)); XCTAssertTrue(phone.listed().contains { $0.id == plan.id }); XCTAssertTrue(phone.isShared(plan)); XCTAssertTrue(phone.mayMove(plan))
        }
        server.offline = true; await fails(a, .offline)
        server.offline = false; server.refuse = ["DELETE plans"]; await fails(a, .server)
        XCTAssertEqual(a.messages(plan.id).count, 1); XCTAssertNotNil(a.shared(plan))
        // Started with no connection.
        server.refuse = []; server.offline = true
        let again = phone(server, vault: vault, suite: suite); await again.refresh(); XCTAssertNil(again.shared(plan)); await fails(again, .offline)
        server.offline = false; try await again.cancel(plan); XCTAssertFalse(has(plan))
        await a.refresh(); XCTAssertNil(a.shared(plan), "the server still has it")
    }

    /// The server answers the same for a plan of another account, and leaves it there: that is no cancelling.
    func testCancellingFromAnotherAccount() async throws {
        let server = FakeServer(), a = phone(server); try await a.join(name: "Ana", handle: "ana", email: "ana@example.com")
        let plan = PlanStore.fixture()[0]; PlanStore.save(plan); try await a.share(plan)
        func fails() async {
            do { try await a.cancel(plan); XCTFail("the friends still have it") } catch { XCTAssertTrue((error as? SocialError)?.words.contains("still have this plan") == true) }
            XCTAssertTrue(has(plan))
        }
        await a.signOut(); await fails()
        try await a.join(name: "Cleo", handle: "cleo"); await a.refresh(); await fails(); await a.signOut()
        let back = try await a.enter(email: "ana@example.com", code: "123456"); XCTAssertTrue(back); XCTAssertNotNil(a.shared(plan))
        try await a.cancel(plan); XCTAssertFalse(has(plan)); await a.refresh(); XCTAssertNil(a.shared(plan))
    }

    /// Somebody else's plan is left, not cancelled: the others keep it, and nothing says it is off.
    func testLeavingAFriendsPlan() async throws {
        let server = FakeServer(), a = phone(server), b = phone(server)
        try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben")
        let plan = PlanStore.fixture()[0]; try await bring(b, to: plan, of: a); XCTAssertTrue(has(plan))
        try await b.cancel(plan); XCTAssertFalse(has(plan)); XCTAssertNil(b.shared(plan)); XCTAssertFalse(b.asked())
        await b.refresh(); XCTAssertEqual(b.calledOff, [])
        await a.refresh(); XCTAssertEqual(a.shared(plan)?.answer(of: b.me?.id), .no)
    }

    /// Not off: a plan that was over before it was cancelled, and one the server's list leaves out only for its age.
    func testAPlanThatIsOverIsNotOff() async throws {
        let server = FakeServer(), a = phone(server), b = phone(server)
        try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben")
        var soon = PlanStore.fixture()[0]; soon.moment = .now + 3; try await bring(b, to: soon, of: a)
        try await Task.sleep(for: .seconds(3))
        try await a.cancel(soon); putBack(soon); await b.refresh()
        XCTAssertNil(b.shared(soon)); XCTAssertEqual(b.calledOff, []); XCTAssertTrue(has(soon))
        let old = PlanStore.fixture()[1]; try await bring(b, to: old, of: a)
        try await a.move(old.moved(to: .now - 2 * 86_400, hours: [])); await b.refresh()
        XCTAssertNil(b.shared(old)); XCTAssertEqual(b.calledOff, []); XCTAssertTrue(has(old))
    }

    /// A list that did not come says nothing of a plan, nor does one whose gap the server would not explain.
    func testNothingIsOffWithoutAnAnswer() async throws {
        let server = FakeServer(), a = phone(server), b = phone(server)
        try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben")
        let plan = PlanStore.fixture()[0]; try await bring(b, to: plan, of: a); try await a.cancel(plan); putBack(plan)
        func stays(_ why: String) async { await b.refresh(); XCTAssertEqual(b.calledOff, [], why); XCTAssertTrue(has(plan), why); XCTAssertTrue(b.asked(), why) }
        server.offline = true; await stays("no connection"); server.offline = false
        server.refuse = ["GET plans"]; await stays("no list")
        server.refuse = ["GET plan_members"]; await stays("the gap is not explained")
        server.refuse = []; await b.refresh(); XCTAssertEqual(b.calledOff.map(\.id), [plan.id]); XCTAssertFalse(has(plan))
    }

    /// Signed out, or signed in as someone who was never asked, no plan is missed. The one who was asked hears it when
    /// they are back.
    func testOnlyTheirOwnAccountHearsIt() async throws {
        let server = FakeServer(), a = phone(server), b = phone(server)
        try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben", email: "ben@example.com")
        let plan = PlanStore.fixture()[0]; try await bring(b, to: plan, of: a)
        await b.signOut(); try await a.cancel(plan); putBack(plan)
        await b.refresh(); XCTAssertEqual(b.calledOff, []); XCTAssertTrue(has(plan))
        try await b.join(name: "Cleo", handle: "cleo"); await b.refresh(); XCTAssertEqual(b.calledOff, []); XCTAssertTrue(has(plan)); await b.signOut()
        let back = try await b.enter(email: "ben@example.com", code: "123456"); XCTAssertTrue(back)
        XCTAssertEqual(b.calledOff.map(\.place), [plan.placeName]); XCTAssertFalse(has(plan))
    }

    /// Said no on another phone of theirs: it goes from this one too, and is not called off.
    func testNoOnAnotherPhone() async throws {
        let server = FakeServer(), a = phone(server), one = phone(server), two = phone(server)
        try await a.join(name: "Ana", handle: "ana"); try await one.join(name: "Ben", handle: "ben", email: "ben@example.com")
        let plan = PlanStore.fixture()[0]; try await bring(one, to: plan, of: a)
        let known = try await two.enter(email: "ben@example.com", code: "123456"); XCTAssertTrue(known); XCTAssertNotNil(two.shared(plan))
        try await one.answer(.no, to: try XCTUnwrap(one.shared(plan))); putBack(plan)
        await two.refresh(); XCTAssertNil(two.shared(plan)); XCTAssertFalse(has(plan)); XCTAssertEqual(two.calledOff, [])
    }

    /// The host blocks someone: for them the plan is off, and nothing says more. Asked again, it is not off after all.
    func testBlockedOutOfAPlan() async throws {
        let server = FakeServer(), a = phone(server), b = phone(server)
        try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben")
        let plan = PlanStore.fixture()[0]; try await bring(b, to: plan, of: a); let ben = try XCTUnwrap(b.me), code = try XCTUnwrap(a.shared(plan)?.invite_code)
        try await a.block(ben); XCTAssertNotNil(a.shared(plan))
        await b.refresh(); XCTAssertEqual(b.calledOff.map(\.words), ["\(plan.called) is off."]); XCTAssertFalse(has(plan))
        try await a.unblock(ben); _ = try await b.open(code)
        XCTAssertEqual(b.calledOff, []); XCTAssertEqual(b.invitations.map(\.id), [plan.id])
    }

    /// A list asked for before the plan was cancelled, and answered after: it does not bring the plan back.
    func testALateListDoesNotBringItBack() async throws {
        let server = FakeServer(), gate = Gate("GET", "/plans"), a = phone(server, gate: gate); try await a.join(name: "Ana", handle: "ana")
        let plan = PlanStore.fixture()[0]; PlanStore.save(plan); try await a.share(plan)
        await gate.arm()
        let late = Task { await a.refresh() }
        await gate.holds(); try await a.cancel(plan); XCTAssertNil(a.shared(plan))
        await gate.letGo(); await late.value
        XCTAssertNil(a.shared(plan), "the late list put it back"); XCTAssertFalse(a.isShared(plan))
    }

    func testWhatFriendsGet() {
        var plan = PlanStore.fixture()[0]
        plan.drive = [[37.1, -122.1]]; plan.driveMinutes = 40; plan.crew = [Person(id: "1", name: "Mum", phone: "555")]
        plan.steps = [.init(time: .now, title: "Leave", detail: "From home"), .init(time: .now, title: "Arrive", detail: "")]
        let p = plan.forFriends
        XCTAssertTrue(p.drive.isEmpty); XCTAssertNil(p.driveMinutes); XCTAssertTrue(p.crew.isEmpty); XCTAssertNil(p.shot); XCTAssertEqual(p.steps.map(\.title), ["Arrive"])
    }
    func testWords() {
        XCTAssertEqual(Social.handle("@Maya Lin!"), "mayalin"); XCTAssertEqual(Social.handle("José"), "jos")
        XCTAssertTrue(Kindness.clean("chinks in the rock, spices, Scunthorpe")); XCTAssertFalse(Kindness.clean("KYS"))
        XCTAssertEqual(Kindness.mild("ok kys now"), "ok ••• now")
    }

    /// A code typed on an Arabic, Persian or Hindi keypad is the one that was sent.
    func testTheCodeInAnyDigits() {
        for typed in ["482013", "٤٨٢٠١٣", "۴۸۲۰۱۳", "४८२०१३", " 482 013 ", "4820139"] { XCTAssertEqual(Social.digits(typed), "482013", typed) }
        XCTAssertEqual(Social.digits("abc"), ""); XCTAssertEqual(Social.digits("4820 1396 5", most: 8), "48201396", "an emailed code can have eight")
    }

    /// Moved or called off by the host while the friend is not looking: both are something to be told of.
    func testAChangeIsToldOf() async throws {
        let server = FakeServer(), a = phone(server), b = phone(server)
        try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben")
        let plan = PlanStore.fixture()[0]; PlanStore.save(plan); try await bring(b, to: plan, of: a)
        await b.refresh(); XCTAssertTrue(b.changed().isEmpty)
        let later = plan.moved(to: plan.moment + 86_400, hours: []); try await a.move(later); await b.refresh()
        // Looked at in the app in between: it is still told, once, and stays on Plans until it was read.
        await b.refresh(); XCTAssertEqual(b.changed().map(\.words), ["New time: \(PlanWords.when(later))."])
        b.told(plan.id); await b.refresh(); XCTAssertTrue(b.changed().isEmpty, "told twice"); XCTAssertEqual(b.moved.map(\.id), [plan.id])
        b.putAway(b.moved[0]); await b.refresh(); XCTAssertTrue(b.moved.isEmpty)
        try await a.cancel(later); putBack(later); await b.refresh()
        XCTAssertEqual(b.changed().map(\.words), b.calledOff.map(\.words)); XCTAssertEqual(b.calledOff.count, 1)
    }

    /// A message the server will not have says why; one that only met a server in trouble does not.
    func testARefusedMessageSaysWhy() async throws {
        let server = FakeServer(), a = phone(server)
        try await a.join(name: "Ana", handle: "ana"); let plan = try await a.share(PlanStore.fixture()[0])
        server.refuse = ["POST messages"]; server.says = "not allowed here"; await a.say("Hello", in: plan.id)
        let m = try XCTUnwrap(a.messages(plan.id).first); XCTAssertTrue(a.failed.contains(m.id)); XCTAssertEqual(a.refused[m.id], "That has words we do not allow.")
        server.says = "down"; await a.post(m); XCTAssertTrue(a.failed.contains(m.id)); XCTAssertNil(a.refused[m.id])
    }

    /// What was read or opened in the app does not stay in Notification Centre.
    func testWhatWasReadIsTakenBack() async throws {
        let server = FakeServer(); var hushed: [String] = []
        let a = phone(server), b = phone(server) { hushed += $0 }
        try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben")
        let plan = PlanStore.fixture()[0]; try await bring(b, to: plan, of: a); XCTAssertEqual(hushed, ["invite \(plan.id)"])
        await a.say("Bring a torch", in: plan.id); await b.refresh(); b.seen(plan.id); b.seen(plan.id)
        XCTAssertEqual(hushed, ["invite \(plan.id)", "chat \(plan.id)"])
    }

    /// An older photo that a lost connection left behind goes with the account; nobody else's does.
    func testEveryPhotoGoesWithTheAccount() async throws {
        let server = FakeServer(), a = phone(server); try await a.join(name: "Ana", handle: "ana")
        let folder = try XCTUnwrap(a.me?.id).uuidString.lowercased(); server.photos = [folder + "/a.jpg", folder + "/b.jpg", "other/c.jpg"]
        try await a.deleteAccount(); XCTAssertEqual(server.photos, ["other/c.jpg"]); XCTAssertNil(a.me)
    }

    /// The privacy manifest names all that is kept with an account: the home town, the meeting address and the friends too.
    func testPrivacyManifest() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let all = try XCTUnwrap(NSDictionary(contentsOf: url)?["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        let kinds = Set(all.compactMap { ($0["NSPrivacyCollectedDataType"] as? String)?.replacingOccurrences(of: "NSPrivacyCollectedDataType", with: "") })
        XCTAssertEqual(kinds, ["Name", "EmailAddress", "UserID", "EmailsOrTextMessages", "PhotosorVideos", "OtherUserContent", "CoarseLocation", "PhysicalAddress", "Contacts"])
    }

    /// Whoever stops at the name has an account too, and it can be deleted without one. (SocialTests)
    func testDeletedBeforeTheName() async throws {
        let server = FakeServer(), a = phone(server)
        let known = try await a.enter(apple: "apple note", nonce: SocialAPI.secret(), name: nil); XCTAssertFalse(known); XCTAssertNil(a.me)
        try await a.deleteAccount(apple: "fresh")
        XCTAssertEqual(server.left, ["fresh"]); let gone = await a.api.user; XCTAssertNil(gone)
    }

    // In SocialTests.swift, before "// MARK: Cancelling"
    /// A calendar entry keeps the time it was saved with: moved, the ticket has to say so until it is added again.
    func testTheCalendarStillHasTheOldTime() async throws {
        let a = phone(FakeServer()), plan = PlanStore.fixture()[0]
        XCTAssertFalse(a.calendarIsOld(plan)); a.savedToCalendar(plan); XCTAssertTrue(a.inCalendar(plan)); XCTAssertFalse(a.calendarIsOld(plan))
        let later = plan.moved(to: plan.moment + 86_400, hours: [])
        XCTAssertTrue(a.calendarIsOld(later)); a.savedToCalendar(later); XCTAssertFalse(a.calendarIsOld(later))
    }

    // In CursiveTests/SocialTests.swift (SocialTests), before testTheAccountComesBackAndCanGo; needs the three FakeServer changes above
    /// The phone's clock is set back: it thinks the key is good, the server does not. Renewed once, and the question goes again.
    func testAKeyTheServerRefusesIsRenewed() async throws {
        let server = FakeServer(), a = phone(server); server.lasts = 3 * 3_600
        try await a.join(name: "Ana", handle: "ana"); let before = server.renewals
        server.stale = true
        let me = try await a.find("ana")
        XCTAssertEqual(me?.handle, "ana"); XCTAssertEqual(server.renewals - before, 1)
        // Refused with the new key too: said, not asked for ever.
        server.stale = true; server.staysStale = true
        do { _ = try await a.find("ana"); XCTFail("an answer without a key") } catch { XCTAssertEqual(error as? SocialError, .server) }
        XCTAssertEqual(server.renewals - before, 2)
    }

    /// Not sent, and the app closed: the message is still there at the next start, and goes by itself once, when there is a connection.
    func testAnUnsentMessageOutlivesTheApp() async throws {
        let server = FakeServer(), vault = UUID().uuidString, suite = "test " + UUID().uuidString, a = phone(server, vault: vault, suite: suite)
        try await a.join(name: "Ana", handle: "ana"); let plan = try await a.share(PlanStore.fixture()[0])
        server.offline = true; await a.say("20 min late", in: plan.id)
        let again = phone(server, vault: vault, suite: suite); XCTAssertEqual(again.messages(plan.id).map(\.body), ["20 min late"]); XCTAssertEqual(again.failed.count, 1)
        await again.refresh(); XCTAssertEqual(again.failed.count, 1, "no longer said to be unsent")
        server.offline = false; await again.refresh(); await again.refresh()
        XCTAssertEqual(again.messages(plan.id).map(\.body), ["20 min late"]); XCTAssertTrue(again.waiting.isEmpty); XCTAssertTrue(again.failed.isEmpty)
        XCTAssertTrue(phone(server, vault: vault, suite: suite).waiting.isEmpty)
    }

    /// Two phones of one person: what was moved or cancelled on one is so on the other, which keeps its drive and says nothing.
    func testYourOtherPhoneFollows() async throws {
        let server = FakeServer(), one = phone(server), two = phone(server)
        try await one.join(name: "Ana", handle: "ana", email: "ana@example.com")
        var plan = PlanStore.fixture()[0]; plan.driveMinutes = 40; PlanStore.save(plan); try await one.share(plan)
        let known = try await two.enter(email: "ana@example.com", code: "123456"); XCTAssertTrue(known)
        let later = plan.moved(to: plan.moment + 86_400, hours: []); try await two.move(later)
        // Each phone has its own file: this one still has the old time.
        PlanStore.save(plan); await one.refresh()
        let have = try XCTUnwrap(one.listed().first { $0.id == plan.id })
        XCTAssertEqual(have.moment.timeIntervalSince(later.moment), 0, accuracy: 1); XCTAssertEqual(have.driveMinutes, 40)
        try await two.cancel(have); PlanStore.save(have); await one.refresh()
        XCTAssertFalse(has(plan)); XCTAssertFalse(one.isShared(plan)); XCTAssertEqual(one.calledOff, [])
    }

    /// The account is deleted: a plan it shared is the phone's own again and can be cancelled; a friend's is gone. Signed out only, moving it says why not.
    func testPlansAfterTheAccountIsDeleted() async throws {
        let server = FakeServer(), a = phone(server), b = phone(server)
        try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben")
        let theirs = PlanStore.fixture()[1]; try await bring(a, to: theirs, of: b)
        let plan = PlanStore.fixture()[0]; PlanStore.save(plan); try await a.share(plan); XCTAssertTrue(a.isShared(plan)); XCTAssertTrue(has(theirs))
        try await a.deleteAccount()
        XCTAssertTrue(has(plan)); XCTAssertFalse(a.isShared(plan)); XCTAssertFalse(has(theirs))
        try await a.join(name: "Ana", handle: "ana2"); await a.refresh(); XCTAssertFalse(a.asked())
        try await a.move(plan.moved(to: plan.moment + 86_400, hours: [])); try await a.cancel(plan); XCTAssertFalse(has(plan))
        PlanStore.save(plan); try await a.share(plan); await a.signOut()
        do { try await a.move(plan); XCTFail("moved on this phone only") } catch { XCTAssertTrue((error as? SocialError)?.words.contains("still have this plan") == true) }
    }

    /// No connection at the first start after a new install: that is no answer, and never "new here".
    func testNoAnswerIsNotANewPerson() async throws {
        let server = FakeServer(), vault = UUID().uuidString; try await phone(server, vault: vault).join(name: "Ana", handle: "ana_ruiz")
        let again = phone(server, vault: vault); server.offline = true
        do { _ = try await again.known(); XCTFail("asked for a new name") } catch { XCTAssertEqual(error as? SocialError, .offline) }
        server.offline = false; let known = try await again.known(); XCTAssertTrue(known); XCTAssertEqual(again.me?.handle, "ana_ruiz")
    }

    /// Both asked: whoever comes second accepts. At the very same moment the server has two, and each is a friend once, and goes at once.
    func testTwoWhoAskEachOther() async throws {
        let server = FakeServer(), a = phone(server), b = phone(server)
        try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben")
        let ana = try XCTUnwrap(a.me), ben = try XCTUnwrap(b.me)
        try await a.ask(ben); try await b.ask(ana); XCTAssertEqual(b.friends, [ana]); XCTAssertEqual(b.friendships.count, 1)
        try await b.api.call("friendships", "POST", ["requester": ben.id, "addressee": ana.id])
        await a.refresh(); XCTAssertEqual(a.friendships.count, 2); XCTAssertEqual(a.friends, [ben]); XCTAssertTrue(a.asking.isEmpty)
        try await a.accept(try XCTUnwrap(a.friendships.first { $0.status == "pending" })); XCTAssertEqual(a.friends, [ben])
        try await a.remove(ben); XCTAssertTrue(a.friendships.isEmpty); await b.refresh(); XCTAssertTrue(b.friends.isEmpty)
    }

    /// A plan this version cannot read is left out alone; its link does not say that the invitation is over.
    func testAPlanThatCannotBeRead() async throws {
        struct Odd: Encodable { var id = UUID(), owner: UUID, starts_at = Date.now + 86_400, details = ["kind": "ridge"] }
        let server = FakeServer(), a = phone(server), b = phone(server)
        try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben")
        try await a.api.call("plans", "POST", Odd(owner: try XCTUnwrap(a.me?.id)))
        do { _ = try await b.open("aB3_defghi-1"); XCTFail("said to be over") } catch { XCTAssertEqual(error as? SocialError, .server) }
        let plan = PlanStore.fixture()[0]; try await b.share(plan); XCTAssertEqual(b.plans.map(\.id), [plan.id])
        await b.refresh(); XCTAssertEqual(b.plans.map(\.id), [plan.id]); XCTAssertEqual(b.calledOff, [])
    }

    /// One of those chosen has come by the link since the page was opened: the other is asked all the same.
    func testAskingWhereOneIsAlreadyIn() async throws {
        let server = FakeServer(), a = phone(server), b = phone(server), c = phone(server)
        try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben"); try await c.join(name: "Cy", handle: "cy")
        let ben = try XCTUnwrap(b.me), cy = try XCTUnwrap(c.me)
        for (p, friend) in [(ben, b), (cy, c)] { try await a.ask(p); await friend.refresh(); try await friend.accept(friend.asking[0]) }
        let shared = try await a.share(PlanStore.fixture()[0]); _ = try await b.open(shared.invite_code)
        let asked = try await a.invite([ben.id, cy.id], to: shared); XCTAssertEqual(asked, 1)
        await c.refresh(); XCTAssertEqual(c.invitations.map(\.id), [shared.id])
    }

    /// Signed out from another phone: nothing of the old account is left for whoever signs in next.
    func testTheNextPersonSeesNothing() async throws {
        let server = FakeServer(); var hushed: [String] = []
        let a = phone(server), b = phone(server) { hushed += $0 }; server.lasts = 30
        try await a.join(name: "Ana", handle: "ana"); try await b.join(name: "Ben", handle: "ben")
        let off = PlanStore.fixture()[0], plan = PlanStore.fixture()[1]
        try await bring(b, to: off, of: a); try await a.cancel(off); await b.refresh(); XCTAssertEqual(b.calledOff.count, 1)
        try await b.share(plan); try await b.block(try XCTUnwrap(a.me)); XCTAssertEqual(b.blocked.count, 1); hushed = []
        server.refuseRenewal = true; await b.refresh(); XCTAssertNil(b.me)
        XCTAssertEqual(b.blocked, []); XCTAssertEqual(b.calledOff, []); XCTAssertTrue(b.friendships.isEmpty); XCTAssertTrue(hushed.contains("chat \(plan.id)"))
    }
    /// The same when iOS has only woken the app and no plan is loaded: what was said before is taken back by its marks.
    func testNoticesGoWithTheAccountAfterANewStart() async throws {
        let server = FakeServer(), vault = UUID().uuidString, suite = "test " + UUID().uuidString; var hushed: [String] = []
        let a = phone(server, vault: vault, suite: suite); server.lasts = 30; try await a.join(name: "Ana", handle: "ana")
        let chat = UUID(), asked = UUID(), off = UUID(), d = try XCTUnwrap(UserDefaults(suiteName: suite))
        d.set(UUID().uuidString, forKey: "told \(chat)"); d.set(true, forKey: "asked \(asked)"); d.set(true, forKey: "off \(off)")
        let woken = phone(server, vault: vault, suite: suite) { hushed += $0 }; server.refuseRenewal = true
        XCTAssertTrue(woken.plans.isEmpty); await woken.refresh(); XCTAssertNil(woken.me)
        for id in ["chat \(chat)", "invite \(asked)", "invite \(off)"] { XCTAssertTrue(hushed.contains(id), id) }
    }
    /// What a notice says: a stranger with a friend's name stands there by the username too, and behind the lock nobody is named.
    func testWhatANoticeSays() async throws {
        let server = FakeServer(), suite = "test " + UUID().uuidString, a = phone(server), b = phone(server, suite: suite), d = try XCTUnwrap(UserDefaults(suiteName: suite))
        try await a.join(name: "Maya Lin", handle: "mayalin"); try await b.join(name: "Ben", handle: "ben")
        let shared = try await a.share(PlanStore.fixture()[0]); _ = try await b.open(shared.invite_code)
        await a.say("New meeting point", in: shared.id); await b.refresh()
        XCTAssertEqual(b.outside(try XCTUnwrap(b.invitations.first)), "Maya Lin (@mayalin) asked you along.")
        // The chat is only for those who said yes.
        XCTAssertTrue(b.messages(shared.id).isEmpty); try await b.answer(.yes, to: try XCTUnwrap(b.invitations.first)); await b.refresh()
        let plan = try XCTUnwrap(b.plans.first { $0.id == shared.id }), last = try XCTUnwrap(b.messages(shared.id).last)
        XCTAssertEqual(b.outside(last, in: plan), "Maya Lin (@mayalin): New meeting point")
        d.set(true, forKey: Lock.key)
        XCTAssertFalse(b.outside(last, in: plan).contains("Maya")); XCTAssertFalse(b.outside(last, in: plan).contains("meeting")); XCTAssertEqual(b.outside(plan), "A friend asked you along.")
    }
    /// Somebody closed the app at the page that asks for the name. Whoever types their own address there next, and then a
    /// wrong code, is not in the first one's account; nor is somebody whose account wants a second code.
    func testAHalfDoneSignInIsNobodysDoor() async throws {
        let server = FakeServer(), vault = UUID().uuidString, first = phone(server, vault: vault); _ = try await first.enter(email: "ana@example.com", code: "123456")
        let ana = await first.api.user; XCTAssertNotNil(ana)
        let here = phone(server, vault: vault); try await here.sendCode(to: "ben@example.com")
        do { _ = try await here.enter(email: "ben@example.com", code: "999999"); XCTFail("in with a wrong code") } catch {}
        let user = await here.api.user; XCTAssertNil(user, "a wrong code goes on in the account of the one before")

        let old = phone(server), email = "cy@example.com"; try await old.join(name: "Cy", handle: "cy", email: email); try await old.finishSecond(try await old.beginSecond(), code: "654321")
        let shared = UUID().uuidString, dana = phone(server, vault: shared); _ = try await dana.enter(email: "dana@example.com", code: "123456")
        let cy = phone(server, vault: shared); do { _ = try await cy.enter(email: email, code: "123456"); XCTFail("in with one step") } catch let e as SocialError { XCTAssertEqual(e, .second) }
        let who = await cy.api.user; XCTAssertNil(who, "half way in, and in the other one's account")
    }
    /// The app was still opening the account from before when somebody else asked for a code here. The old account's new key
    /// comes after that: it is nobody's, is not kept for the next start, and no name comes with it.
    func testALateKeyIsNobodys() async throws {
        let server = FakeServer(), gate = Gate("POST", "grant_type=refresh_token"), vault = UUID().uuidString; server.lasts = 30
        try await phone(server, vault: vault).join(name: "Ana", handle: "ana")
        let here = phone(server, vault: vault, gate: gate), ana = await here.api.user; XCTAssertNotNil(ana); XCTAssertNotNil(Vault.read(vault))
        await gate.arm()
        let late = Task { try? await here.known() }
        await gate.holds(); try await here.sendCode(to: "ben@example.com")
        await gate.letGo(); let known = await late.value
        XCTAssertNil(known, "an answer about the one before")
        let user = await here.api.user; XCTAssertNil(user, "signed in as the one before"); XCTAssertNil(Vault.read(vault), "signed in as the one before at the next start"); XCTAssertNil(here.me)
        // Whoever asked for the code goes in, as themselves.
        let friend = try await here.enter(email: "ben@example.com", code: "123456"), ben = await here.api.user
        XCTAssertFalse(friend); XCTAssertNotNil(ben); XCTAssertNotEqual(ben, ana); XCTAssertNil(here.me)
    }
    /// As late, but somebody else is in by then, whether the door or the app's start was asking about the one before: that the
    /// old key is refused does not put them out, and they do not go by the old name.
    func testWhatComesLateLeavesTheNextOneAlone() async throws {
        for (refused, start) in [(true, true), (true, false), (false, true), (false, false)] {
            let server = FakeServer(), gate = refused ? Gate("POST", "grant_type=refresh_token") : Gate("GET", "/profiles"), vault = UUID().uuidString; server.lasts = 30
            try await phone(server, vault: vault).join(name: "Ana", handle: "ana")
            let here = phone(server, vault: vault, gate: gate); server.refuseRenewal = refused; await gate.arm()
            let late = Task { if start { await here.refresh() } else { _ = try? await here.known() } }
            await gate.holds(); server.refuseRenewal = false; server.lasts = 3_600
            _ = try await here.enter(email: "ben@example.com", code: "123456"); let ben = await here.api.user; XCTAssertNotNil(ben)
            await gate.letGo(); await late.value
            let user = await here.api.user; XCTAssertEqual(user, ben, "put out by the key of the one before"); XCTAssertNil(here.me, "under the name of the one before")
        }
    }
    /// Photos that a lost connection left behind go before a new one is sent: the server takes ten. The one in use stays until then.
    func testLeftoversGoBeforeANewPhoto() async throws {
        let server = FakeServer(), a = phone(server); try await a.join(name: "Ana", handle: "ana")
        let folder = try XCTUnwrap(a.me?.id).uuidString.lowercased(); server.photos = Set((0..<10).map { "\(folder)/\($0).jpg" } + ["other/c.jpg"])
        try await a.setFace(UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { $0.fill(CGRect(x: 0, y: 0, width: 40, height: 40)) })
        XCTAssertEqual(server.photos, ["other/c.jpg", try XCTUnwrap(a.me?.avatar_path)])
    }

    /// The server counts code points: what a field lets through fits there, no sign is cut in two, and a long message goes in parts.
    func testLengthsAsTheServerCounts() async throws {
        let family = "👨‍👩‍👧‍👦"; XCTAssertEqual(family.count, 1); XCTAssertEqual(String(repeating: family, count: 8).cut(40), String(repeating: family, count: 5))
        XCTAssertEqual("Ana Ruiz".cut(40), "Ana Ruiz"); XCTAssertEqual(String(repeating: "a", count: 50).cut(40).count, 40)
        let a = phone(FakeServer()); try await a.join(name: "Ana", handle: "ana"); let plan = try await a.share(PlanStore.fixture()[0])
        let long = String(repeating: "नमस्ते", count: 500); await a.say(long, in: plan.id)
        let said = a.messages(plan.id).map(\.body); XCTAssertEqual(said.joined(), long); XCTAssertGreaterThan(said.count, 1)
        XCTAssertTrue(said.allSatisfy { $0.unicodeScalars.count <= 2_000 })
    }

    /// Moved on another phone: this one keeps the verdict the new hour was chosen with, since without it no warning comes.
    func testWhatFollowsKeepsItsForecast() async throws {
        let server = FakeServer(), one = phone(server), two = phone(server)
        try await one.join(name: "Ana", handle: "ana", email: "ana@example.com")
        var plan = PlanStore.fixture()[0]; plan.driveMinutes = 40; plan.chance = .good; plan.weather = "Old"; PlanStore.save(plan); try await one.share(plan)
        _ = try await two.enter(email: "ana@example.com", code: "123456")
        var later = plan.moved(to: plan.moment + 86_400, hours: []); later.chance = .good; later.weather = "New"; try await two.move(later)
        PlanStore.save(plan); await one.refresh()
        let have = try XCTUnwrap(PlanStore.all().first { $0.id == plan.id })
        XCTAssertEqual(have.moment.timeIntervalSince(later.moment), 0, accuracy: 1); XCTAssertEqual(have.driveMinutes, 40)
        XCTAssertEqual(have.chance, .good); XCTAssertEqual(have.weather, "New")
    }

    /// The app is closed while the first part of a long message is on its way: the rest is there at the next start.
    func testALongMessageIsKeptWhole() async throws {
        let server = FakeServer(), gate = Gate("POST", "/messages"), vault = UUID().uuidString, suite = "test " + UUID().uuidString
        try await phone(server, vault: vault, suite: suite).join(name: "Ana", handle: "ana")
        let a = Social(api: SocialAPI(vault: vault) { r in
            await gate.pass(r)
            return try server.answer(r)
        }, defaults: UserDefaults(suiteName: suite)!, hush: { _ in })
        let plan = try await a.share(PlanStore.fixture()[0]), long = String(repeating: "abcdefghi ", count: 450) + "end"
        await gate.arm()
        let sending = Task { await a.say(long, in: plan.id) }
        await gate.holds()
        XCTAssertEqual(phone(server, vault: vault, suite: suite).messages(plan.id).map(\.body).joined(), long)
        await gate.letGo(); await sending.value
        XCTAssertEqual(a.messages(plan.id).map(\.body).joined(), long); XCTAssertEqual(a.messages(plan.id).count, 3); XCTAssertTrue(a.waiting.isEmpty)
    }

    // MARK: One account at a time

    /// Every way in. Ben is the one who comes.
    private let ways: [(name: String, enter: @MainActor (Social) async throws -> Bool)] = [
        ("email", { try await $0.enter(email: "ben@example.com", code: "123456") }),
        ("Google", { try await $0.enter(google: "good", secret: SocialAPI.secret(), nonce: SocialAPI.secret()) }),
        ("Apple", { try await $0.enter(apple: "apple note", nonce: SocialAPI.secret(), name: "Ben") }),
        ("review", { try await $0.enter(review: "right") })]
    private let picture = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { $0.fill(CGRect(x: 0, y: 0, width: 40, height: 40)) }
    /// A phone with Ana in, and something of all that is kept for an account.
    private func full(_ server: FakeServer, vault: String = UUID().uuidString, suite: String = "test " + UUID().uuidString, gate: Gate? = nil) async throws -> Social {
        let ana = phone(server, vault: vault, suite: suite, gate: gate), cy = phone(server), dee = phone(server), plan = PlanStore.fixture()[0]
        try await ana.join(name: "Ana", handle: "ana", email: "ana@example.com"); try await cy.join(name: "Cy", handle: "cy"); try await dee.join(name: "Dee", handle: "dee")
        try await ana.ask(try XCTUnwrap(cy.me)); await cy.refresh(); try await cy.accept(cy.asking[0]); try await ana.block(try XCTUnwrap(dee.me))
        try await ana.share(plan); await ana.say("Bring a torch", in: plan.id); try await ana.setHome("Oakland"); try await ana.setFace(picture); await ana.refresh()
        XCTAssertEqual([ana.friends.count, ana.plans.count, ana.messages(plan.id).count, ana.blocked.count, ana.faces.count], [1, 1, 1, 1, 1]); XCTAssertNotNil(ana.home)
        return ana
    }
    private func nothingOfAna(_ here: Social, _ why: String) {
        XCTAssertEqual([here.friendships.count, here.plans.count, here.chats.count, here.waiting.count, here.blocked.count, here.faces.count], [0, 0, 0, 0, 0, 0], why); XCTAssertNil(here.home, why)
    }

    /// Somebody signs in on a phone that still shows another account, whichever way: they are shown themselves, everything is
    /// asked under their key, and nothing of the one before is left.
    func testEverySignInBeginsWithNothing() async throws {
        for way in ways {
            let server = FakeServer(), there = phone(server); _ = try await way.enter(there); try await there.introduce(name: "Ben", handle: "ben")
            let here = try await full(server), ana = try XCTUnwrap(here.me?.id).uuidString, said = server.heard.count
            let known = try await way.enter(here), user = await here.api.user
            XCTAssertTrue(known, way.name); XCTAssertEqual(here.me?.handle, "ben", way.name); XCTAssertEqual(user, there.me?.id, way.name); nothingOfAna(here, way.name)
            XCTAssertEqual(server.heard.dropFirst(said).filter { $0.who == ana }.map(\.what), [], way.name)
        }
    }
    /// The same where the sign-in fails: a wrong code leaves nobody in.
    func testAFailedSignInLeavesNobodyIn() async throws {
        let server = FakeServer(), here = try await full(server)
        do { _ = try await here.enter(google: "bad", secret: SocialAPI.secret(), nonce: SocialAPI.secret()); XCTFail("a wrong answer went in") } catch {}
        let user = await here.api.user; XCTAssertNil(user); XCTAssertNil(here.me, "one account is shown, and none is in"); nothingOfAna(here, "after a failed sign-in")
    }
    /// Two at once: the one begun last counts, and what the other is answered opens nothing.
    func testTheLastSignInCounts() async throws {
        let server = FakeServer(), gate = Gate("POST", "/auth/v1/verify"), here = phone(server, gate: gate); try await phone(server).join(name: "Ana", handle: "ana", email: "ana@example.com")
        await gate.arm(); let late = Task { try? await here.enter(email: "ana@example.com", code: "123456") }; await gate.holds()
        _ = try await ways[1].enter(here); try await here.introduce(name: "Ben", handle: "ben"); let ben = here.me?.id
        await gate.letGo(); _ = await late.value; let user = await here.api.user
        XCTAssertEqual(user, ben, "Ben is shown, and Ana is in"); XCTAssertEqual(here.me?.handle, "ben")
    }
    /// The name that was kept is not the one of the key: it is not shown for a moment, nor is anything that came with it.
    func testAKeptNameGoesByTheKey() async throws {
        let server = FakeServer(), vault = UUID().uuidString, suite = "test " + UUID().uuidString; _ = try await full(server, vault: vault, suite: suite)
        let there = phone(server, vault: vault); _ = try await ways[0].enter(there); try await there.introduce(name: "Ben", handle: "ben")
        let here = phone(server, vault: vault, suite: suite); XCTAssertNil(here.me, "under the name of the one before"); nothingOfAna(here, "as the app starts")
        await here.refresh(); XCTAssertEqual(here.me?.handle, "ben"); nothingOfAna(here, "once it has asked")
    }
    /// The account that goes is the one that is shown. Under another key nothing is deleted, and the right name comes.
    func testOnlyTheShownAccountIsDeleted() async throws {
        let server = FakeServer(), here = phone(server); try await phone(server).join(name: "Ben", handle: "ben", email: "ben@example.com"); try await here.join(name: "Ana", handle: "ana")
        try await here.api.enter(email: "ben@example.com", code: "123456")
        do { try await here.deleteAccount(); XCTFail("deleted, and it was not theirs") } catch {}
        XCTAssertTrue(server.has("ben"), "the wrong account is gone"); XCTAssertTrue(server.has("ana")); XCTAssertEqual(here.me?.handle, "ben")
    }
    /// A key has run out just as its account is to be deleted, and before the new one is here somebody else is in: the second
    /// try is not made under their key.
    func testTheSecondTryIsNotUnderAnotherKey() async throws {
        let server = FakeServer(), gate = Gate("POST", "rpc/delete_account"), here = phone(server, gate: gate)
        try await phone(server).join(name: "Ben", handle: "ben", email: "ben@example.com"); try await here.join(name: "Ana", handle: "ana")
        server.runsOut = ["POST rpc/delete_account"]; await gate.arm(); let late = Task { try? await here.deleteAccount() }; await gate.holds()
        _ = try await ways[0].enter(here); await gate.letGo(); _ = await late.value
        XCTAssertTrue(server.has("ben"), "the wrong account is gone"); XCTAssertEqual(here.me?.handle, "ben"); let user = await here.api.user; XCTAssertNotNil(user)
    }
    /// Asked for one account and answered when another is in: friends, plans, chats, who is blocked, home and pictures are not
    /// the next one's.
    func testWhatComesLateIsNotTheNextOnes() async throws {
        let asks: [(String, String, @MainActor (Social) async -> Void)] = [
            ("GET", "/friendships", { await $0.refresh() }), ("GET", "/plans", { await $0.refresh() }), ("GET", "/messages", { await $0.refresh() }), ("POST", "/rpc/my_blocks", { await $0.loadBlocked() }),
            ("GET", "/profile_private", { s in if let me = s.me { _ = await s.homeOf(me.id) } }), ("GET", "/storage/", { await $0.fetchFace("cy/1.jpg") })]
        for (method, part, ask) in asks {
            let server = FakeServer(), gate = Gate(method, part), here = try await full(server, gate: gate); server.photos.insert("cy/1.jpg")
            try await phone(server).join(name: "Ben", handle: "ben", email: "ben@example.com")
            await gate.arm(); let late = Task { await ask(here) }; await gate.holds()
            _ = try await ways[0].enter(here); await gate.letGo(); await late.value
            XCTAssertEqual(here.me?.handle, "ben", part); nothingOfAna(here, part)
            let kept = (try? FileManager.default.subpathsOfDirectory(atPath: Social.facesFolder.path())) ?? []; XCTAssertEqual(kept.filter { $0.hasSuffix(".jpg") }, [], part)
        }
    }
    /// A renewal on its way is for the account it was asked for: whoever signs in meanwhile gets their own, and asks nothing
    /// under the other key.
    func testARenewalIsForItsOwnAccount() async throws {
        let server = FakeServer(), gate = Gate("POST", "grant_type=refresh_token"), vault = UUID().uuidString; try await phone(server).join(name: "Ben", handle: "ben", email: "ben@example.com")
        server.lasts = 30; let first = phone(server, vault: vault); try await first.join(name: "Ana", handle: "ana"); let ana = try XCTUnwrap(first.me?.id).uuidString
        let here = phone(server, vault: vault, gate: gate); await gate.arm(); let late = Task { _ = try? await here.known() }; await gate.holds()
        let said = server.heard.count, enter = Task { try? await ways[0].enter(here) }
        // Long enough for one who would wait for the other's renewal to be waiting.
        try await Task.sleep(for: .milliseconds(200)); await gate.letGo(); await late.value; let known = await enter.value
        XCTAssertEqual(server.heard.dropFirst(said).filter { $0.who == ana }.map(\.what), [], "asked under the key of the one before"); XCTAssertEqual(known, true); XCTAssertEqual(here.me?.handle, "ben")
    }
    /// Signing out waits for the server, and somebody else is in before it answers: they stay in.
    func testALateSignOutLeavesTheNextOneIn() async throws {
        let server = FakeServer(), gate = Gate("POST", "/logout"), here = phone(server, gate: gate)
        try await phone(server).join(name: "Ben", handle: "ben", email: "ben@example.com"); try await here.join(name: "Ana", handle: "ana")
        await gate.arm(); let late = Task { await here.signOut() }; await gate.holds()
        _ = try await ways[0].enter(here); await gate.letGo(); await late.value
        let user = await here.api.user; XCTAssertNotNil(user, "signed out by the one before"); XCTAssertEqual(here.me?.handle, "ben")
    }

    // MARK: The second code on every way in

    /// With the second step on, each way in asks for its code before anything of the account is here, on this phone after signing
    /// out as on a new one; and so it does where the server's answer to the sign-in does not name the step.
    func testEveryWayInAsksForTheSecondCode() async throws {
        for way in ways where way.name != "review" { for quiet in [false, true] {
            let why = way.name + (quiet ? ", unnamed" : ""), server = FakeServer(), here = phone(server); _ = try await way.enter(here); try await here.introduce(name: "Ben", handle: "ben")
            try await here.finishSecond(try await here.beginSecond(), code: "654321"); await here.signOut(); server.quiet = quiet
            for p in [here, phone(server)] {
                do { _ = try await way.enter(p); XCTFail("in with one step: \(why)") } catch { XCTAssertEqual(error as? SocialError, .second, why) }
                for code in ["", "111111"] {
                    if !code.isEmpty { do { _ = try await p.enter(second: code); XCTFail("in with a wrong code: \(why)") } catch { XCTAssertEqual((error as? SocialError)?.words, "That code is wrong or too old.", why) } }
                    let user = await p.api.user, given = await p.api.givenName, email = await p.api.account.email, half = await p.isHalfway()
                    XCTAssertNil(p.me, why); XCTAssertNil(user, why); XCTAssertNil(given, why); XCTAssertNil(email, why); XCTAssertTrue(half, why)
                }
                let known = try await p.enter(second: "654321"); XCTAssertTrue(known, why); XCTAssertEqual(p.me?.handle, "ben", why); await p.signOut()
            }
        } }
    }
    /// App Review has a password and nothing else: in without a second code each time, and never offered one.
    func testTheReviewerNeedsNoSecondCode() async throws {
        let server = FakeServer(), a = phone(server); _ = try await a.enter(review: "right"); try await a.introduce(name: "App Review", handle: "review")
        for _ in 0..<2 {
            let has = await a.second(), asks = await a.asksToProtect(); XCTAssertNil(has, "the switch is there"); XCTAssertFalse(asks, "the page comes")
            await a.signOut(); let known = try await a.enter(review: "right"); XCTAssertTrue(known)
        }
    }
    /// The page that offers a second step comes once: after the account was made, or at the next sign-in to an older one. It does
    /// not come where the server keeps nobody to it, to somebody who has one, nor days later.
    func testTheSecondStepIsOfferedOnce() async throws {
        let server = FakeServer(), suite = "test " + UUID().uuidString, a = phone(server, suite: suite), b = phone(server), d = try XCTUnwrap(UserDefaults(suiteName: suite))
        func asks(_ s: Social) async -> Bool { await s.asksToProtect() }
        try await a.join(name: "Ana", handle: "ana", email: "ana@example.com"); var due = await asks(a); XCTAssertTrue(due, "a new account, and nothing is offered")
        server.enforces = false; due = await asks(a); XCTAssertFalse(due, "offered, and the server would ask nobody"); server.enforces = true
        d.set(Date.now - 90_000, forKey: "came in"); due = await asks(a); XCTAssertFalse(due, "out of the blue a day later"); d.set(Date.now, forKey: "came in")
        a.answeredProtect(); due = await asks(a); XCTAssertFalse(due, "asked twice")
        await a.signOut(); due = await asks(a); XCTAssertFalse(due); _ = try await a.enter(email: "ana@example.com", code: "123456"); due = await asks(a); XCTAssertFalse(due, "asked again at the next sign-in")
        // An account from before, on another phone; then with the step on.
        _ = try await b.enter(email: "ana@example.com", code: "123456"); due = await asks(b); XCTAssertTrue(due, "in to an older account, and nothing is offered")
        try await b.finishSecond(try await b.beginSecond(), code: "654321"); due = await asks(b); XCTAssertFalse(due, "offered what is on")
        // Another person on the phone is asked for themselves.
        await a.signOut(); try await a.join(name: "Ben", handle: "ben"); due = await asks(a); XCTAssertTrue(due)
    }

    // MARK: Ten codes a day

    /// The ten that are enough for a day are counted for each account, and of today: after one person's ten, or yesterday's, a
    /// sign-in that stood too long is only that.
    func testTheTenAreTheirOwnAndOfToday() async throws {
        let server = FakeServer(), clock = HandClock(), vault = UUID().uuidString; vaults.append(vault)
        let here = Social(api: SocialAPI(vault: vault, send: { try server.answer($0) }, now: { clock.now }), defaults: UserDefaults(suiteName: "test " + vault)!, hush: { _ in }); suites.append("test " + vault)
        for name in ["ana", "ben"] { let p = phone(server); try await p.join(name: name, handle: name, email: name + "@example.com"); try await p.finishSecond(try await p.beginSecond(), code: "654321") }
        func half(_ name: String) async { do { _ = try await here.enter(email: name + "@example.com", code: "123456"); XCTFail("in with one step") } catch { XCTAssertEqual(error as? SocialError, .second, name) } }
        func says(_ code: String) async -> String? { do { _ = try await here.enter(second: code); return nil } catch { return (error as? SocialError)?.words } }
        await half("ana"); for _ in 1...10 { let said = await says("111111"); XCTAssertEqual(said, "That code is wrong or too old.") }
        await half("ben"); server.late = true; var said = await says("654321"); XCTAssertEqual(said, "That took too long. Sign in again.", "Ben waits a day for Ana's wrong codes")
        server.late = false; server.nextDay(); clock.pass(90_000)
        await half("ana"); server.late = true; said = await says("654321"); XCTAssertEqual(said, "That took too long. Sign in again.", "yesterday's are counted")
    }
    /// The server's clean-up comes a moment late, so after ten wrong codes they still stand half way in: the right one is refused
    /// all the same, and the phone says to wait and is back at the start, also where the server only says that it failed.
    func testTheRightCodeAfterTenWrongOnes() async throws {
        for mum in [false, true] {
            let server = FakeServer(), old = phone(server), new = phone(server), email = "ana@example.com"; server.slow = true; server.mum = mum
            try await old.join(name: "Ana", handle: "ana", email: email); try await old.finishSecond(try await old.beginSecond(), code: "654321")
            do { _ = try await new.enter(email: email, code: "123456"); XCTFail("in with one step") } catch { XCTAssertEqual(error as? SocialError, .second) }
            for _ in 1...10 { do { _ = try await new.enter(second: "111111"); XCTFail("in with a wrong code") } catch { XCTAssertEqual((error as? SocialError)?.words, "That code is wrong or too old.") } }
            do { _ = try await new.enter(second: "654321"); XCTFail("in after ten wrong codes") } catch { XCTAssertEqual(error as? SocialError, .wait, mum ? "it only says that it failed" : "its own words") }
            let half = await new.isHalfway(), user = await new.api.user; XCTAssertFalse(half, "the page would go on asking for a code that opens nothing"); XCTAssertNil(user)
        }
    }
}
