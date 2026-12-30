import CryptoKit
import UIKit
import Foundation
import Security
import UserNotifications

/// What went wrong with friends or chat, in words a screen can show as they are.
struct SocialError: Error, Equatable {
    var words: String
    /// Our server does not know the question: the app is newer than it is.
    var absent = false
    static var offline: SocialError { .init(words: tr("No connection. Try again when you are online.")) }
    static var server: SocialError { .init(words: tr("That did not work. Try again in a moment.")) }
    static var closed: SocialError { .init(words: tr("Friends are not open yet. You can still send the plan as a message.")) }
    /// Right so far, and not in yet: this account has a second step.
    static var second: SocialError { .init(words: tr("Open your Passwords app and find the code for Cursive.")) }
<<<<<<< HEAD
    /// Taken back, or shown by somebody who is no friend any more: the server does not say which, and neither does this.
    static var gone: SocialError { .init(words: tr("This is not shared with you any more.")) }
=======
    /// Ten second codes in a day were asked for without a right one: our server lets nobody in by them until tomorrow.
    static var wait: SocialError { .init(words: tr("That did not work. After too many wrong codes, wait a day.")) }
>>>>>>> agent/faults
}

struct Profile: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var handle: String
    var name: String
    /// Where the photo is, always in its owner's folder on the server.
    var avatar_path: String?
    /// Only ever read for yourself: whether a username search finds you.
    var findable: Bool?
    var person: Person { Person(id: id.uuidString, name: name) }
    /// What the server gives of someone else, and of yourself.
    static let fields = "id,handle,name,avatar_path", own = fields + ",findable"
}
extension Profile {
    /// As somebody typed it: a name cannot change the sentence it stands in, one that nobody can see gives way to the
    /// username, and in a username a capital I cannot pass for a small l.
    init(from d: any Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self), handle = try c.decode(String.self, forKey: .handle).lowercased(), name = try c.decode(String.self, forKey: .name).plain
        self.init(id: try c.decode(UUID.self, forKey: .id), handle: handle, name: name.canBeSeen ? name : "@\(handle)",
                  avatar_path: try c.decodeIfPresent(String.self, forKey: .avatar_path), findable: try c.decodeIfPresent(Bool.self, forKey: .findable))
    }
}

/// A phone that is signed in to your account.
struct SignedIn: Decodable, Identifiable, Hashable, Sendable {
    var id: UUID, device: String, started: Date, seen: Date, this: Bool
}

struct Member: Decodable, Identifiable, Hashable, Sendable {
    enum Answer: String, Codable, Sendable { case invited, yes = "in", maybe, no = "out" }
    var user_id: UUID
    var rsvp: Answer
    /// Not there when one of you blocked the other.
    var profiles: Profile?
    var id: UUID { user_id }
    var name: String { profiles?.name ?? tr("Someone") }
    /// Somebody who is no friend also by the username: a name and a photo anybody can copy.
    func called(_ friends: [Profile], as name: String? = nil) -> String {
        guard let p = profiles, !friends.contains(where: { $0.id == p.id }) else { return name ?? self.name }
        return "\(name ?? p.name) (@\(p.handle))"
    }
}

/// A plan on the server: everyone in it sees the same one.
struct SharedPlan: Decodable, Identifiable, Hashable, Sendable {
    var id: UUID
    var owner: UUID
    var invite_code: String
    var details: Plan
    var plan_members: [Member]
    func answer(of user: UUID?) -> Member.Answer? { plan_members.first { $0.user_id == user }?.rsvp }
    var host: Member? { plan_members.first { $0.user_id == owner } }
    /// Coming or maybe, the host first.
    var coming: [Member] { plan_members.filter { $0.rsvp == .yes || $0.rsvp == .maybe }.sorted { ($0.user_id == owner ? 0 : 1, $0.name) < ($1.user_id == owner ? 0 : 1, $1.name) } }
}

/// A plan as the server has it; one that this version cannot read, or that cannot be one, is left out, not the whole list.
struct Readable: Decodable, Sendable {
    var plan: SharedPlan?
    init(from d: any Decoder) throws {
        // The code goes out in the message that asks your own friends: only one as the server makes them.
        guard var p = try? SharedPlan(from: d), p.invite_code.wholeMatch(of: /[A-Za-z0-9_-]{12}/) != nil, let details = p.details.received(as: p.id) else { return }
        p.details = details; plan = p
    }
}

struct ChatMessage: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var plan_id: UUID
    var sender: UUID
    var body: String
    var created_at: Date
}

/// A friend's plan as this phone last had it from the server, for the day it is not there any more.
struct FriendPlan: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    /// Whose phone this was then: another account does not see the plan either, and nothing is wrong with it.
    var account: UUID
    var place: String, moment: Date
    /// The host's first name, where it was known.
    var host: String?
    /// The clock at the place, as in `Plan.zone`.
    var zone: String?
    /// "East Peak on Saturday is off." True whether the host called it off or took this person out of it.
    /// The day is said as in `Plan.called`.
    var words: String {
        let there = zone.flatMap(TimeZone.init(identifier:)).map(Zones.calendar) ?? .current
        return tr("\(place) on \(Plan.day(moment, calendar: there)) is off.")
    }
    /// Said of one that was moved to `moment`.
    var time: String { tr("New time: \(BestMornings.when(moment, now: Clock.now, zone: zone.flatMap(TimeZone.init(identifier:)) ?? .current)).") }
}

/// The connection to our server for one signed-in person. They come in by a code sent to their email, by Apple or by
/// Google, never with a password (but App Review, `Review`); the key they get lives in this phone's Keychain.
actor SocialAPI {
    struct Session: Codable, Sendable { var access_token: String, refresh_token: String, expires_at: Double, user: User
        struct User: Codable, Sendable { var id: UUID; var email: String?; var user_metadata: About?; var app_metadata: How?; var factors: [Factor]?
            /// The second step they turned on: an app that makes codes.
            var second: Factor? { factors?.first { $0.status == "verified" && $0.factor_type ?? "totp" == "totp" } }
        }
        /// One that was begun and never finished is "unverified", and asks for nothing.
        struct Factor: Codable, Sendable { var id: UUID; var factor_type: String?; var status: String? }
        struct How: Codable, Sendable { var provider: String? }
        /// What Google or Apple says about them; an email alone says nothing.
        struct About: Codable, Sendable { var full_name: String? }
    }
    private let base: URL?, key: String?, vault: String
    private let send: @Sendable (URLRequest) async throws -> (Data, URLResponse), now: @Sendable () -> Date
    /// Whose key was here as the app started.
    nonisolated let first: UUID?
    private var session: Session?
    /// The key of someone whose second code is still to come. It is no way in, and never goes in the Keychain.
    private var halfway: Session?
    /// How many sign-ins were begun here: what an older one is answered comes too late for anybody.
    private var visit = 0
    /// The renewal on its way, and the key it renews: nobody else waits for it.
    private var renewing: (of: String, task: Task<String, any Error>)?
    /// The server refused the renewal itself (not a failure of its own).
    private var gone = false
    /// A sign-in that stood half done for more than ten minutes, or was ended from another phone: our server knows it no more.
    private(set) var ended = false
    /// The second step the code was for is not there any more: taken off elsewhere, or begun long ago and thrown away.
    private(set) var lost = false
    /// When this phone was asked for second codes, by the step they were for, since its last right one. After ten in a day our
    /// server ends the sign-in.
    private var asked: [UUID: [Date]] = [:]

    /// Nothing the server says is kept in a file, as the app's common connection would: chats, the email address and the key
    /// were still there after signing out.
    private static let line = URLSession(configuration: .ephemeral)

    init(vault: String = "account", send: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse) = { try await SocialAPI.line.data(for: $0) }, now: @escaping @Sendable () -> Date = { .now }) {
        let live = PlacesAPI.live, kept = Vault.read(vault).flatMap { try? JSONDecoder().decode(Session.self, from: $0) }
        base = live.base; key = live.key; self.vault = vault; self.send = send; self.now = now
        session = kept; first = kept?.user.id
    }

    var user: UUID? { session?.user.id }

    /// The name Google or Apple gave, to start from.
    var givenName: String? { session?.user.user_metadata?.full_name }

    /// Every way in begins here, with nothing of whoever was in before. A sign-in that somebody left half done on this phone
    /// ends too, or a wrong code would go on in their account. Gives the number of this visit, for `take`.
    @discardableResult private func begin() -> Int { visit += 1; halfway = nil; forget(); return visit }

    /// Sends a code of six to eight digits, as the server is set; the account is made if the address is new.
    func sendCode(to email: String) async throws {
        begin()
        struct Ask: Encodable { var email: String, create_user = true }
        _ = try await raw("auth/v1/otp", body: try JSONEncoder().encode(Ask(email: email)), token: nil)
    }
    func enter(email: String, code: String) async throws {
        let v = begin()
        try take(try Self.decode(Session.self, try await raw("auth/v1/verify", body: try JSONEncoder().encode(["type": "email", "email": email, "token": code]), token: nil)), of: v)
    }
    /// Apple gives this phone a signed note of who they are; our server checks the signature and the nonce. The name comes
    /// only the first time, and not in the note.
    func enter(apple note: String, nonce: String, name: String?) async throws {
        let v = begin()
        var s = try Self.decode(Session.self, try await raw("auth/v1/token?grant_type=id_token", body: try JSONEncoder().encode(["provider": "apple", "id_token": note, "nonce": nonce]), token: nil))
        if let name, !name.isEmpty { s.user.user_metadata = .init(full_name: name) }
        try take(s, of: v)
    }
    /// What Apple wants in its request: the visit's secret, hashed.
    nonisolated static func hashed(_ nonce: String) -> String { SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined() }
    /// Before an account made with Apple is deleted: our server tells Apple that Cursive no longer has it (Apple's rule).
<<<<<<< HEAD
    func leaveApple(_ code: String) async throws { _ = try await raw("functions/v1/leave-apple", body: try JSONEncoder().encode(["code": code]), token: try await token()) }
    /// Your code as a card for Apple Wallet, signed there (`WalletPass`).
    func walletPass() async throws -> Data { try await raw("functions/v1/wallet-pass", token: try await token()) }
=======
    func leaveApple(_ code: String, of account: UUID? = nil) async throws { _ = try await own("functions/v1/leave-apple", body: try JSONEncoder().encode(["code": code]), of: account) }
>>>>>>> agent/faults
    /// App Review's way in (docs/app-store.md): one account, with a password kept in App Store Connect.
    func enter(review password: String) async throws {
        let v = begin()
        try take(try Self.decode(Session.self, try await raw("auth/v1/token?grant_type=password", body: try JSONEncoder().encode(["email": Review.email, "password": password]), token: nil)), of: v)
    }
    /// The app's own public id at Google, for this bundle; the release build gets its own when it exists.
    nonisolated static let googleID = "153808833977-7apatp23iv8cvl42n6amu3j7of26k14k"
    /// Where Google hands the answer back: a scheme only this app's id has.
    nonisolated static let googleScheme = "com.googleusercontent.apps." + googleID
    private nonisolated static let googleBack = googleScheme + ":/signed-in", googleClient = googleID + ".apps.googleusercontent.com"
    /// Google's own page, asked by the app itself, so the page names Cursive and not our server. Only the phone that
    /// holds `secret` can use the answer, and only for this one visit (`nonce`).
    nonisolated static func google(secret: String, nonce: String, state: String) -> URL {
        URL(string: "https://accounts.google.com/o/oauth2/v2/auth")!.appending(queryItems: [
            .init(name: "client_id", value: googleClient), .init(name: "redirect_uri", value: googleBack), .init(name: "response_type", value: "code"),
            .init(name: "scope", value: "openid email profile"), .init(name: "state", value: state), .init(name: "prompt", value: "select_account"),
            .init(name: "nonce", value: hashed(nonce)),
            .init(name: "code_challenge", value: Data(SHA256.hash(data: Data(secret.utf8))).base64url), .init(name: "code_challenge_method", value: "S256")])
    }
    /// 32 random bytes, for one visit to Google.
    nonisolated static func secret() -> String { SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }.base64url }
    /// Google gives this phone a signed note of who they are; our server checks the signature and the nonce.
    func enter(google code: String, secret: String, nonce: String) async throws {
        struct Note: Decodable { var id_token: String }
        let v = begin()
        var r = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!, timeoutInterval: 12)
        r.httpMethod = "POST"; r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var form = URLComponents()
        form.queryItems = [.init(name: "client_id", value: Self.googleClient), .init(name: "code", value: code), .init(name: "code_verifier", value: secret),
                           .init(name: "grant_type", value: "authorization_code"), .init(name: "redirect_uri", value: Self.googleBack)]
        r.httpBody = Data((form.percentEncodedQuery ?? "").replacing("+", with: "%2B").utf8)
        let (data, status) = try await ask(r)
        guard status == 200, let note = try? JSONDecoder().decode(Note.self, from: data) else { throw SocialError.server }
        try take(try Self.decode(Session.self, try await raw("auth/v1/token?grant_type=id_token", body: try JSONEncoder().encode(["provider": "google", "id_token": note.id_token, "nonce": nonce]), token: nil)), of: v)
    }
    /// How they sign in, from what the server last said.
    var account: (email: String?, way: Way) { (session?.user.email, Way(rawValue: session?.user.app_metadata?.provider ?? "") ?? .email) }
    enum Way: String, Sendable { case email, apple, google }
    /// Ends every other phone's key; this one stays.
    func leaveOthers(of account: UUID? = nil) async throws { _ = try await own("auth/v1/logout?scope=others", of: account) }

    // MARK: A second step

    /// In, or half way: whoever turned the second step on is asked for its code, and until then this phone has no account.
    private func take(_ s: Session, of v: Int) throws {
        // Somebody has begun again since, or somebody else has.
        guard v == visit else { throw SocialError.server }
        guard s.user.second != nil, Self.level(s.access_token) != "aal2" else { return keep(s) }
        halfway = s; throw SocialError.second
    }
    /// How far they came: "aal2" once a second code was right. The server writes it into the key and signs it.
    nonisolated static func level(_ key: String) -> String? {
        struct Claims: Decodable { var aal: String? }
        let parts = key.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 3 ? Data(base64url: String(parts[1])).flatMap { try? JSONDecoder().decode(Claims.self, from: $0) }?.aal : nil
    }
    func enter(second code: String) async throws {
        guard let s = halfway, let f = s.user.second else { throw SocialError.server }
        let v = visit
        do {
            let new = try await prove(f.id, code, key: s.access_token)
            // Started over meanwhile, or somebody else signs in here: it opens nothing.
            guard v == visit, new.user.id == s.user.id else { throw SocialError.server }
            keep(new); halfway = nil
        } catch { if v == visit, ended || lost || error as? SocialError == .wait { halfway = nil }; throw error }
    }
    var isHalfway: Bool { halfway != nil }
    /// Back to the start of signing in.
    func startOver() { visit += 1; halfway = nil }
    /// A question from the server, and the code as its answer: a key that went through both steps.
    private func prove(_ factor: UUID, _ code: String, key: String) async throws -> Session {
        struct Question: Decodable { var id: UUID }
        let path = "auth/v1/factors/" + factor.uuidString.lowercased(); ended = false; lost = false
        // Only what was asked about this step, and today.
        let before = (asked[factor] ?? []).filter { $0 > now() - 86_400 }
        do {
            let q = try Self.decode(Question.self, try await raw(path + "/challenge", body: Data("{}".utf8), token: key))
            asked[factor] = before + [now()]
            let new = try Self.decode(Session.self, try await raw(path + "/verify", body: try JSONEncoder().encode(["challenge_id": q.id.uuidString.lowercased(), "code": code]), token: key))
            asked[factor] = nil; return new
        // After ten the right code is refused as well, and the sign-in server may only say that it failed.
        } catch let e as SocialError where e == .server && (ended || before.count >= 10) {
            throw before.count >= 10 ? SocialError.wait : SocialError(words: tr("That took too long. Sign in again."))
        }
    }
    /// Whether our server keeps everyone with a second step to it. Until it does, the app does not offer one: a question that
    /// only the app asks would stop nobody.
    func offersSecond() async -> Bool { ((try? await get("rpc/second_step_enforced")) as Bool?) ?? false }
    /// Whether they have one, asked of the server: another phone may have changed it.
    func hasSecond() async throws -> Bool { try await person().second != nil }
    private func person() async throws -> Session.User {
        let u = try Self.decode(Session.User.self, try await own("auth/v1/user", method: "GET"))
        if var s = session, s.user.id == u.id { s.user.factors = u.factors; keep(s) }
        return u
    }
    /// What an app for codes needs to know: a link it opens with, or the key typed in by hand.
    struct Second: Hashable, Sendable { var id: UUID, link: URL?, key: String }
    func beginSecond() async throws -> Second {
        guard let who = user else { throw SocialError.closed }
        // What was begun before and left goes first.
        for f in try await person().factors ?? [] where f.status == "unverified" { try? await drop(f.id, of: who) }
        struct New: Decodable { struct Codes: Decodable { var secret: String, uri: String }; var id: UUID, totp: Codes }
        // The server wants each of them to have a name of its own.
        let new = try Self.decode(New.self, try await own("auth/v1/factors", body: try JSONEncoder().encode(["factor_type": "totp", "friendly_name": "Cursive " + UUID().uuidString.prefix(8), "issuer": "Cursive"]), of: who))
        // One that nothing was asked about for five minutes may be thrown away, while they are still in their other app.
        _ = try? await own("auth/v1/factors/" + new.id.uuidString.lowercased() + "/challenge", body: Data("{}".utf8), of: who)
        return Second(id: new.id, link: Self.passwords(new.totp.uri), key: new.totp.secret)
    }
    /// The link in Apple's own form, which opens the Passwords app whatever app they chose for codes. Its page finds an
    /// account by our web address.
    nonisolated static func passwords(_ uri: String) -> URL? {
        guard var c = URLComponents(string: uri), c.scheme == "otpauth", c.host == "totp" else { return nil }
        c.scheme = "apple-otpauth"
        c.queryItems = (c.queryItems ?? []).filter { $0.name != "issuer" } + [.init(name: "issuer", value: "gocursive.vercel.app")]
        return c.url
    }
    /// On from here, and every other phone is out: it comes back in with both steps.
    func finishSecond(_ s: Second, code: String) async throws {
        guard let who = user else { throw SocialError.closed }
        let new = try await prove(s.id, code, key: try await token(of: who))
        // Signed out meanwhile, or somebody else is in: their key stays as it is.
        guard user == who, new.user.id == who else { throw SocialError.closed }
        keep(new)
        try? await leaveOthers(of: who)
        _ = try? await person()
    }
    func endSecond() async throws {
        guard let who = user else { throw SocialError.closed }
        for f in try await person().factors ?? [] { try await drop(f.id, of: who) }
        // This key still says "both steps": a new one says what is true now.
        _ = try? await token(of: who, not: session?.access_token)
        _ = try? await person()
    }
    private func drop(_ factor: UUID, of account: UUID) async throws { _ = try await own("auth/v1/factors/" + factor.uuidString.lowercased(), method: "DELETE", of: account) }

    // MARK: Photos

    func upload(_ jpeg: Data, to path: String, of account: UUID? = nil) async throws { _ = try await own("storage/v1/object/avatars/" + path, body: jpeg, type: "image/jpeg", of: account) }
    func erase(_ paths: [String], of account: UUID? = nil) async throws { _ = try await own("storage/v1/object/avatars", method: "DELETE", body: try JSONEncoder().encode(["prefixes": paths]), of: account) }
    /// Every photo in your own folder, also one that a lost connection left behind.
    func photos(of id: UUID) async throws -> [String] {
        struct File: Decodable { var name: String }
        let folder = id.uuidString.lowercased()
        return try Self.decode([File].self, try await own("storage/v1/object/list/avatars", body: try JSONEncoder().encode(["prefix": folder]), of: id)).map { folder + "/" + $0.name }
    }
    func photo(_ path: String, of account: UUID? = nil) async throws -> Data { try await own("storage/v1/object/authenticated/avatars/" + path, method: "GET", of: account) }
    /// Ends this phone's key on the server too, when it can be reached.
    func leave() async {
        let v = visit
        _ = try? await own("auth/v1/logout?scope=local")
        // Somebody can have begun to sign in meanwhile: what they get is theirs.
        if v == visit { forget() }
    }
    /// The account is gone: so is its key, and nobody else's.
    func forget(_ account: UUID) { if user == account { forget() } }
    private func forget() { session = nil; Vault.delete(vault) }
    private func keep(_ s: Session) { session = s; if let d = try? JSONEncoder().encode(s) { Vault.write(vault, d) } }

    /// The key of `account`, where that is who is in here, renewed a minute before it runs out; everyone who asks for it
    /// meanwhile waits for the same renewal, since each renewal key works once. `refused`: a key the server would not have,
    /// renewed whatever the phone's clock says.
    private func token(of account: UUID, not refused: String? = nil) async throws -> String {
        guard let s = session, s.user.id == account else { throw SocialError.closed }
        if s.access_token != refused, s.expires_at > now().timeIntervalSince1970 + 60 { return s.access_token }
        if let renewing, renewing.of == s.refresh_token { return try await renewing.task.value }
        let task = Task { try await renew(s) }
        renewing = (s.refresh_token, task)
        return try await task.value
    }
    private func renew(_ s: Session) async throws -> String {
        defer { if renewing?.of == s.refresh_token { renewing = nil } }
        let new: Session
        do { new = try Self.decode(Session.self, try await raw("auth/v1/token?grant_type=refresh_token", body: try JSONEncoder().encode(["refresh_token": s.refresh_token]), token: nil)) }
        // The account is gone from the server: start again rather than ask for ever.
        catch let e as SocialError where e == .server { if gone, session?.refresh_token == s.refresh_token { forget() }; throw e }
        // Signed out while it was on its way, or somebody else has signed in: it comes too late for anybody.
        guard session?.refresh_token == s.refresh_token, new.user.id == s.user.id else { throw SocialError.server }
        // The second step was turned on somewhere else, and this phone never took it: it signs in again, with both.
        if new.user.second != nil, Self.level(new.access_token) != "aal2" { halfway = new; forget(); throw SocialError.second }
        keep(new)
        return new.access_token
    }
    /// The server holds this account to its second step, and nothing it gave the phone named one: which it is, it says when
    /// asked, and the phone waits for its code as after any first step.
    private func holdBack(_ account: UUID, _ key: String) async throws {
        let u = try Self.decode(Session.User.self, try await raw("auth/v1/user", method: "GET", token: key))
        guard var s = session, s.user.id == account, u.id == account, u.second != nil else { return }
        s.user = u; halfway = s; forget(); throw SocialError.second
    }

    /// One request under the key of whoever is in. `account`: who that has to be. Somebody else can have signed in since it was
    /// meant, and under their key it does not go out, nor is it asked again.
    private func own(_ path: String, method: String = "POST", body: Data? = nil, type: String = "application/json", of account: UUID? = nil) async throws -> Data {
        guard let who = account ?? user else { throw SocialError.closed }
        return try await raw(path, method: method, body: body, type: type, token: try await token(of: who), of: who)
    }
    func get<T: Decodable & Sendable>(_ path: String, of account: UUID? = nil) async throws -> T { try Self.decode(T.self, try await own("rest/v1/" + path, method: "GET", of: account)) }
    @discardableResult func call(_ path: String, _ method: String = "POST", _ body: (any Encodable & Sendable)? = nil, of account: UUID? = nil) async throws -> Data {
        try await own("rest/v1/" + path, method: method, body: try body.map { try Self.encoder.encode($0) }, of: account)
    }

    /// One request, its failures in our words.
    private func ask(_ r: URLRequest) async throws -> (Data, Int) {
        do { let (data, response) = try await send(r); return (data, (response as? HTTPURLResponse)?.statusCode ?? 0) }
        catch let e as URLError where e.code == .cancelled { throw e }
        catch is URLError { throw SocialError.offline }
    }
    /// What the list of signed-in phones shows for this one.
    private static let device = "iPhone, iOS \(ProcessInfo.processInfo.operatingSystemVersion.majorVersion).\(ProcessInfo.processInfo.operatingSystemVersion.minorVersion)"

    /// `account`: whose key it is. Only then is it asked a second time.
    private func raw(_ path: String, method: String = "POST", body: Data? = nil, type: String = "application/json", token: String?, of account: UUID? = nil, again: Bool = true) async throws -> Data {
        guard let base, let key, let url = URL(string: base.absoluteString + "/" + path) else { throw SocialError.closed }
        var r = URLRequest(url: url, timeoutInterval: 12)
        r.httpMethod = method; r.httpBody = body
        r.setValue(key, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + (token ?? key), forHTTPHeaderField: "Authorization")
        r.setValue(type, forHTTPHeaderField: "Content-Type")
        r.setValue(Self.device, forHTTPHeaderField: "User-Agent")
        let (data, status) = try await ask(r)
        if path.hasSuffix("grant_type=refresh_token") {
            // Only when the server names this account's key as dead: the Keychain has the one copy of it.
            let said = String(decoding: data, as: UTF8.self)
            gone = !(200..<300).contains(status) && ["refresh_token_not_found", "refresh_token_already_used", "session_not_found", "session_expired", "user_not_found", "user_banned"].contains { said.contains($0) }
        }
        if path.hasPrefix("auth/v1/factors/") {
            let said = String(decoding: data, as: UTF8.self)
            ended = [401, 403].contains(status) && ["session_not_found", "session_expired", "bad_jwt"].contains { said.contains($0) }
            lost = status == 404 && said.contains("mfa_factor_not_found") || status == 403 && said.contains("user_not_found")
        }
        if let account, let token {
            let held = status == 403 && String(decoding: data, as: UTF8.self).contains("second step needed")
            // The key has run out though the phone's clock, set back, says it has not, or it is from before a second step: once
            // more with a new one.
            if status == 401 || held, again { return try await raw(path, method: method, body: body, type: type, token: try await self.token(of: account, not: token), of: account, again: false) }
            if held { try await holdBack(account, token) }
        }
        guard (200..<300).contains(status) else { throw Self.problem(status, String(decoding: data, as: UTF8.self)) }
        return data
    }

    /// The server's reasons, as a friend would say them.
    static func problem(_ status: Int, _ text: String) -> SocialError {
        let words: [(String, String)] = [
            ("profiles_handle_key", tr("That username is taken.")), ("profiles_handle_check", tr("Use 3 to 20 letters, numbers, dots or underscores.")),
            ("not allowed here", tr("That has words we do not allow.")), ("slow down", tr("That is a lot of messages. Wait a minute.")),
            ("enough for today", tr("That is a lot for one day. Try tomorrow.")), ("post not found", SocialError.gone.words),
            ("too many tries", tr("Too many tries. Wait an hour.")), ("too many requests", tr("That is a lot of requests for one day. Try tomorrow.")),
            ("too many plans", tr("That is a lot of plans for one week. Try again later.")), ("plan is full", tr("This plan is full.")),
            ("otp_expired", tr("That code is wrong or too old.")), ("mfa_verification_failed", tr("That code is wrong or too old.")), ("mfa_challenge_expired", tr("That code is wrong or too old.")), ("invalid_credentials", tr("That password is wrong.")), ("email_address_invalid", tr("That email address does not work.")), ("validation_failed", tr("That email address does not work.")),
            ("over_email_send_rate_limit", tr("Too many codes were sent. Try again in a few minutes.")), ("over_request_rate_limit", tr("Too many tries. Wait a few minutes.")),
            // Ten second codes were asked for that day without a right one: our server lets no sign-in begin, and refuses the right code
            // too. Of the first the sign-in server may say no more than that it failed.
            ("too many second codes", SocialError.wait.words), ("error granting user", SocialError.wait.words), ("error creating new session", SocialError.wait.words), ("friendships_requester_addressee", tr("You have already asked.")),
        ]
        if let hit = words.first(where: { text.contains($0.0) }) { return SocialError(words: hit.1) }
        if text.contains("PGRST202") { return SocialError(words: SocialError.server.words, absent: true) }
        if ["provider is not enabled", "email_provider_disabled", "signup_disabled", "email_address_not_authorized"].contains(where: text.contains) { return .closed }
        return .server
    }

    static let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }()
    static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        let d = JSONDecoder()
        // The server's own times have fractions; a plan's, written by the phone, do not.
        d.dateDecodingStrategy = .custom { c in
            let s = try c.singleValueContainer().decode(String.self)
            if let t = try? Date(s, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) { return t }
            if let t = try? Date(s, strategy: .iso8601) { return t }
            throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath, debugDescription: "not a time"))
        }
        do { return try d.decode(type, from: data) } catch { throw SocialError.server }
    }
}

/// Apple's reviewers cannot read a mailbox of ours, so this one address asks for its password instead of sending a code.
/// The account is made by hand in Supabase; it is an ordinary one and sees nothing of anyone else's.
enum Review { static let email = "review@gocursive.vercel.app" }

extension String {
    /// As much as fits in `most` as the server counts it: by code points, of which an emoji of a family has seven and a
    /// Hindi sign often two. No sign is cut in two.
    func cut(_ most: Int) -> String {
        var out = "", n = 0
        for c in self { n += c.unicodeScalars.count; if n > most { break }; out.append(c) }
        return out
    }
}

extension Data {
    /// Base 64 as web addresses want it.
    var base64url: String { base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "") }
    init?(base64url s: String) {
        let plain = s.replacing("-", with: "+").replacing("_", with: "/")
        self.init(base64Encoded: plain + String(repeating: "=", count: (4 - plain.count % 4) % 4))
    }
}

/// One small secret in the Keychain, on this phone only.
enum Vault {
    private static func query(_ name: String) -> [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: "app.cursive.account", kSecAttrAccount: name] }
    static func read(_ name: String) -> Data? {
        var out: CFTypeRef?
        SecItemCopyMatching(query(name).merging([kSecReturnData: true]) { a, _ in a } as CFDictionary, &out)
        return out as? Data
    }
    static func write(_ name: String, _ data: Data) {
        delete(name)
        SecItemAdd(query(name).merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { a, _ in a } as CFDictionary, nil)
    }
    static func delete(_ name: String) { SecItemDelete(query(name) as CFDictionary) }

    /// Beside the account, in what goes with the app: whoever signed in did so in this copy of it.
    static let mark = "signedIn"
    /// The Keychain outlives the app. Deleted and put back, it asks to sign in: the phone can be somebody else's by then.
    /// The Keychain is read first: only where it opens has the phone been unlocked since it started, and is the rest true.
    static func begin(_ name: String = "account", beside d: UserDefaults = .standard) {
        if read(name) != nil, d.data(forKey: "me") == nil, !d.bool(forKey: mark) { delete(name) }
    }
}

/// Files made to be sent: a route, a film, a copy of the account. They go at the next start, and with what they are of.
enum Sent {
    static func clean(_ folder: URL = .temporaryDirectory) {
        for f in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where f.pathExtension == "gpx" || ["films", "Cursive data.json"].contains(f.lastPathComponent) {
            try? FileManager.default.removeItem(at: f)
        }
    }
}

/// Friends, shared plans and their chats.
@MainActor @Observable final class Social {
    struct Friendship: Decodable, Identifiable, Hashable, Sendable {
        var id: UUID, requester: UUID, addressee: UUID, status: String
        var from: Profile?, to: Profile?
    }
    private(set) var me: Profile?
    private(set) var friendships: [Friendship] = []
    private(set) var plans: [SharedPlan] = []
    private(set) var chats: [UUID: [ChatMessage]] = [:]
    /// Messages on their way, or refused: shown in the chat until the server has them, and kept when the app is closed.
    private(set) var waiting: [ChatMessage] = [] { didSet { defaults.set(try? JSONEncoder().encode(waiting), forKey: "unsent") } }
    private(set) var failed: Set<UUID> = []
    /// Why the server will not have one of them, where trying again as it is does not help.
    private(set) var refused: [UUID: String] = [:]
    /// An invitation opened from a link, for the screen that asks about it.
    var code: String?
    /// A chat or an invitation whose notification was tapped, for the Plans tab.
    var tapped: UUID?
    @ObservationIgnored let api: SocialAPI
    @ObservationIgnored private let defaults: UserDefaults
    /// Takes messages back, waiting or already shown.
    @ObservationIgnored private let hush: ([String]) -> Void
    /// How many lists of plans were asked for, and which of them is the newest used. One that comes later than a newer
    /// one, or was asked for before a plan was cancelled here, says nothing any more.
    @ObservationIgnored private var asks = 0
    @ObservationIgnored private var taken = 0
    /// How many sign-ins were begun here. What was asked before one is not taken after it.
    @ObservationIgnored private var visit = 0
    #if DEBUG
    @ObservationIgnored private(set) var demo = false
    #endif
    /// What friends showed, and what is new for you.
    @ObservationIgnored private(set) lazy var feed = FriendsFeed(self, api: api, defaults: defaults)

    init(api: SocialAPI = SocialAPI(), defaults: UserDefaults = .standard, hush: @escaping ([String]) -> Void = { ids in
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids); center.removeDeliveredNotifications(withIdentifiers: ids)
    }) {
        self.api = api; self.defaults = defaults; self.hush = hush
        me = defaults.data(forKey: "me").flatMap { try? JSONDecoder().decode(Profile.self, from: $0) }
        // What is kept here goes by the key: of another account nothing is shown, not for a moment.
        if let id = api.first, let me, me.id != id { clear(); defaults.set(true, forKey: Vault.mark) }
        waiting = (defaults.data(forKey: "unsent").flatMap { try? JSONDecoder().decode([ChatMessage].self, from: $0) } ?? []).filter { $0.sender == me?.id }
        failed = Set(waiting.map(\.id))
        #if DEBUG
        if Dump.args.contains("-social") { sample() }
        // Nobody signed in, and every step answered on the phone.
        if Dump.args.contains("-signin") { demo = true; me = nil }
        #endif
    }

    var signedIn: Bool { me != nil }
    /// Each once: two who asked each other at the same moment have two friendships on the server.
    var friends: [Profile] { Set(friendships.filter { $0.status == "accepted" }.compactMap { $0.requester == me?.id ? $0.to : $0.from }).sorted { ($0.name, $0.id.uuidString) < ($1.name, $1.id.uuidString) } }
    /// People who asked you, and are no friends yet.
    var asking: [Friendship] {
        let friends = Set(friends.map(\.id))
        return friendships.filter { $0.status == "pending" && $0.addressee == me?.id && $0.from != nil && !friends.contains($0.requester) }
    }
    /// Plans you were asked to and have not answered.
    var invitations: [SharedPlan] { plans.filter { $0.answer(of: me?.id) == .invited && $0.details.moment > .now } }
    func shared(_ plan: Plan) -> SharedPlan? { plans.first { $0.id == plan.id } }
    func hosts(_ plan: SharedPlan) -> Bool { plan.owner == me?.id }
    /// How long after its start a friend's plan stays open to someone who has not paid.
    nonisolated static let freeAfter: TimeInterval = 86_400
    /// A friend's plan you were asked to and have not turned down, until a day after it starts. It opens without paying:
    /// whoever plans pays, and the friends they bring come free (docs/business-plan.md). The phone's own copy counts too,
    /// for a start with no connection; and one that was called off, until that has been read: the prices must not hide it.
    func asked(_ now: Date = .now) -> Bool {
        let since = now - Self.freeAfter
        return signedIn && (plans.contains { !hosts($0) && ![nil, .no].contains($0.answer(of: me?.id)) && $0.details.moment > since }
            || calledOff.contains { $0.moment > since }
            || PlanStore.all().contains { $0.moment > since && defaults.object(forKey: "host \($0.id)") as? Bool == false })
    }
    /// How long after its moment a plan of your own is still listed: whoever is late for it can still go.
    nonisolated static let late: TimeInterval = 3 * 3_600
    /// The Plans tab: the phone's plans still ahead or just begun, and the shared ones you host or are coming to, which stay
    /// for a day after they start so the chat is there on the way. The phone's own copy is used where there is one, for its drive.
    func listed(_ now: Date = .now) -> [Plan] {
        let mine = PlanStore.all(), coming = plans.filter { [.yes, .maybe].contains($0.answer(of: me?.id)) }.map { p in mine.first { $0.id == p.id } ?? p.details }
        return (coming + mine.filter { p in p.moment > now - Self.late && !coming.contains { $0.id == p.id } && !invitations.contains { $0.id == p.id } }).sorted { $0.moment < $1.moment }
    }

    // MARK: You

    /// Every way in begins with nothing of the account before: its name, friends, chats and pictures go first, its key with the
    /// first question.
    private func begin() { visit += 1; if me != nil { clear() } }
    /// Whose key this phone holds. What is shown here is theirs: a name that came with another key goes, and all that came
    /// with it. Nil also when somebody has begun to sign in meanwhile.
    private func here() async -> UUID? {
        let v = visit, id = await api.user
        guard v == visit else { return nil }
        if let id, let me, me.id != id { clear(); defaults.set(true, forKey: Vault.mark) }
        return id
    }
    /// A question for whoever is shown here. It goes out under no other key, and an answer that comes after somebody else is
    /// in is nobody's.
    private func get<T: Decodable & Sendable>(_ path: String) async throws -> T {
        guard let who = me?.id else { throw SocialError.closed }
        let new: T = try await api.get(path, of: who)
        guard me?.id == who else { throw SocialError.closed }
        return new
    }
    @discardableResult private func call(_ path: String, _ method: String = "POST", _ body: (any Encodable & Sendable)? = nil) async throws -> Data {
        guard let who = me?.id else { throw SocialError.closed }
        let new = try await api.call(path, method, body, of: who)
        guard me?.id == who else { throw SocialError.closed }
        return new
    }

    func sendCode(to email: String) async throws {
        #if DEBUG
        if demo { return }
        #endif
        begin(); try await api.sendCode(to: email)
    }
    /// True when they had an account with a name; false when the name is still to be asked.
    func enter(email: String, code: String) async throws -> Bool {
        #if DEBUG
        if demo {
            if code == "000000" { throw SocialError(words: tr("That code is wrong or too old.")) }
            if Dump.args.contains("-second") { demoHalfway = true; throw SocialError.second }
            return false
        }
        #endif
        begin(); try await api.enter(email: email, code: code); return try await known()
    }
    func enter(google code: String, secret: String, nonce: String) async throws -> Bool { begin(); try await api.enter(google: code, secret: secret, nonce: nonce); return try await known() }
    func enter(apple note: String, nonce: String, name: String?) async throws -> Bool { begin(); try await api.enter(apple: note, nonce: nonce, name: name); return try await known() }
    func enter(review password: String) async throws -> Bool { begin(); try await api.enter(review: password); return try await known() }
    /// The second code, for whoever has that step.
    func enter(second code: String) async throws -> Bool {
        #if DEBUG
        if demo {
            if code == "000000" { throw SocialError(words: tr("That code is wrong or too old.")) }
            if code == "111111" { demoHalfway = false; throw SocialError(words: tr("That took too long. Sign in again.")) }
            return false
        }
        #endif
        try await api.enter(second: code); return try await known()
    }
    /// Whether the first step still counts, so that another second code can be typed.
    func isHalfway() async -> Bool {
        #if DEBUG
        if demo { return demoHalfway }
        #endif
        return await api.isHalfway
    }
    #if DEBUG
    @ObservationIgnored private var demoSecond = Dump.args.contains("-second")
    @ObservationIgnored private var demoHalfway = false
    #endif
    /// Whether they have a second step; nil where it is not offered.
    func second() async -> Bool? {
        #if DEBUG
        if demo { return demoSecond }
        #endif
        // App Review goes in with a password alone, and must find it so the next time too.
        guard await api.account.email != Review.email, await api.offersSecond() else { return nil }
        return try? await api.hasSecond()
    }
    func beginSecond() async throws -> SocialAPI.Second {
        #if DEBUG
        if demo { return .init(id: UUID(), link: nil, key: "JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP") }
        #endif
        return try await api.beginSecond()
    }
    func finishSecond(_ s: SocialAPI.Second, code: String) async throws {
        #if DEBUG
        if demo { if code == "000000" { throw SocialError(words: tr("That code is wrong or too old.")) }; demoSecond = true; return }
        #endif
        do { try await api.finishSecond(s, code: code) }
        // Signed out from another phone meanwhile: a look at the account finds it, and the door comes.
        catch { if await api.ended { Task { await refresh() } }; throw error }
    }
    func endSecond() async throws {
        #if DEBUG
        if demo { demoSecond = false; return }
        #endif
        try await api.endSecond()
    }
    /// Somebody made their account here, or came in to it: they may be asked once whether they want a second step.
    private func cameIn(_ who: UUID) { if !defaults.bool(forKey: "offered \(who)") { defaults.set(Date.now, forKey: "came in") } }
    /// Whether to ask them now: within a day of that, where our server holds people to a second step and they have none.
    func asksToProtect() async -> Bool {
        #if DEBUG
        if demo { return signedIn && Dump.args.contains("-protect") }
        #endif
        guard let who = me?.id, let at = defaults.object(forKey: "came in") as? Date, abs(at.timeIntervalSinceNow) < 86_400 else { return false }
        return await second() == false && me?.id == who
    }
    /// They have answered, whichever way: from here on it is a switch in Account and security.
    func answeredProtect() {
        defaults.removeObject(forKey: "came in")
        if let me { defaults.set(true, forKey: "offered \(me.id)") }
    }
    /// The account's profile, asked of the server and not guessed: a lost answer must not ask an old friend for a new name.
    func known() async throws -> Bool {
        let v = visit
        guard let id = await here(), me == nil else { return signedIn }
        defaults.set(true, forKey: Vault.mark)
        let mine: [Profile] = try await api.get("profiles?select=\(Profile.own)&id=eq.\(id)", of: id)
        // Meanwhile somebody else can have begun to sign in here.
        guard await api.user == id, v == visit else { throw SocialError.closed }
        if me == nil, let p = mine.first(where: { $0.id == id }) { cameIn(id); remember(p); await refresh() }
        return me?.id == id
    }
    /// This phone forgets the account; the account and its plans stay on the server.
    func signOut() async {
        let v = visit
        await api.leave()
        if v == visit { clear() }
    }
    private func clear() {
        // What was said stays in Notification Centre otherwise. By the marks, too: the list of plans is empty when iOS has
        // only woken the app and the account was signed out from another phone.
        let said = defaults.dictionaryRepresentation().keys.compactMap { $0.wholeMatch(of: /(?:told|asked|off|new) (.+)/).map { String($0.1) } }
        hush(Set(said + plans.map(\.id.uuidString)).flatMap { ["chat \($0)", "invite \($0)"] })
        // Friends' plans were for this account: they are no business of the next one's.
        for p in PlanStore.all() where defaults.object(forKey: "host \(p.id)") as? Bool == false { PlanStore.remove(p.id); hush([TripWatch.id(p.id)]) }
        for key in [Vault.mark, "came in"] { defaults.removeObject(forKey: key) }
        Sent.clean(); URLCache.shared.removeAllCachedResponses()
        remember(nil); home = nil; faces = [:]; try? FileManager.default.removeItem(at: Self.facesFolder); friendships = []; plans = []; chats = [:]; waiting = []; failed = []; blocked = []
        // What was known of friends' plans stays, without the names, so another account does not take them for called off.
        calledOff = []; moved = []; theirs = theirs.map { var t = $0; t.host = nil; return t }
        feed.clear()
    }

    /// Makes the profile the first time; later it changes it.
    func introduce(name: String, handle: String) async throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines), handle = handle.lowercased()
        guard Kindness.clean(name), Kindness.clean(handle) else { throw SocialError(words: tr("That has words we do not allow.")) }
        #if DEBUG
        // The one the invented friends and plans know, so what was theirs before they signed out is theirs again.
        if demo { var p = me ?? Profile(id: plans.first?.owner ?? UUID(), handle: handle, name: name); p.name = name; p.handle = handle; me = p; return }
        #endif
        let v = visit
        guard let id = await here() else { throw SocialError.closed }
        await comeBack()
        var new = me ?? Profile(id: id, handle: handle, name: name); new.name = name; new.handle = handle
        if me == nil { try await api.call("profiles", "POST", new, of: id) }
        else { try await api.call("profiles?id=eq.\(id)", "PATCH", ["name": name, "handle": handle], of: id) }
        guard await api.user == id, v == visit else { throw SocialError.closed }
        if me == nil { cameIn(id) }
        remember(new)
    }
    /// After the app was deleted and installed again, the Keychain still has the account: its profile comes back.
    private func comeBack() async {
        let v = visit
        guard me == nil, let id = await api.user, let mine: [Profile] = try? await api.get("profiles?select=\(Profile.own)&id=eq.\(id)", of: id), let p = mine.first(where: { $0.id == id }),
              await api.user == id, v == visit, me == nil else { return }
        remember(p)
    }
    private func remember(_ p: Profile?) {
        me = p
        if let p, let d = try? JSONEncoder().encode(p) { defaults.set(d, forKey: "me") } else { defaults.removeObject(forKey: "me") }
    }

    /// The account and everything tied to it, gone from the server; what is on the phone stays.
    /// `apple`: a fresh code from Apple, when that is how they sign in.
    func deleteAccount(apple: String? = nil) async throws {
        #if DEBUG
        if demo { clear(); return }
        #endif
        // Only ever the account they were looking at as they said so. Under another key nothing goes: that one is shown first.
        let seen = me?.id, v = visit
        guard let id = await here() else { throw SocialError.closed }
        guard seen == nil || seen == id else { await refresh(); throw SocialError.server }
        // A failure here must not keep the account alive; Cursive can still be taken off in the iPhone's Settings.
        if let apple { try? await api.leaveApple(apple, of: id) }
        // The photo first: its file does not go with the account's rows.
        var photos = Set([me?.avatar_path].compactMap { $0 })
        if seen != nil, let all = try? await api.photos(of: id) { photos.formUnion(all) }
        if !photos.isEmpty { try await api.erase(Array(photos), of: id) }
        try await api.call("rpc/delete_account", of: id)
        await api.forget(id)
        // Somebody else signs in here already: what is on the phone by now is theirs.
        guard v == visit else { return }
        // The plans you shared went from the server with it: here they are the phone's own again. Friends' plans go.
        for p in PlanStore.all() {
            if defaults.string(forKey: "owner \(p.id)") == id.uuidString { for key in ["host", "owner"] { defaults.removeObject(forKey: "\(key) \(p.id)") } }
            else if theirs.contains(where: { $0.id == p.id && $0.account == id }) { forget(p.id) }
        }
        clear()
        // No friend's plan is left on the phone that could be taken for called off.
        theirs = []
    }

    // MARK: Profile

    /// Where you are from, in your words; friends see it.
    private(set) var home: String?
    private struct Home: Codable { var user_id: UUID, home_area: String? }
    func homeOf(_ id: UUID) async -> String? {
        #if DEBUG
        if demo { return id == me?.id ? home : "Berkeley, California" }
        #endif
        let rows: [Home]? = try? await get("profile_private?select=user_id,home_area&user_id=eq.\(id)")
        let said = rows?.first?.home_area
        if id == me?.id, rows != nil { home = said }
        return said?.plain
    }
    func setHome(_ s: String) async throws {
        let s = s.trimmingCharacters(in: .whitespacesAndNewlines).cut(80), new = s.isEmpty ? nil : s
        guard let me, new != home else { return }
        guard Kindness.clean(s) else { throw SocialError(words: tr("That has words we do not allow.")) }
        #if DEBUG
        if demo { home = new; return }
        #endif
        let there: [Home] = try await get("profile_private?select=user_id,home_area&user_id=eq.\(me.id)")
        if there.isEmpty { try await call("profile_private", "POST", Home(user_id: me.id, home_area: new)) }
        else { try await call("profile_private?user_id=eq.\(me.id)", "PATCH", ["home_area": new]) }
        home = new
    }

    /// Photos of people already fetched, by path. A new photo has a new path, so none is ever stale.
    private(set) var faces: [String: UIImage] = [:]
    nonisolated static let facesFolder = URL.cachesDirectory.appending(path: "faces")
    func fetchFace(_ path: String) async {
        guard faces[path] == nil, let who = me?.id else { return }
        // In a folder for each account: who may see a photo is the server's to say, and it said so to this one.
        let folder = Self.facesFolder.appending(path: who.uuidString), file = folder.appending(path: path.replacing("/", with: " "))
        if let d = try? Data(contentsOf: file) {
            if let i = Self.face(d) { faces[path] = i; return }
            try? FileManager.default.removeItem(at: file)
        }
        guard let d = try? await api.photo(path, of: who), me?.id == who, let i = Self.face(d) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? d.write(to: file); faces[path] = i
    }
    /// The photo in a file somebody else put there. A small file can hold a picture that takes all the phone's memory, so
    /// its size is read first: ours are 512 by 512. A file can also hold several: the one opened is the one measured.
    nonisolated static func face(_ d: Data) -> UIImage? {
        guard let file = CGImageSourceCreateWithData(d as CFData, nil), let about = CGImageSourceCopyPropertiesAtIndex(file, 0, nil) as? [CFString: Any],
              let w = about[kCGImagePropertyPixelWidth] as? Int, let h = about[kCGImagePropertyPixelHeight] as? Int, max(w, h) <= 1_024 else { return nil }
        return CGImageSourceCreateImageAtIndex(file, 0, nil).map { UIImage(cgImage: $0) }
    }
    /// A new photo, or none. The picture is drawn again small and square, so nothing the camera wrote into the file
    /// (where and when it was taken) ever leaves the phone.
    func setFace(_ image: UIImage?) async throws {
        guard var p = me else { return }
        let old = p.avatar_path, jpeg = image.map(Self.square)
        p.avatar_path = jpeg.map { _ in "\(p.id.uuidString.lowercased())/\(UUID().uuidString.lowercased()).jpg" }
        if let path = p.avatar_path, let jpeg { faces[path] = UIImage(data: jpeg) }
        #if DEBUG
        if demo { me = p; return }
        #endif
        // What a bad connection left behind goes first: the server keeps ten at most. Which photo is in use, the server says:
        // another phone can have changed it.
        if jpeg != nil, let all = try? await api.photos(of: p.id), let mine: [Profile] = try? await get("profiles?select=\(Profile.own)&id=eq.\(p.id)"), let now = mine.first {
            let loose = all.filter { $0 != now.avatar_path }
            if !loose.isEmpty { try? await api.erase(loose, of: p.id) }
        }
        if let path = p.avatar_path, let jpeg { try await api.upload(jpeg, to: path, of: p.id) }
        try await call("profiles?id=eq.\(p.id)", "PATCH", ["avatar_path": p.avatar_path])
        remember(p)
        if let old { try? await api.erase([old], of: p.id) }
    }
    nonisolated static func square(_ image: UIImage) -> Data {
        let side = 512.0, scale = side / max(1, min(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).jpegData(withCompressionQuality: 0.82) { _ in
            image.draw(in: CGRect(origin: CGPoint(x: (side - size.width) / 2, y: (side - size.height) / 2), size: size))
        }
    }

    // MARK: Security

    func setFindable(_ on: Bool) async throws {
        guard var p = me else { return }
        p.findable = on
        #if DEBUG
        if demo { me = p; return }
        #endif
        try await call("profiles?id=eq.\(p.id)", "PATCH", ["findable": on]); remember(p)
    }
    func devices() async throws -> [SignedIn] {
        #if DEBUG
        if demo { return [.init(id: UUID(), device: "iPhone, iOS 27.2", started: .now - 86_400 * 9, seen: .now, this: true), .init(id: UUID(), device: "iPhone, iOS 26.4", started: .now - 86_400 * 80, seen: .now - 86_400 * 12, this: false)] }
        #endif
        return try SocialAPI.decode([SignedIn].self, try await call("rpc/my_sessions"))
    }
    func signOut(_ d: SignedIn) async throws {
        #if DEBUG
        if demo { return }
        #endif
        try await call("rpc/end_session", "POST", ["sid": d.id])
    }
    func signOutOthers() async throws {
        #if DEBUG
        if demo { return }
        #endif
        guard let me else { throw SocialError.closed }
        try await api.leaveOthers(of: me.id)
    }
    /// Everything the server has about you, as a file for the share sheet.
    func myData() async throws -> URL {
        var data = Data("{}".utf8)
        #if DEBUG
        if !demo { data = try await call("rpc/my_data") }
        #else
        data = try await call("rpc/my_data")
        #endif
        let any = try JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)
        let file = URL.temporaryDirectory.appending(path: "Cursive data.json")
        try JSONSerialization.data(withJSONObject: any, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes, .fragmentsAllowed]).write(to: file, options: .completeFileProtection)
        return file
    }
    /// The people you blocked, from the server, so another phone has them too.
    func loadBlocked() async {
        #if DEBUG
        if demo { return }
        #endif
        if let d = try? await call("rpc/my_blocks"), let list = try? SocialAPI.decode([Profile].self, d) { blocked = list }
    }

    // MARK: Reading

    /// Friends, plans and what is new in each chat.
    func refresh() async {
        #if DEBUG
        if demo { return }
        #endif
        _ = await here()
        await comeBack()
        guard let me else { return }
        asks += 1; let ask = asks
        async let f: [Friendship]? = try? get("friendships?select=id,requester,addressee,status,from:profiles!friendships_requester_fkey(\(Profile.fields)),to:profiles!friendships_addressee_fkey(\(Profile.fields))")
        let day = Date.now.addingTimeInterval(-86_400).formatted(.iso8601)
<<<<<<< HEAD
        async let p: [Readable]? = try? api.get("plans?select=id,owner,invite_code,details,plan_members(user_id,rsvp,profiles(\(Profile.fields)))&starts_at=gt.\(day)&order=starts_at")
        if let f = await f { friendships = f; feed.keep(friends.map(\.id)) }
=======
        async let p: [Readable]? = try? get("plans?select=id,owner,invite_code,details,plan_members(user_id,rsvp,profiles(\(Profile.fields)))&starts_at=gt.\(day)&order=starts_at")
        if let f = await f, self.me?.id == me.id { friendships = f }
>>>>>>> agent/faults
        if let all = await p, ask > taken {
            let p = all.compactMap(\.plan)
            let gone = await missing(in: p, for: me.id)
            // Meanwhile a newer list can have come, a plan can have been cancelled here, or the account be another.
            if ask > taken, self.me?.id == me.id {
                taken = ask
                for g in gone { forget(g.plan.id); if !g.left { calledOff = (calledOff.filter { $0.id != g.plan.id } + [g.plan]).sorted { $0.moment < $1.moment } } }
                plans = p; follow()
            }
        }
        let out = await api.user == nil
        guard self.me?.id == me.id else { return }
        // Signed out from another phone: as if it was done here, since the next to sign in can be someone else.
<<<<<<< HEAD
        if await api.user == nil { clear(); return }
        await feed.hear()
=======
        if out { clear(); return }
>>>>>>> agent/faults
        for plan in plans where [.yes, .maybe].contains(plan.answer(of: me.id)) {
            guard self.me?.id == me.id else { return }
            guard await read(plan.id) else { continue }
            // There is a connection again: what did not go before goes now.
            for m in waiting where m.plan_id == plan.id && failed.contains(m.id) && refused[m.id] == nil { await post(m) }
        }
    }

    /// The newest hundred messages of a chat. False when they did not come.
    @discardableResult func read(_ plan: UUID) async -> Bool {
        #if DEBUG
        if demo { return true }
        #endif
        guard let new: [ChatMessage] = try? await get("messages?plan_id=eq.\(plan)&order=created_at.desc&limit=100") else { return false }
        let sorted = Array(new.reversed())
        if chats[plan] != sorted { chats[plan] = sorted }
        let there = Set(new.map(\.id))
        if waiting.contains(where: { there.contains($0.id) }) { waiting.removeAll { there.contains($0.id) }; failed.subtract(there) }
        return true
    }

    /// What the chat shows: the server's messages, then those still on their way.
    func messages(_ plan: UUID) -> [ChatMessage] { (chats[plan] ?? []) + waiting.filter { $0.plan_id == plan } }
    /// A count the screens redraw for, since what was seen is kept outside the observed state.
    private var looks = 0
    func seen(_ plan: UUID) {
        guard let last = chats[plan]?.last?.created_at.timeIntervalSince1970, last > defaults.double(forKey: "seen \(plan)") else { return }
        defaults.set(last, forKey: "seen \(plan)"); looks += 1
        hush(["chat \(plan)"])
    }
    /// An invitation that was on the screen is not news any more.
    func saw(invitation plan: UUID) { defaults.set(true, forKey: "asked \(plan)"); hush(["invite \(plan)"]) }
    func unread(_ plan: UUID) -> Int {
        _ = looks
        let since = defaults.double(forKey: "seen \(plan)")
        return (chats[plan] ?? []).count { $0.sender != me?.id && $0.created_at.timeIntervalSince1970 > since }
    }

    // MARK: Chat

    func say(_ text: String, in plan: UUID) async {
        guard let me else { return }
        var left = text.trimmingCharacters(in: .whitespacesAndNewlines), parts: [ChatMessage] = []
        // The server takes 2,000 a message: the rest goes in a next one, and nothing is lost.
        while case let part = left.cut(2_000), !part.isEmpty {
            left = String(left.dropFirst(part.count))
            parts.append(ChatMessage(id: UUID(), plan_id: plan, sender: me.id, body: part, created_at: .now))
        }
        // All kept before the first goes: the app can be closed while that one is on its way.
        waiting += parts
        // One that is gone meanwhile, as after signing out, stays away.
        for m in parts where waiting.contains(where: { $0.id == m.id }) { await post(m) }
    }
    /// Sends it, or sends it again. The same id both times, so it can never be there twice.
    func post(_ m: ChatMessage) async {
        guard m.sender == me?.id else { return }
        if !waiting.contains(where: { $0.id == m.id }) { waiting.append(m) }
        failed.remove(m.id); refused[m.id] = nil
        #if DEBUG
        if demo { waiting.removeAll { $0.id == m.id }; chats[m.plan_id, default: []].append(m); return }
        #endif
        struct New: Encodable { var id: UUID, plan_id: UUID, sender: UUID, body: String }
        do { try await call("messages", "POST", New(id: m.id, plan_id: m.plan_id, sender: m.sender, body: m.body)); await read(m.plan_id) }
        catch {
            // It may have arrived with only the answer lost.
            await read(m.plan_id)
            if waiting.contains(where: { $0.id == m.id }) {
                failed.insert(m.id)
                if let e = error as? SocialError, ![.offline, .server, .closed].contains(e) { refused[m.id] = e.words }
            }
        }
    }
    func drop(_ m: ChatMessage) { waiting.removeAll { $0.id == m.id }; failed.remove(m.id); refused[m.id] = nil }

    // MARK: Plans

    /// Puts the plan on the server once, and gives the words to send with its link.
    @discardableResult func share(_ plan: Plan) async throws -> SharedPlan {
        if let there = shared(plan) { return there }
        guard let me else { throw SocialError.closed }
        struct New: Encodable { var id: UUID, owner: UUID, place_ref: String, place_name: String, place_lat: Double, place_lon: Double, starts_at: Date, details: Plan }
        let p = plan.forFriends
        do {
            try await call("plans", "POST", New(id: p.id, owner: me.id, place_ref: p.placeID, place_name: p.placeName, place_lat: p.lat, place_lon: p.lon, starts_at: p.moment, details: p))
            // Known at once, also when the list does not come after it.
            markOwn(p.id, of: me.id)
        }
        catch let e as SocialError where e != .server { throw e } catch {}
        await refresh()
        // Refused, but there from an earlier try: fine. Not there: it really failed.
        guard let there = shared(plan) else { throw SocialError.server }
        return there
    }
    /// False for a friend's plan, also while the server's list is not loaded.
    func mayMove(_ plan: Plan) -> Bool { shared(plan).map(hosts) ?? (defaults.object(forKey: "host \(plan.id)") as? Bool ?? true) }
    /// Whether the server has it, for others to open; also while its list is not loaded.
    func isShared(_ plan: Plan) -> Bool { shared(plan) != nil || defaults.object(forKey: "host \(plan.id)") != nil }
    /// A plan at its new time: on this phone, and for a shared one on the server, where everyone reads it. Only the
    /// host can move a shared plan.
    func move(_ plan: Plan) async throws {
        if let there = shared(plan) {
            guard hosts(there) else { return }
            struct New: Encodable { var starts_at: Date, details: Plan }
            var changed = there; changed.details = plan.forFriends
            #if DEBUG
            if demo { if let i = plans.firstIndex(of: there) { plans[i] = changed }; PlanStore.save(plan); return }
            #endif
            try await call("plans?id=eq.\(there.id)", "PATCH", New(starts_at: plan.moment, details: changed.details))
            // A list asked for before this would move it back.
            taken = asks
            if let i = plans.firstIndex(of: there) { plans[i] = changed }
        } else if let host = defaults.object(forKey: "host \(plan.id)") as? Bool {
            // Shared, but the server's list is not here: moving it only on this phone would tell the friends nothing.
            if host { try ours(plan); throw SocialError.offline }
            return
        }
        // Not written, as on a full phone: said, instead of a plan that is gone at the next start.
        guard PlanStore.save(plan) else { throw SocialError.server }
    }
    /// The server says yes to a change of what is another account's too, and changes nothing.
    private func ours(_ plan: Plan) throws {
        guard let me, defaults.string(forKey: "owner \(plan.id)") ?? me.id.uuidString == me.id.uuidString
        else { throw SocialError(words: tr("Sign in to the account you shared it from. Your friends still have this plan.")) }
    }
    /// Calls a plan off. One of your own that friends can see goes from the server first, and everyone in it, the chat
    /// and the lists with it; only then from this phone, so when it fails nothing is lost. Somebody else's: you leave it.
    func cancel(_ plan: Plan) async throws {
        if let there = shared(plan), !hosts(there) { return try await answer(.no, to: there) }
        if isShared(plan) {
            // A friend's, while the server's list is not here to say no in.
            guard mayMove(plan) else { throw SocialError.offline }
            try ours(plan)
            #if DEBUG
            if demo { forget(plan.id); return }
            #endif
            try await call("plans?id=eq.\(plan.id)", "DELETE")
            taken = asks
        }
        forget(plan.id)
    }
    /// Everything this phone keeps for a plan goes, and what waits for it. Only the mark of a friend's plan stays: a
    /// ticket that is still open must not turn into one of your own.
    private func forget(_ id: UUID) {
        PlanStore.remove(id)
        plans.removeAll { $0.id == id }; chats[id] = nil
        failed.subtract(waiting.filter { $0.plan_id == id }.map(\.id)); waiting.removeAll { $0.plan_id == id }
        theirs.removeAll { $0.id == id }; moved.removeAll { $0.id == id }
        for key in ["seen", "told", "asked", "calendar", "new"] { defaults.removeObject(forKey: "\(key) \(id)") }
        if defaults.object(forKey: "host \(id)") as? Bool == true { for key in ["host", "owner"] { defaults.removeObject(forKey: "\(key) \(id)") } }
        hush([TripWatch.id(id), "chat \(id)", "invite \(id)"])
    }

    /// Friends' plans that were called off, soonest first, each until it has been read; a day after its time it says
    /// nothing any more.
    private(set) var calledOff: [FriendPlan] {
        get { access(keyPath: \.calledOff); return kept("called off").filter { $0.moment > .now - Self.freeAfter } }
        set { withMutation(keyPath: \.calledOff) { keep(newValue, "called off") } }
    }
    /// Friends' plans you are coming to that the host has moved, at their new time, each until it has been read. Kept,
    /// since any look at the server while the app is open takes in the new time and says nothing.
    private(set) var moved: [FriendPlan] {
        get { access(keyPath: \.moved); return kept("moved").filter { $0.moment > .now } }
        set { withMutation(keyPath: \.moved) { keep(newValue, "moved") } }
    }
    func putAway(_ p: FriendPlan) {
        calledOff.removeAll { $0.id == p.id }; moved.removeAll { $0.id == p.id }
        for key in ["off", "new"] { defaults.removeObject(forKey: "\(key) \(p.id)") }
        hush(["invite \(p.id)"])
    }
    /// What friends changed and this phone has not told yet, for someone who is not looking: plans called off, and new times.
    func changed() -> [(id: UUID, place: String, words: String)] {
        let off = calledOff.filter { !defaults.bool(forKey: "off \($0.id)") }.map { (id: $0.id, place: $0.place, words: $0.words) }
        let new = moved.filter { defaults.double(forKey: "new \($0.id)") != $0.moment.timeIntervalSince1970 }.map { (id: $0.id, place: $0.place, words: $0.time) }
        return off + new
    }
    func told(_ id: UUID) {
        if let m = moved.first(where: { $0.id == id }) { defaults.set(m.moment.timeIntervalSince1970, forKey: "new \(id)") } else { defaults.set(true, forKey: "off \(id)") }
    }
    /// Friends' plans still ahead as the server last gave them, invitations too. By these it is known what a new list lacks.
    private(set) var theirs: [FriendPlan] { get { kept("theirs") } set { keep(newValue, "theirs") } }
    private func kept(_ key: String) -> [FriendPlan] { defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([FriendPlan].self, from: $0) } ?? [] }
    private func keep(_ list: [FriendPlan], _ key: String) { defaults.set(try? JSONEncoder().encode(list), forKey: key) }

    /// The friends' plans still ahead that a new list from the server has not: called off, or `left`, when you said no on
    /// another phone. The server is asked which; with no answer to that none is given, and the next list tries again.
    private func missing(in list: [SharedPlan], for me: UUID) async -> [(plan: FriendPlan, left: Bool)] {
        // A copy from before friends' plans were remembered has only its mark.
        let all = PlanStore.all(), copies = all.filter { p in defaults.object(forKey: "host \(p.id)") as? Bool == false && !theirs.contains { $0.id == p.id } }
        // Your own too: cancelled on another phone of yours, it goes from this one, and that is no news.
        let own = all.filter { defaults.string(forKey: "owner \($0.id)") == me.uuidString }
        let known = theirs + (copies + own).map { FriendPlan(id: $0.id, account: me, place: $0.placeName, moment: $0.moment, zone: $0.zone) }
        let gone = known.filter { k in k.account == me && k.moment > .now && !list.contains { $0.id == k.id } }
        guard !gone.isEmpty else { return [] }
        struct Mine: Decodable { var plan_id: UUID, rsvp: Member.Answer }
        guard let mine: [Mine] = try? await get("plan_members?select=plan_id,rsvp&user_id=eq.\(me)&plan_id=in.(\(gone.map(\.id.uuidString).joined(separator: ",")))") else { return [] }
        return gone.compactMap { g in
            switch mine.first(where: { $0.plan_id == g.id })?.rsvp {
            case nil: (g, own.contains { $0.id == g.id })
            case .no: (g, true)
            // The server still counts you in: the next list has it.
            default: nil
            }
        }
    }

    /// Your own plan on the server, also known while its list is not here; and whose it is.
    private func markOwn(_ id: UUID, of account: UUID) { defaults.set(true, forKey: "host \(id)"); defaults.set(account.uuidString, forKey: "owner \(id)") }

    /// Put in the person's calendar from here. It stays there when the plan is cancelled, and that has to be said.
    func savedToCalendar(_ plan: Plan) { defaults.set(plan.moment, forKey: "calendar \(plan.id)") }
    func inCalendar(_ plan: Plan) -> Bool { defaults.object(forKey: "calendar \(plan.id)") != nil }
    /// Moved since, here or by its host: Apple's editor gives no way to change what it saved.
    func calendarIsOld(_ plan: Plan) -> Bool { (defaults.object(forKey: "calendar \(plan.id)") as? Date).map { abs($0.timeIntervalSince(plan.moment)) > 60 } ?? false }

    /// A friend's plan the host has moved: this phone's copy moves with it.
    private func follow() {
        for p in plans { if hosts(p) { markOwn(p.id, of: p.owner) } else { defaults.set(false, forKey: "host \(p.id)") } }
        if let me {
            let was = theirs
            theirs = plans.filter { !hosts($0) }.map { p in
                FriendPlan(id: p.id, account: me.id, place: p.details.placeName, moment: p.details.moment, host: p.host?.profiles?.name.split(separator: " ").first.map(String.init), zone: p.details.clock.identifier)
            } + theirs.filter { t in t.moment > .now && !plans.contains { $0.id == t.id } }
            let new = theirs.filter { t in
                let coming = plans.contains { $0.id == t.id && [.yes, .maybe].contains($0.answer(of: me.id)) }
                return coming && was.contains { $0.id == t.id && $0.account == me.id && abs($0.moment.timeIntervalSince(t.moment)) > 60 }
            }
            if !new.isEmpty { moved = moved.filter { m in !new.contains { $0.id == m.id } } + new }
        }
        // Back in the list, so not off after all.
        if calledOff.contains(where: { c in plans.contains { $0.id == c.id } }) { calledOff.removeAll { c in plans.contains { $0.id == c.id } } }
        let mine = PlanStore.all()
        // Your own, moved on another phone or with the answer lost: this copy moves too, and keeps its drive and its people.
        for p in plans where hosts(p) {
            if let have = mine.first(where: { $0.id == p.id }), abs(have.moment.timeIntervalSince(p.details.moment)) > 60 {
                // No forecast is at hand here: the verdict is the one the new hour was chosen with, and the warnings go by it.
                var new = have.moved(to: p.details.moment, hours: []); new.chance = p.details.chance; new.weather = p.details.weather
                PlanStore.save(new)
            }
        }
        for p in plans where !hosts(p) && [.yes, .maybe].contains(p.answer(of: me?.id)) {
            // None: this phone was signed out in between, and gave its copy away.
            if let have = mine.first(where: { $0.id == p.id }), abs(have.moment.timeIntervalSince(p.details.moment)) <= 60 { continue }
            PlanStore.save(p.details, fromFriend: true)
        }
    }
    /// How many were asked now; the others already were.
    @discardableResult func invite(_ friends: [UUID], to plan: SharedPlan) async throws -> Int {
        struct New: Encodable { var plan_id: UUID, user_id: UUID }
        // Since the page was opened one of them can have come by the link, or have ended the friendship, and the server
        // refuses all for one.
        await refresh()
        let there = (plans.first { $0.id == plan.id } ?? plan).plan_members
        let new = friends.filter { f in !there.contains { $0.user_id == f } }, able = new.filter { f in self.friends.contains { $0.id == f } }
        if able.isEmpty, !new.isEmpty { throw SocialError.server }
        if !able.isEmpty { try await call("plan_members", "POST", able.map { New(plan_id: plan.id, user_id: $0) }) }
        await refresh()
        return able.count
    }
    /// Opens an invitation by its code; nil when there is none.
    func open(_ code: String) async throws -> SharedPlan? {
        #if DEBUG
        if demo {
            // As the server does: whoever opens the link is asked.
            guard let me, let i = plans.firstIndex(where: { $0.invite_code == code }) else { return nil }
            if plans[i].answer(of: me.id) == nil { plans[i].plan_members.append(.init(user_id: me.id, rsvp: .invited, profiles: me)) }
            return plans[i]
        }
        #endif
        let id = try JSONDecoder().decode(UUID?.self, from: try await call("rpc/join_plan", "POST", ["code": code]))
        guard let id else { return nil }
        saw(invitation: id)
        await refresh()
        // It is there and you are in it: the list did not come, or this version cannot read the plan. Not "over".
        guard let plan = plans.first(where: { $0.id == id }) else { throw SocialError.server }
        return plan
    }
    func answer(_ a: Member.Answer, to plan: SharedPlan) async throws {
        // The host's own plan is never answered, or replaced by the copy friends get.
        guard let me, !hosts(plan) else { return }
        #if DEBUG
        if demo { if let i = plans.firstIndex(of: plan), let j = plan.plan_members.firstIndex(where: { $0.user_id == me.id }) { plans[i].plan_members[j].rsvp = a }; return }
        #endif
        try await call("plan_members?plan_id=eq.\(plan.id)&user_id=eq.\(me.id)", "PATCH", ["rsvp": a.rawValue])
        taken = asks
        if a == .no { forget(plan.id) } else { PlanStore.save(plan.details, fromFriend: true) }
        await refresh()
    }

    // MARK: Friends

    func find(_ handle: String) async throws -> Profile? {
        let found: [Profile] = try SocialAPI.decode([Profile].self, try await call("rpc/find_profile", "POST", ["h": Social.handle(handle)]))
        return found.first
    }
    func ask(_ p: Profile) async throws {
        guard let me else { throw SocialError.closed }
        // They may have asked since the last look.
        await refresh()
        if friends.contains(where: { $0.id == p.id }) { return }
        if let theirs = asking.first(where: { $0.requester == p.id }) { return try await accept(theirs) }
        struct New: Encodable { var requester: UUID, addressee: UUID }
        try await call("friendships", "POST", New(requester: me.id, addressee: p.id))
        await refresh()
    }
    func accept(_ f: Friendship) async throws { try await call("friendships?id=eq.\(f.id)", "PATCH", ["status": "accepted"]); await refresh() }
    /// Ends a friendship, or says no to a request.
    func remove(_ p: Profile) async throws {
        let all = friendships.filter { $0.requester == p.id || $0.addressee == p.id }
        #if DEBUG
        if demo { friendships.removeAll(where: all.contains); feed.forget(p.id); return }
        #endif
<<<<<<< HEAD
        for f in all { try await api.call("friendships?id=eq.\(f.id)", "DELETE") }
        feed.forget(p.id)
=======
        for f in all { try await call("friendships?id=eq.\(f.id)", "DELETE") }
>>>>>>> agent/faults
        await refresh()
    }

    /// The people you blocked. The server hides their profiles, so their names are kept here.
    private(set) var blocked: [Profile] {
        get { access(keyPath: \.blocked); return defaults.data(forKey: "blocked").flatMap { try? JSONDecoder().decode([Profile].self, from: $0) } ?? [] }
        set { withMutation(keyPath: \.blocked) { defaults.set(try? JSONEncoder().encode(newValue), forKey: "blocked") } }
    }
    func block(_ p: Profile) async throws {
        guard let me else { return }
        #if DEBUG
        if demo { friendships.removeAll { $0.requester == p.id || $0.addressee == p.id }; feed.forget(p.id, blocked: true); return }
        #endif
        try await call("blocks", "POST", ["blocker": me.id, "blocked": p.id])
        blocked = blocked.filter { $0.id != p.id } + [p]
        feed.forget(p.id, blocked: true)
        // The server takes you out of the plans they host.
        taken = asks
        for plan in plans where plan.owner == p.id { forget(plan.id) }
        await refresh()
    }
    func unblock(_ p: Profile) async throws { try await call("blocks?blocked=eq.\(p.id)", "DELETE"); blocked.removeAll { $0.id == p.id }; await refresh() }
    func report(message: ChatMessage? = nil, person: Profile? = nil, reason: String) async throws {
        guard let me else { return }
        #if DEBUG
        if demo { return }
        #endif
        struct New: Encodable { var reporter: UUID, target_user: UUID?, message_id: UUID?, reason: String }
        try await call("reports", "POST", New(reporter: me.id, target_user: person?.id, message_id: message?.id, reason: reason))
    }

    // MARK: Words

    /// A username from what was typed: "@Maya Lin" is "mayalin".
    nonisolated static func handle(_ s: String) -> String { String(s.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == ".") }.prefix(20)) }
    /// The digits of a code as the server knows them: an Arabic, Persian or Hindi keypad types its own.
    nonisolated static func digits(_ s: String, most: Int = 6) -> String { String(s.compactMap(\.wholeNumberValue).filter { $0 < 10 }.map { String($0) }.joined().prefix(most)) }
    /// The code in a link, typed alone, or somewhere in the whole message.
    nonisolated static func code(in s: String) -> String? {
        if let m = s.firstMatch(of: /[?&]code=([A-Za-z0-9_-]{12})(?![A-Za-z0-9_-])/) { return String(m.1) }
        let last = s.trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: { "/=".contains($0) }).last.map(String.init) ?? ""
        return last.wholeMatch(of: /[A-Za-z0-9_-]{12}/) == nil ? nil : last
    }
    /// A web address, since Messages makes only those tappable; it opens the app.
    nonisolated static func link(_ code: String) -> URL? { PlacesAPI.live.base.map { $0.appending(path: "functions/v1/join").appending(queryItems: [URLQueryItem(name: "code", value: code)]) } }

    /// In the background: one message for what came since the last look. Only where notifications are already allowed.
    func tellNew() async {
        guard signedIn else { return }
        SkyAlerts.askForRefresh()
        guard await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .authorized else { return }
        await refresh()
        for c in changed() {
            let note = UNMutableNotificationContent()
            note.title = c.place; note.body = c.words; note.sound = .default
            // Under an invitation's name: a tap opens Plans, which says the same.
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "invite \(c.id)", content: note, trigger: nil))
            told(c.id)
        }
        for plan in plans {
            guard unread(plan.id) > 0, let last = chats[plan.id]?.last(where: { $0.sender != me?.id }), defaults.string(forKey: "told \(plan.id)") != last.id.uuidString else { continue }
            let note = UNMutableNotificationContent()
            note.title = plan.details.placeName; note.sound = .default
            note.body = outside(last, in: plan)
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "chat \(plan.id)", content: note, trigger: nil))
            defaults.set(last.id.uuidString, forKey: "told \(plan.id)")
        }
        for plan in invitations where !defaults.bool(forKey: "asked \(plan.id)") {
            let note = UNMutableNotificationContent()
            note.title = plan.details.placeName; note.body = outside(plan); note.sound = .default
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "invite \(plan.id)", content: note, trigger: nil))
            defaults.set(true, forKey: "asked \(plan.id)")
        }
    }

    /// What a notice says of a message, and of an invitation. Somebody who is no friend stands there by the username too, as
    /// inside the app. Where the iPhone locks Cursive, iOS itself shows none of it.
    func outside(_ last: ChatMessage, in plan: SharedPlan) -> String {
        "\(plan.plan_members.first { $0.user_id == last.sender }?.called(friends) ?? tr("Someone")): \(Kindness.mild(last.body))"
    }
    func outside(_ plan: SharedPlan) -> String {
        guard let host = plan.host else { return tr("A friend asked you along.") }
        return tr("\(host.called(friends)) asked you along.")
    }

    #if DEBUG
    /// -social: three invented friends, one plan with a chat and one invitation, with no server.
    private func sample() {
        demo = true
        let you = Profile(id: UUID(), handle: "sam", name: "Sam Ortiz"), maya = Profile(id: UUID(), handle: "mayalin", name: "Maya Lin"), eli = Profile(id: UUID(), handle: "elipark", name: "Eli Park"), noor = Profile(id: UUID(), handle: "noor", name: "Noor Haddad")
        me = you
        friendships = [.init(id: UUID(), requester: you.id, addressee: maya.id, status: "accepted", from: you, to: maya), .init(id: UUID(), requester: eli.id, addressee: you.id, status: "accepted", from: eli, to: you),
                       .init(id: UUID(), requester: noor.id, addressee: you.id, status: "pending", from: noor, to: you)]
        var three = PlanStore.fixture()
        // -tripfixture: the first plan is the trip one; -tripguest: Maya's, and you are coming.
        if Dump.args.contains("-tripfixture") { three[0] = PlanStore.tripFixture() }
        plans = [SharedPlan(id: three[0].id, owner: you.id, invite_code: "abcdefghijkl", details: three[0], plan_members: [.init(user_id: you.id, rsvp: .yes, profiles: you), .init(user_id: maya.id, rsvp: .yes, profiles: maya), .init(user_id: eli.id, rsvp: .maybe, profiles: eli)]),
                 SharedPlan(id: three[2].id, owner: maya.id, invite_code: "abcdefghijkm", details: three[2], plan_members: [.init(user_id: maya.id, rsvp: .yes, profiles: maya), .init(user_id: you.id, rsvp: .invited, profiles: you)])]
        if Dump.args.contains("-tripguest") { plans[0].owner = maya.id }
        // -calledoff: one of Eli's, called off since you last looked.
        calledOff = Dump.args.contains("-calledoff") ? [FriendPlan(id: UUID(), account: you.id, place: "Mount Diablo", moment: Calendar.current.date(bySettingHour: 7, minute: 10, second: 0, of: .now + 4 * 86_400)!, host: "Eli")] : []
        // -moved: another of Eli's, at a new time since you last looked.
        moved = Dump.args.contains("-moved") ? [FriendPlan(id: UUID(), account: you.id, place: "Mission Peak", moment: Calendar.current.date(bySettingHour: 16, minute: 40, second: 0, of: .now + 3 * 86_400)!, host: "Eli")] : []
        let said: [(Profile, String, Double)] = [(maya, "Forecast says fog under 1,500 feet tomorrow", 95), (maya, "We might stand right above it", 94), (you, "I’m in. Leaving at 5:50?", 61), (eli, "Can someone pick me up on the way?", 22), (you, "I’ll bring coffee for everyone", 20), (maya, "I can. Be ready at 5:40", 4)]
        defaults.set(Date.now.timeIntervalSince1970 - 21 * 60, forKey: "seen \(three[0].id)")
        chats[three[0].id] = said.map { .init(id: UUID(), plan_id: three[0].id, sender: $0.0.id, body: $0.1, created_at: .now - $0.2 * 60) }
    }
    #endif
}

extension Plan {
    /// The plan as friends get it: never the drive from your door, your contacts or their numbers.
    var forFriends: Plan {
        var p = self
        p.drive = []; p.driveMinutes = nil; p.driveMetres = nil; p.crew = []; p.shot = nil
        p.steps.removeAll { $0.title == "Leave" }
        return p
    }
    /// The message with the link that opens this plan in Cursive, and the code for typing.
    func message(code: String) -> String {
        guard let link = Social.link(code) else { return message }
        return tr("\(Tongue.known(momentName)) at \(placeName) on \(moment.formatted(.dateTime.weekday(.wide).month().day().at(clock))). Want to come?\nThis plan is free for you in Cursive.\n\(link.absoluteString)\nOr tap “Enter invite code” there and paste \(code)")
    }
}

/// Words nobody has to read here. The server refuses them too; this list hides what an older message may hold.
enum Kindness {
    private static var bad: Regex<(Substring, Substring, Substring?, Substring?)> { /(?i)\b(n[i1]gg(er|a)s?|f[a4]gg?[o0]ts?|k[i1]kes?|sp[i1]cs?|tr[a4]nn(y|ies)|r[e3]t[a4]rds?|c[u]nts?|kys|kill yourself)\b/ }
    static func clean(_ s: String) -> Bool { s.firstMatch(of: bad) == nil }
    static func mild(_ s: String) -> String { s.replacing(bad) { String(repeating: "•", count: $0.output.0.count) } }
}
