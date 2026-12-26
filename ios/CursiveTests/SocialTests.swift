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
    private var people: [String: String] = [:]
    var reason = "refresh_token_not_found"
    var offline = false, loseAnswer = false, refuseRenewal = false
    /// Seconds a new key lasts.
    var lasts = 3_600.0

    func answer(_ r: URLRequest) throws -> (Data, URLResponse) {
        lock.lock(); defer { lock.unlock() }
        if offline { throw URLError(.notConnectedToInternet) }
        let url = r.url!, path = url.path().replacingOccurrences(of: "/rest/v1/", with: ""), method = r.httpMethod!
        let q = Dictionary((URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") }) { a, _ in a }
        let any = r.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) }, body = any as? [String: Any] ?? [:]
        let me = (r.value(forHTTPHeaderField: "Authorization") ?? "").replacingOccurrences(of: "Bearer ", with: "").uppercased()
        func give(_ x: Any, _ status: Int = 200) -> (Data, URLResponse) {
            (try! JSONSerialization.data(withJSONObject: x, options: .fragmentsAllowed), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
        func session(_ id: String) -> [String: Any] { ["access_token": id, "refresh_token": "r" + id, "expires_at": Date.now.timeIntervalSince1970 + lasts, "user": ["id": id]] }
        func eq(_ name: String) -> String { (q[name] ?? "").replacingOccurrences(of: "eq.", with: "").uppercased() }
        func same(_ a: Any?, _ b: String) -> Bool { (a as? String)?.uppercased() == b }
        func inside(_ plan: String) -> Bool { members.contains { same($0["plan_id"], plan) && same($0["user_id"], me) && ["in", "maybe"].contains($0["rsvp"] as? String ?? "") } }
        switch (method, path) {
        case ("POST", "/auth/v1/otp"): return give([:])
        case ("POST", "/auth/v1/verify"):
            guard body["token"] as? String == "123456" else { return give(["error_code": "otp_expired"], 403) }
            let email = body["email"] as! String; if people[email] == nil { people[email] = UUID().uuidString }
            return give(session(people[email]!))
        case ("POST", "/token") where url.host() == "oauth2.googleapis.com":
            let form = Dictionary(uniqueKeysWithValues: (URLComponents(string: "?" + String(decoding: r.httpBody ?? Data(), as: UTF8.self))?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
            return form["code"] == "good" && form["code_verifier"]?.count == 43 && form["client_secret"] == nil ? give(["id_token": "note"]) : give([:], 400)
        case ("POST", "/auth/v1/token") where q["grant_type"] == "id_token":
            guard body["id_token"] as? String == (body["provider"] as? String == "apple" ? "apple note" : "note"), (body["nonce"] as? String)?.count == 43 else { return give([:], 400) }
            if body["provider"] as? String == "apple" { return give(session(UUID().uuidString).merging(["user": ["id": UUID().uuidString, "app_metadata": ["provider": "apple"]]]) { _, b in b }) }
            return give(session(UUID().uuidString).merging(["user": ["id": UUID().uuidString, "user_metadata": ["full_name": "Ana Ruiz"]]]) { _, b in b })
        case ("POST", "/auth/v1/token") where q["grant_type"] == "password":
            guard body["email"] as? String == Review.email, body["password"] as? String == "right" else { return give(["error_code": "invalid_credentials"], 400) }
            return give(session(UUID().uuidString))
        case ("POST", "/functions/v1/leave-apple"): left.append(body["code"] as? String ?? ""); return give([:], 502)
        case ("POST", "/auth/v1/logout"): return give([:])
        case ("POST", "/auth/v1/token"):
            renewals += 1
            return refuseRenewal ? give(["error_code": reason], 400) : give(session(String((body["refresh_token"] as! String).dropFirst())))
        case ("POST", "profiles"):
            if profiles.values.contains(where: { $0["handle"] as? String == body["handle"] as? String }) { return give(["message": "duplicate key value violates unique constraint \"profiles_handle_key\""], 409) }
            profiles[me] = body; return give([:], 201)
        case ("GET", "profiles"): return give(profiles[me].map { [$0] } ?? [])
        case ("POST", "rpc/find_profile"): return give(profiles.values.filter { $0["handle"] as? String == body["h"] as? String })
        case ("GET", "friendships"):
            return give(friendships.filter { same($0["requester"], me) || same($0["addressee"], me) }.map { f in
                f.merging(["from": profiles[(f["requester"] as! String).uppercased()] ?? NSNull(), "to": profiles[(f["addressee"] as! String).uppercased()] ?? NSNull()]) { a, _ in a }
            })
        case ("POST", "friendships"): friendships.append(body.merging(["id": UUID().uuidString, "status": "pending"]) { a, _ in a }); return give([:], 201)
        case ("PATCH", "friendships"): for i in friendships.indices where same(friendships[i]["id"], eq("id")) && same(friendships[i]["addressee"], me) { friendships[i]["status"] = "accepted" }; return give([:])
        case ("POST", "plans"):
            plans.append(body.merging(["invite_code": "aB3_defghi-1"]) { a, _ in a }); members.append(["plan_id": body["id"]!, "user_id": me, "rsvp": "in"]); return give([:], 201)
        case ("GET", "plans"):
            return give(plans.filter { p in members.contains { same($0["plan_id"], (p["id"] as! String).uppercased()) && same($0["user_id"], me) && $0["rsvp"] as? String != "out" } }.map { p in
                p.merging(["plan_members": members.filter { same($0["plan_id"], (p["id"] as! String).uppercased()) }.map { m in m.merging(["profiles": profiles[(m["user_id"] as! String).uppercased()] ?? NSNull()]) { a, _ in a } }]) { a, _ in a }
            })
        case ("POST", "rpc/join_plan"):
            guard let p = plans.first(where: { $0["invite_code"] as? String == body["code"] as? String }) else { return give(NSNull()) }
            members.append(["plan_id": p["id"]!, "user_id": me, "rsvp": "invited"]); return give(p["id"]!)
        case ("POST", "plan_members"): for m in any as! [[String: Any]] { members.append(m.merging(["rsvp": "invited"]) { a, _ in a }) }; return give([:], 201)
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

private extension Social {
    /// A new person: in by email, then a name.
    func join(name: String, handle: String) async throws {
        if await api.user == nil { _ = try await enter(email: UUID().uuidString + "@example.com", code: "123456") }
        try await introduce(name: name, handle: handle)
    }
}

@MainActor final class SocialTests: XCTestCase {
    private var vaults: [String] = [], suites: [String] = []
    override func tearDown() async throws {
        vaults.forEach(Vault.delete); suites.forEach { UserDefaults.standard.removePersistentDomain(forName: $0) }
        PlanStore.fixture().forEach { PlanStore.remove($0.id) }
    }
    private func phone(_ server: FakeServer, vault: String = UUID().uuidString) -> Social {
        let suite = "test " + UUID().uuidString; vaults.append(vault); suites.append(suite)
        return Social(api: SocialAPI(vault: vault) { try server.answer($0) }, defaults: UserDefaults(suiteName: suite)!)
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

    /// After the meeting time the plan and its chat are still listed; a plan of your own that has passed is not.
    func testTheChatStaysOnTheWay() async throws {
        let server = FakeServer(), a = phone(server); try await a.join(name: "Ana", handle: "ana")
        let plan = PlanStore.fixture()[0]; PlanStore.save(plan); _ = try await a.share(plan)
        XCTAssertTrue(a.listed(plan.moment.addingTimeInterval(1_800)).contains { $0.id == plan.id })
        XCTAssertFalse(phone(server).listed(plan.moment.addingTimeInterval(1_800)).contains { $0.id == plan.id })
        XCTAssertEqual(a.listed().filter { $0.id == plan.id }.count, 1)
        XCTAssertEqual(Plan.countdown(to: plan.moment, now: plan.moment.addingTimeInterval(1)), "Started")
    }

    /// A refusal that is not about this account's key keeps the account.
    func testAWrongAppKeyKeepsTheAccount() async throws {
        let server = FakeServer(), a = phone(server); server.lasts = 30
        try await a.join(name: "Ana", handle: "ana"); server.refuseRenewal = true; server.reason = "invalid_api_key"
        await a.refresh(); XCTAssertNotNil(a.me); let user = await a.api.user; XCTAssertNotNil(user)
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
}
