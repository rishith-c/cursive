import CryptoKit
import UIKit
import Foundation
import Security
import UserNotifications

/// What went wrong with friends or chat, in words a screen can show as they are.
struct SocialError: Error, Equatable {
    var words: String
    static let offline = SocialError(words: "No connection. Try again when you are online.")
    static let server = SocialError(words: "That did not work. Try again in a moment.")
    static let closed = SocialError(words: "Friends are not open yet. You can still send the plan as a message.")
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
    var name: String { profiles?.name ?? "Someone" }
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

struct ChatMessage: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var plan_id: UUID
    var sender: UUID
    var body: String
    var created_at: Date
}

/// The connection to our server for one signed-in person. They come in by a code sent to their email, by Apple or by
/// Google, never with a password (but App Review, `Review`); the key they get lives in this phone's Keychain.
actor SocialAPI {
    struct Session: Codable, Sendable { var access_token: String, refresh_token: String, expires_at: Double, user: User
        struct User: Codable, Sendable { var id: UUID; var email: String?; var user_metadata: About?; var app_metadata: How? }
        struct How: Codable, Sendable { var provider: String? }
        /// What Google or Apple says about them; an email alone says nothing.
        struct About: Codable, Sendable { var full_name: String? }
    }
    private let base: URL?, key: String?, vault: String
    private let send: @Sendable (URLRequest) async throws -> (Data, URLResponse)
    private var session: Session?
    private var renewing: Task<Session, any Error>?
    /// The server refused the renewal itself (not a failure of its own).
    private var gone = false

    init(vault: String = "account", send: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.shared.data(for: $0) }) {
        let live = PlacesAPI.live
        base = live.base; key = live.key; self.vault = vault; self.send = send
        session = Vault.read(vault).flatMap { try? JSONDecoder().decode(Session.self, from: $0) }
    }

    var user: UUID? { session?.user.id }

    /// The name Google or Apple gave, to start from.
    var givenName: String? { session?.user.user_metadata?.full_name }

    /// Sends a six-digit code; the account is made if the address is new.
    func sendCode(to email: String) async throws {
        struct Ask: Encodable { var email: String, create_user = true }
        _ = try await raw("auth/v1/otp", body: try JSONEncoder().encode(Ask(email: email)), token: nil)
    }
    func enter(email: String, code: String) async throws {
        keep(try Self.decode(Session.self, try await raw("auth/v1/verify", body: try JSONEncoder().encode(["type": "email", "email": email, "token": code]), token: nil)))
    }
    /// Apple gives this phone a signed note of who they are; our server checks the signature and the nonce. The name comes
    /// only the first time, and not in the note.
    func enter(apple note: String, nonce: String, name: String?) async throws {
        var s = try Self.decode(Session.self, try await raw("auth/v1/token?grant_type=id_token", body: try JSONEncoder().encode(["provider": "apple", "id_token": note, "nonce": nonce]), token: nil))
        if let name, !name.isEmpty { s.user.user_metadata = .init(full_name: name) }
        keep(s)
    }
    /// What Apple wants in its request: the visit's secret, hashed.
    nonisolated static func hashed(_ nonce: String) -> String { SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined() }
    /// Before an account made with Apple is deleted: our server tells Apple that Cursive no longer has it (Apple's rule).
    func leaveApple(_ code: String) async throws { _ = try await raw("functions/v1/leave-apple", body: try JSONEncoder().encode(["code": code]), token: try await token()) }
    /// App Review's way in (docs/app-store.md): one account, with a password kept in App Store Connect.
    func enter(review password: String) async throws {
        keep(try Self.decode(Session.self, try await raw("auth/v1/token?grant_type=password", body: try JSONEncoder().encode(["email": Review.email, "password": password]), token: nil)))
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
        var r = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!, timeoutInterval: 12)
        r.httpMethod = "POST"; r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var form = URLComponents()
        form.queryItems = [.init(name: "client_id", value: Self.googleClient), .init(name: "code", value: code), .init(name: "code_verifier", value: secret),
                           .init(name: "grant_type", value: "authorization_code"), .init(name: "redirect_uri", value: Self.googleBack)]
        r.httpBody = Data((form.percentEncodedQuery ?? "").replacing("+", with: "%2B").utf8)
        let (data, status) = try await ask(r)
        guard status == 200, let note = try? JSONDecoder().decode(Note.self, from: data) else { throw SocialError.server }
        keep(try Self.decode(Session.self, try await raw("auth/v1/token?grant_type=id_token", body: try JSONEncoder().encode(["provider": "google", "id_token": note.id_token, "nonce": nonce]), token: nil)))
    }
    /// How they sign in, from what the server last said.
    var account: (email: String?, way: Way) { (session?.user.email, Way(rawValue: session?.user.app_metadata?.provider ?? "") ?? .email) }
    enum Way: String, Sendable { case email, apple, google }
    /// Ends every other phone's key; this one stays.
    func leaveOthers() async throws { _ = try await raw("auth/v1/logout?scope=others", token: try await token()) }

    // MARK: Photos

    func upload(_ jpeg: Data, to path: String) async throws { _ = try await raw("storage/v1/object/avatars/" + path, body: jpeg, type: "image/jpeg", token: try await token()) }
    func erase(_ path: String) async throws { _ = try await raw("storage/v1/object/avatars", method: "DELETE", body: try JSONEncoder().encode(["prefixes": [path]]), token: try await token()) }
    func photo(_ path: String) async throws -> Data { try await raw("storage/v1/object/authenticated/avatars/" + path, method: "GET", token: try await token()) }
    /// Ends this phone's key on the server too, when it can be reached.
    func leave() async {
        if let t = try? await token() { _ = try? await raw("auth/v1/logout?scope=local", token: t) }
        forget()
    }
    func forget() { session = nil; Vault.delete(vault) }
    private func keep(_ s: Session) { session = s; if let d = try? JSONEncoder().encode(s) { Vault.write(vault, d) } }

    /// The key, renewed a minute before it runs out; everyone who asks meanwhile waits for the same renewal, since each
    /// renewal key works once.
    private func token() async throws -> String {
        guard let s = session else { throw SocialError.closed }
        if s.expires_at > Date.now.timeIntervalSince1970 + 60 { return s.access_token }
        if let renewing { return try await renewing.value.access_token }
        let body = try JSONEncoder().encode(["refresh_token": s.refresh_token])
        let task = Task { try Self.decode(Session.self, try await raw("auth/v1/token?grant_type=refresh_token", body: body, token: nil)) }
        renewing = task; defer { renewing = nil }
        let new: Session
        do { new = try await task.value }
        // The account is gone from the server: start again rather than ask for ever.
        catch let e as SocialError where e == .server { if gone { forget() }; throw e }
        keep(new)
        return new.access_token
    }

    func get<T: Decodable & Sendable>(_ path: String) async throws -> T { try Self.decode(T.self, try await raw("rest/v1/" + path, method: "GET", token: try await token())) }
    @discardableResult func call(_ path: String, _ method: String = "POST", _ body: (any Encodable & Sendable)? = nil) async throws -> Data {
        try await raw("rest/v1/" + path, method: method, body: try body.map { try Self.encoder.encode($0) }, token: try await token())
    }

    /// One request, its failures in our words.
    private func ask(_ r: URLRequest) async throws -> (Data, Int) {
        do { let (data, response) = try await send(r); return (data, (response as? HTTPURLResponse)?.statusCode ?? 0) }
        catch let e as URLError where e.code == .cancelled { throw e }
        catch is URLError { throw SocialError.offline }
    }
    /// What the list of signed-in phones shows for this one.
    private static let device = "iPhone, iOS \(ProcessInfo.processInfo.operatingSystemVersion.majorVersion).\(ProcessInfo.processInfo.operatingSystemVersion.minorVersion)"

    private func raw(_ path: String, method: String = "POST", body: Data? = nil, type: String = "application/json", token: String?) async throws -> Data {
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
        guard (200..<300).contains(status) else { throw Self.problem(status, String(decoding: data, as: UTF8.self)) }
        return data
    }

    /// The server's reasons, as a friend would say them.
    static func problem(_ status: Int, _ text: String) -> SocialError {
        let words: [(String, String)] = [
            ("profiles_handle_key", "That username is taken."), ("profiles_handle_check", "Use 3 to 20 letters, numbers, dots or underscores."),
            ("not allowed here", "That has words we do not allow."), ("slow down", "That is a lot of messages. Wait a minute."),
            ("too many tries", "Too many tries. Wait an hour."), ("too many requests", "That is a lot of requests for one day. Try tomorrow."),
            ("too many plans", "That is a lot of plans for one week. Try again later."), ("plan is full", "This plan is full."),
            ("otp_expired", "That code is wrong or too old."), ("invalid_credentials", "That password is wrong."), ("email_address_invalid", "That email address does not work."), ("validation_failed", "That email address does not work."),
            ("over_email_send_rate_limit", "Too many codes were sent. Try again in a few minutes."), ("over_request_rate_limit", "Too many tries. Wait a few minutes."), ("friendships_requester_addressee", "You have already asked."),
        ]
        if let hit = words.first(where: { text.contains($0.0) }) { return SocialError(words: hit.1) }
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

extension Data {
    /// Base 64 as web addresses want it.
    var base64url: String { base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "") }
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
    /// Messages on their way, or refused: shown in the chat until the server has them.
    private(set) var waiting: [ChatMessage] = []
    private(set) var failed: Set<UUID> = []
    /// An invitation opened from a link, for the screen that asks about it.
    var code: String?
    /// A chat or an invitation whose notification was tapped, for the Plans tab.
    var tapped: UUID?
    @ObservationIgnored let api: SocialAPI
    @ObservationIgnored private let defaults: UserDefaults
    #if DEBUG
    @ObservationIgnored private var demo = false
    #endif

    init(api: SocialAPI = SocialAPI(), defaults: UserDefaults = .standard) {
        self.api = api; self.defaults = defaults
        me = defaults.data(forKey: "me").flatMap { try? JSONDecoder().decode(Profile.self, from: $0) }
        #if DEBUG
        if Dump.args.contains("-social") { sample() }
        // Nobody signed in, and every step answered on the phone.
        if Dump.args.contains("-signin") { demo = true; me = nil }
        #endif
    }

    var signedIn: Bool { me != nil }
    var friends: [Profile] { friendships.filter { $0.status == "accepted" }.compactMap { $0.requester == me?.id ? $0.to : $0.from }.sorted { $0.name < $1.name } }
    /// People who asked you.
    var asking: [Friendship] { friendships.filter { $0.status == "pending" && $0.addressee == me?.id && $0.from != nil } }
    /// Plans you were asked to and have not answered.
    var invitations: [SharedPlan] { plans.filter { $0.answer(of: me?.id) == .invited && $0.details.moment > .now } }
    func shared(_ plan: Plan) -> SharedPlan? { plans.first { $0.id == plan.id } }
    func hosts(_ plan: SharedPlan) -> Bool { plan.owner == me?.id }
    /// The Plans tab: the phone's plans still ahead, and the shared ones you host or are coming to, which stay for a day
    /// after they start so the chat is there on the way. The phone's own copy is used where there is one, for its drive.
    func listed(_ now: Date = .now) -> [Plan] {
        let mine = PlanStore.all(), coming = plans.filter { [.yes, .maybe].contains($0.answer(of: me?.id)) }.map { p in mine.first { $0.id == p.id } ?? p.details }
        return (coming + mine.filter { p in p.moment > now && !coming.contains { $0.id == p.id } && !invitations.contains { $0.id == p.id } }).sorted { $0.moment < $1.moment }
    }

    // MARK: You

    func sendCode(to email: String) async throws {
        #if DEBUG
        if demo { return }
        #endif
        try await api.sendCode(to: email)
    }
    /// True when they had an account with a name; false when the name is still to be asked.
    func enter(email: String, code: String) async throws -> Bool {
        #if DEBUG
        if demo { if code == "000000" { throw SocialError(words: "That code is wrong or too old.") }; return false }
        #endif
        try await api.enter(email: email, code: code); return try await known()
    }
    func enter(google code: String, secret: String, nonce: String) async throws -> Bool { try await api.enter(google: code, secret: secret, nonce: nonce); return try await known() }
    func enter(apple note: String, nonce: String, name: String?) async throws -> Bool { try await api.enter(apple: note, nonce: nonce, name: name); return try await known() }
    func enter(review password: String) async throws -> Bool { try await api.enter(review: password); return try await known() }
    /// The account's profile, asked of the server and not guessed: a lost answer must not ask an old friend for a new name.
    func known() async throws -> Bool {
        guard me == nil, let id = await api.user else { return signedIn }
        let mine: [Profile] = try await api.get("profiles?select=\(Profile.own)&id=eq.\(id)")
        if let p = mine.first { remember(p); await refresh() }
        return signedIn
    }
    /// This phone forgets the account; the account and its plans stay on the server.
    func signOut() async {
        await api.leave()
        clear()
    }
    private func clear() { remember(nil); home = nil; faces = [:]; try? FileManager.default.removeItem(at: Self.facesFolder); friendships = []; plans = []; chats = [:]; waiting = []; failed = []; blocked = [] }

    /// Makes the profile the first time; later it changes it.
    func introduce(name: String, handle: String) async throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines), handle = handle.lowercased()
        guard Kindness.clean(name), Kindness.clean(handle) else { throw SocialError(words: "That has words we do not allow.") }
        #if DEBUG
        if demo { var p = me ?? Profile(id: UUID(), handle: handle, name: name); p.name = name; p.handle = handle; me = p; return }
        #endif
        guard let id = await api.user else { throw SocialError.closed }
        await comeBack()
        var new = me ?? Profile(id: id, handle: handle, name: name); new.name = name; new.handle = handle
        if me == nil { try await api.call("profiles", "POST", new) }
        else { try await api.call("profiles?id=eq.\(id)", "PATCH", ["name": name, "handle": handle]) }
        remember(new)
    }
    /// After the app was deleted and installed again, the Keychain still has the account: its profile comes back.
    private func comeBack() async {
        guard me == nil, let id = await api.user, let mine: [Profile] = try? await api.get("profiles?select=\(Profile.own)&id=eq.\(id)"), let p = mine.first else { return }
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
        // A failure here must not keep the account alive; Cursive can still be taken off in the iPhone's Settings.
        if let apple { try? await api.leaveApple(apple) }
        // The photo first: its file does not go with the account's rows.
        if let old = me?.avatar_path { try await api.erase(old) }
        try await api.call("rpc/delete_account")
        await api.forget()
        clear()
    }

    // MARK: Profile

    /// Where you are from, in your words; friends see it.
    private(set) var home: String?
    private struct Home: Codable { var user_id: UUID, home_area: String? }
    func homeOf(_ id: UUID) async -> String? {
        #if DEBUG
        if demo { return id == me?.id ? home : "Berkeley, California" }
        #endif
        let rows: [Home]? = try? await api.get("profile_private?select=user_id,home_area&user_id=eq.\(id)")
        let said = rows?.first?.home_area
        if id == me?.id, rows != nil { home = said }
        return said
    }
    func setHome(_ s: String) async throws {
        let s = String(s.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80)), new = s.isEmpty ? nil : s
        guard let me, new != home else { return }
        guard Kindness.clean(s) else { throw SocialError(words: "That has words we do not allow.") }
        #if DEBUG
        if demo { home = new; return }
        #endif
        let there: [Home] = try await api.get("profile_private?select=user_id,home_area&user_id=eq.\(me.id)")
        if there.isEmpty { try await api.call("profile_private", "POST", Home(user_id: me.id, home_area: new)) }
        else { try await api.call("profile_private?user_id=eq.\(me.id)", "PATCH", ["home_area": new]) }
        home = new
    }

    /// Photos of people already fetched, by path. A new photo has a new path, so none is ever stale.
    private(set) var faces: [String: UIImage] = [:]
    nonisolated static let facesFolder = URL.cachesDirectory.appending(path: "faces")
    func fetchFace(_ path: String) async {
        guard faces[path] == nil else { return }
        let file = Self.facesFolder.appending(path: path.replacing("/", with: " "))
        if let d = try? Data(contentsOf: file), let i = UIImage(data: d) { faces[path] = i; return }
        guard signedIn, let d = try? await api.photo(path), let i = UIImage(data: d) else { return }
        try? FileManager.default.createDirectory(at: Self.facesFolder, withIntermediateDirectories: true)
        try? d.write(to: file); faces[path] = i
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
        if let path = p.avatar_path, let jpeg { try await api.upload(jpeg, to: path) }
        try await api.call("profiles?id=eq.\(p.id)", "PATCH", ["avatar_path": p.avatar_path])
        remember(p)
        if let old { try? await api.erase(old) }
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
        try await api.call("profiles?id=eq.\(p.id)", "PATCH", ["findable": on]); remember(p)
    }
    func devices() async throws -> [SignedIn] {
        #if DEBUG
        if demo { return [.init(id: UUID(), device: "iPhone, iOS 27.2", started: .now - 86_400 * 9, seen: .now, this: true), .init(id: UUID(), device: "iPhone, iOS 26.4", started: .now - 86_400 * 80, seen: .now - 86_400 * 12, this: false)] }
        #endif
        return try SocialAPI.decode([SignedIn].self, try await api.call("rpc/my_sessions"))
    }
    func signOut(_ d: SignedIn) async throws {
        #if DEBUG
        if demo { return }
        #endif
        try await api.call("rpc/end_session", "POST", ["sid": d.id])
    }
    func signOutOthers() async throws {
        #if DEBUG
        if demo { return }
        #endif
        try await api.leaveOthers()
    }
    /// Everything the server has about you, as a file for the share sheet.
    func myData() async throws -> URL {
        var data = Data("{}".utf8)
        #if DEBUG
        if !demo { data = try await api.call("rpc/my_data") }
        #else
        data = try await api.call("rpc/my_data")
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
        if let d = try? await api.call("rpc/my_blocks"), let list = try? SocialAPI.decode([Profile].self, d) { blocked = list }
    }

    // MARK: Reading

    /// Friends, plans and what is new in each chat.
    func refresh() async {
        #if DEBUG
        if demo { return }
        #endif
        await comeBack()
        guard signedIn else { return }
        async let f: [Friendship]? = try? api.get("friendships?select=id,requester,addressee,status,from:profiles!friendships_requester_fkey(\(Profile.fields)),to:profiles!friendships_addressee_fkey(\(Profile.fields))")
        let day = Date.now.addingTimeInterval(-86_400).formatted(.iso8601)
        async let p: [SharedPlan]? = try? api.get("plans?select=id,owner,invite_code,details,plan_members(user_id,rsvp,profiles(\(Profile.fields)))&starts_at=gt.\(day)&order=starts_at")
        if let f = await f { friendships = f }
        if let p = await p { plans = p; follow() }
        if await api.user == nil { remember(nil); friendships = []; plans = []; return }
        for plan in plans where [.yes, .maybe].contains(plan.answer(of: me?.id)) { await read(plan.id) }
    }

    /// The newest hundred messages of a chat.
    func read(_ plan: UUID) async {
        #if DEBUG
        if demo { return }
        #endif
        guard let new: [ChatMessage] = try? await api.get("messages?plan_id=eq.\(plan)&order=created_at.desc&limit=100") else { return }
        let sorted = Array(new.reversed())
        if chats[plan] != sorted { chats[plan] = sorted }
        let there = Set(new.map(\.id))
        if waiting.contains(where: { there.contains($0.id) }) { waiting.removeAll { there.contains($0.id) }; failed.subtract(there) }
    }

    /// What the chat shows: the server's messages, then those still on their way.
    func messages(_ plan: UUID) -> [ChatMessage] { (chats[plan] ?? []) + waiting.filter { $0.plan_id == plan } }
    /// A count the screens redraw for, since what was seen is kept outside the observed state.
    private var looks = 0
    func seen(_ plan: UUID) {
        guard let last = chats[plan]?.last?.created_at.timeIntervalSince1970, last > defaults.double(forKey: "seen \(plan)") else { return }
        defaults.set(last, forKey: "seen \(plan)"); looks += 1
    }
    func unread(_ plan: UUID) -> Int {
        _ = looks
        let since = defaults.double(forKey: "seen \(plan)")
        return (chats[plan] ?? []).count { $0.sender != me?.id && $0.created_at.timeIntervalSince1970 > since }
    }

    // MARK: Chat

    func say(_ text: String, in plan: UUID) async {
        let text = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2_000))
        guard !text.isEmpty, let me else { return }
        await post(ChatMessage(id: UUID(), plan_id: plan, sender: me.id, body: text, created_at: .now))
    }
    /// Sends it, or sends it again. The same id both times, so it can never be there twice.
    func post(_ m: ChatMessage) async {
        if !waiting.contains(where: { $0.id == m.id }) { waiting.append(m) }
        failed.remove(m.id)
        #if DEBUG
        if demo { waiting.removeAll { $0.id == m.id }; chats[m.plan_id, default: []].append(m); return }
        #endif
        struct New: Encodable { var id: UUID, plan_id: UUID, sender: UUID, body: String }
        do { try await api.call("messages", "POST", New(id: m.id, plan_id: m.plan_id, sender: m.sender, body: m.body)); await read(m.plan_id) }
        catch {
            // It may have arrived with only the answer lost.
            await read(m.plan_id)
            if waiting.contains(where: { $0.id == m.id }) { failed.insert(m.id) }
        }
    }
    func drop(_ m: ChatMessage) { waiting.removeAll { $0.id == m.id }; failed.remove(m.id) }

    // MARK: Plans

    /// Puts the plan on the server once, and gives the words to send with its link.
    @discardableResult func share(_ plan: Plan) async throws -> SharedPlan {
        if let there = shared(plan) { return there }
        guard let me else { throw SocialError.closed }
        struct New: Encodable { var id: UUID, owner: UUID, place_ref: String, place_name: String, place_lat: Double, place_lon: Double, starts_at: Date, details: Plan }
        let p = plan.forFriends
        do { try await api.call("plans", "POST", New(id: p.id, owner: me.id, place_ref: p.placeID, place_name: p.placeName, place_lat: p.lat, place_lon: p.lon, starts_at: p.moment, details: p)) }
        catch let e as SocialError where e != .server { throw e } catch {}
        await refresh()
        // Refused, but there from an earlier try: fine. Not there: it really failed.
        guard let there = shared(plan) else { throw SocialError.server }
        return there
    }
    /// False for a friend's plan, also while the server's list is not loaded.
    func mayMove(_ plan: Plan) -> Bool { shared(plan).map(hosts) ?? (defaults.object(forKey: "host \(plan.id)") as? Bool ?? true) }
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
            try await api.call("plans?id=eq.\(there.id)", "PATCH", New(starts_at: plan.moment, details: changed.details))
            if let i = plans.firstIndex(of: there) { plans[i] = changed }
        } else if let host = defaults.object(forKey: "host \(plan.id)") as? Bool {
            // Shared, but the server's list is not here: moving it only on this phone would tell the friends nothing.
            if host { throw SocialError.offline }
            return
        }
        PlanStore.save(plan)
    }
    /// A friend's plan the host has moved: this phone's copy moves with it.
    private func follow() {
        for p in plans { defaults.set(hosts(p), forKey: "host \(p.id)") }
        let mine = PlanStore.all()
        for p in plans where !hosts(p) && [.yes, .maybe].contains(p.answer(of: me?.id)) {
            if let have = mine.first(where: { $0.id == p.id }), abs(have.moment.timeIntervalSince(p.details.moment)) > 60 { PlanStore.save(p.details, fromFriend: true) }
        }
    }
    /// How many were asked now; the others already were.
    @discardableResult func invite(_ friends: [UUID], to plan: SharedPlan) async throws -> Int {
        struct New: Encodable { var plan_id: UUID, user_id: UUID }
        let new = friends.filter { f in !plan.plan_members.contains { $0.user_id == f } }
        if !new.isEmpty { try await api.call("plan_members", "POST", new.map { New(plan_id: plan.id, user_id: $0) }) }
        await refresh()
        return new.count
    }
    /// Opens an invitation by its code; nil when there is none.
    func open(_ code: String) async throws -> SharedPlan? {
        #if DEBUG
        if demo { return plans.first { $0.invite_code == code } }
        #endif
        let id = try JSONDecoder().decode(UUID?.self, from: try await api.call("rpc/join_plan", "POST", ["code": code]))
        guard let id else { return nil }
        await refresh()
        return plans.first { $0.id == id }
    }
    func answer(_ a: Member.Answer, to plan: SharedPlan) async throws {
        // The host's own plan is never answered, or replaced by the copy friends get.
        guard let me, !hosts(plan) else { return }
        #if DEBUG
        if demo { if let i = plans.firstIndex(of: plan), let j = plan.plan_members.firstIndex(where: { $0.user_id == me.id }) { plans[i].plan_members[j].rsvp = a }; return }
        #endif
        try await api.call("plan_members?plan_id=eq.\(plan.id)&user_id=eq.\(me.id)", "PATCH", ["rsvp": a.rawValue])
        if a == .no { PlanStore.remove(plan.id); chats[plan.id] = nil } else { PlanStore.save(plan.details, fromFriend: true) }
        await refresh()
    }

    // MARK: Friends

    func find(_ handle: String) async throws -> Profile? {
        let found: [Profile] = try SocialAPI.decode([Profile].self, try await api.call("rpc/find_profile", "POST", ["h": Social.handle(handle)]))
        return found.first
    }
    func ask(_ p: Profile) async throws {
        guard let me else { throw SocialError.closed }
        if let theirs = asking.first(where: { $0.requester == p.id }) { return try await accept(theirs) }
        struct New: Encodable { var requester: UUID, addressee: UUID }
        try await api.call("friendships", "POST", New(requester: me.id, addressee: p.id))
        await refresh()
    }
    func accept(_ f: Friendship) async throws { try await api.call("friendships?id=eq.\(f.id)", "PATCH", ["status": "accepted"]); await refresh() }
    /// Ends a friendship, or says no to a request.
    func remove(_ p: Profile) async throws {
        guard let f = friendships.first(where: { $0.requester == p.id || $0.addressee == p.id }) else { return }
        #if DEBUG
        if demo { friendships.removeAll { $0.id == f.id }; return }
        #endif
        try await api.call("friendships?id=eq.\(f.id)", "DELETE"); await refresh()
    }

    /// The people you blocked. The server hides their profiles, so their names are kept here.
    private(set) var blocked: [Profile] {
        get { access(keyPath: \.blocked); return defaults.data(forKey: "blocked").flatMap { try? JSONDecoder().decode([Profile].self, from: $0) } ?? [] }
        set { withMutation(keyPath: \.blocked) { defaults.set(try? JSONEncoder().encode(newValue), forKey: "blocked") } }
    }
    func block(_ p: Profile) async throws {
        guard let me else { return }
        #if DEBUG
        if demo { friendships.removeAll { $0.requester == p.id || $0.addressee == p.id }; return }
        #endif
        try await api.call("blocks", "POST", ["blocker": me.id, "blocked": p.id])
        blocked = blocked.filter { $0.id != p.id } + [p]
        // The server takes you out of the plans they host.
        for plan in plans where plan.owner == p.id { PlanStore.remove(plan.id); chats[plan.id] = nil }
        await refresh()
    }
    func unblock(_ p: Profile) async throws { try await api.call("blocks?blocked=eq.\(p.id)", "DELETE"); blocked.removeAll { $0.id == p.id }; await refresh() }
    func report(message: ChatMessage? = nil, person: Profile? = nil, reason: String) async throws {
        guard let me else { return }
        #if DEBUG
        if demo { return }
        #endif
        struct New: Encodable { var reporter: UUID, target_user: UUID?, message_id: UUID?, reason: String }
        try await api.call("reports", "POST", New(reporter: me.id, target_user: person?.id, message_id: message?.id, reason: reason))
    }

    // MARK: Words

    /// A username from what was typed: "@Maya Lin" is "mayalin".
    nonisolated static func handle(_ s: String) -> String { String(s.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == ".") }.prefix(20)) }
    /// The code in a link, or typed alone.
    nonisolated static func code(in s: String) -> String? {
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
        for plan in plans {
            guard unread(plan.id) > 0, let last = chats[plan.id]?.last(where: { $0.sender != me?.id }), defaults.string(forKey: "told \(plan.id)") != last.id.uuidString else { continue }
            let note = UNMutableNotificationContent()
            note.title = plan.details.placeName; note.sound = .default
            note.body = "\(plan.plan_members.first { $0.user_id == last.sender }?.name ?? "Someone"): \(Kindness.mild(last.body))"
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "chat \(plan.id)", content: note, trigger: nil))
            defaults.set(last.id.uuidString, forKey: "told \(plan.id)")
        }
        for plan in invitations where !defaults.bool(forKey: "asked \(plan.id)") {
            let note = UNMutableNotificationContent()
            note.title = plan.details.placeName; note.body = "\(plan.host?.name ?? "A friend") asked you along."; note.sound = .default
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "invite \(plan.id)", content: note, trigger: nil))
            defaults.set(true, forKey: "asked \(plan.id)")
        }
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
        return "\(momentName) at \(placeName), \(moment.formatted(.dateTime.weekday(.wide).month().day())). In or out?\n\(link.absoluteString)\nOr open Cursive, tap Plans, Join with a code: \(code)"
    }
}

/// Words nobody has to read here. The server refuses them too; this list hides what an older message may hold.
enum Kindness {
    private static var bad: Regex<(Substring, Substring, Substring?, Substring?)> { /(?i)\b(n[i1]gg(er|a)s?|f[a4]gg?[o0]ts?|k[i1]kes?|sp[i1]cs?|tr[a4]nn(y|ies)|r[e3]t[a4]rds?|c[u]nts?|kys|kill yourself)\b/ }
    static func clean(_ s: String) -> Bool { s.firstMatch(of: bad) == nil }
    static func mild(_ s: String) -> String { s.replacing(bad) { String(repeating: "•", count: $0.output.0.count) } }
}
