import Foundation
import SwiftData

// What stands on the friends' page, as our server gives it: posts, their comments, and what is new for you.

extension Outing {
    /// As friends may see it. Nil for one from Apple Health, since what is read there never leaves the phone, and for a slip of
    /// the finger. The heart rate and the way are not in it, and could not be: `Feat` has no place for them.
    var feat: Feat? {
        guard !imported, effort.counts else { return nil }
        return Feat(.outing, key: "outing \(id.uuidString)", day: Feat.day(start, local), sport: kind, metres: metres, seconds: moving, climb: climb, place: placed ? title : nil)
    }
    /// A personal record made on it: `metres`, `seconds` and `climb` say what of.
    func feat(_ record: Feat.Record, metres: Double? = nil, seconds: Double? = nil, climb: Double? = nil) -> Feat? {
        guard !imported, effort.counts else { return nil }
        let what = "\(record.rawValue) \(kind.rawValue) \(Int(metres ?? 0)) \(Int(climb ?? 0))"
        let f = Feat(.record, key: "record \(what) \(id.uuidString)", day: Feat.day(start, local), sport: kind, metres: metres, seconds: seconds, climb: climb, place: record == .place && placed ? title : nil, record: record)
        return f.known ? f : nil
    }
}

extension Sequence where Element == Outing {
    /// Those recorded with Cursive. A sum over workouts from Apple Health would tell friends what is in there.
    @MainActor var own: [Effort] { filter { !$0.imported }.map(\.effort) }
    /// The days in a row, the week that `time` is in and a badge, as friends may see them: all from Cursive's own recordings.
    @MainActor func streakFeat(now: Date = Clock.now, calendar: Calendar = .current) -> Feat? { .streak(own, now: now, calendar: calendar) }
    @MainActor func weekFeat(of time: Date = Clock.now, calendar: Calendar = .current) -> Feat? { .week(of: time, own, calendar: calendar) }
    @MainActor func feat(_ badge: Badge, now: Date = Clock.now, calendar: Calendar = .current) -> Feat? {
        Badge.awards(own, now: now, calendar: calendar) { Sun.altitude(at: $0, lat: $1.lat, lon: $1.lon) }.first { $0.badge == badge }.flatMap(Feat.badge)
    }
}

/// How somebody says that they like it. One each, and each is a sign of iOS.
enum Cheer: String, Codable, CaseIterable, Identifiable, Sendable {
    case heart, clap, peak, sun
    var id: String { rawValue }
    var icon: String { switch self { case .heart: "heart"; case .clap: "hands.clap"; case .peak: "mountain.2"; case .sun: "sunrise" } }
    /// Said by VoiceOver.
    var name: String { switch self { case .heart: tr("Heart"); case .clap: tr("Applause"); case .peak: tr("Mountain"); case .sun: tr("Sunrise") } }
}

/// Somebody as this account may see them. A friend's friend who does not want to be found is only a number here.
struct Fellow: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var profile: Profile?
    var name: String { profile?.name ?? tr("Someone") }
    /// Somebody who is no friend also by the username, as in a chat: a name and a photo anybody can copy.
    func called(_ friends: [Profile], me: UUID?) -> String {
        guard let p = profile, p.id != me, !friends.contains(where: { $0.id == p.id }) else { return name }
        return "\(p.name) (@\(p.handle))"
    }
    init(_ p: Profile) { id = p.id; profile = p }
    init(id: UUID) { self.id = id }
    private enum CodingKeys: String, CodingKey { case id }
    init(from d: any Decoder) throws {
        id = try d.container(keyedBy: CodingKeys.self).decode(UUID.self, forKey: .id)
        profile = try? Profile(from: d)
    }
    func encode(to e: any Encoder) throws {
        if let profile { return try profile.encode(to: e) }
        var c = e.container(keyedBy: CodingKeys.self); try c.encode(id, forKey: .id)
    }
}

/// Something a friend showed, with who liked it.
struct Post: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var author: Fellow
    /// When it was shown. The day it was done is in `feat`.
    var at: Date
    var feat: Feat
    /// `Feat.mark`, only of one's own.
    var mark: UUID?
    var signs: [Cheer: Int] = [:]
    var mine: Cheer?
    var comments = 0

    var cheers: Int { signs.values.reduce(0, +) }
    /// The signs somebody gave, the most given first.
    var given: [Cheer] { Cheer.allCases.filter { signs[$0, default: 0] > 0 }.sorted { signs[$0]! > signs[$1]! } }
    /// As it looks with this sign from you, or without one.
    func with(_ cheer: Cheer?) -> Post {
        guard cheer != mine else { return self }
        var p = self
        if let mine { p.signs[mine] = signs[mine, default: 0] > 1 ? signs[mine]! - 1 : nil }
        if let cheer { p.signs[cheer, default: 0] += 1 }
        p.mine = cheer
        return p
    }

    init(id: UUID, author: Fellow, at: Date, feat: Feat, mark: UUID? = nil, signs: [Cheer: Int] = [:], mine: Cheer? = nil, comments: Int = 0) {
        self.id = id; self.author = author; self.at = at; self.feat = feat; self.mark = mark; self.signs = signs; self.mine = mine; self.comments = comments
    }
    private enum CodingKeys: String, CodingKey { case id, author, at, mark, signs, mine, comments }
    /// The post and what it says stand side by side. What this version does not know is no post for it: see `Known`.
    init(from d: any Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        feat = try Feat(from: d).plain
        guard feat.known else { throw DecodingError.dataCorrupted(.init(codingPath: d.codingPath, debugDescription: "not known here")) }
        id = try c.decode(UUID.self, forKey: .id); author = try c.decode(Fellow.self, forKey: .author); at = try c.decode(Date.self, forKey: .at)
        mark = try c.decodeIfPresent(UUID.self, forKey: .mark)
        let all = try c.decodeIfPresent([String: Int].self, forKey: .signs) ?? [:]
        signs = Dictionary(uniqueKeysWithValues: all.compactMap { k, n in Cheer(rawValue: k).flatMap { n > 0 ? ($0, n) : nil } })
        mine = try c.decodeIfPresent(String.self, forKey: .mine).flatMap(Cheer.init(rawValue:))
        comments = max(0, try c.decodeIfPresent(Int.self, forKey: .comments) ?? 0)
    }
    func encode(to e: any Encoder) throws {
        try feat.encode(to: e)
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(author, forKey: .author); try c.encode(at, forKey: .at); try c.encodeIfPresent(mark, forKey: .mark)
        try c.encode(Dictionary(uniqueKeysWithValues: signs.map { ($0.rawValue, $1) }), forKey: .signs)
        try c.encodeIfPresent(mine, forKey: .mine); try c.encode(comments, forKey: .comments)
    }
}

extension Feat {
    /// As somebody else's phone may have sent it: names and sentences that cannot change what stands around them.
    var plain: Feat {
        var f = self
        f.place = place.map { Kindness.mild($0.bare.plain).cut(120) }.flatMap { $0.canBeSeen ? $0 : nil }
        f.words = words.map { Kindness.mild($0.plain).cut(Self.sentence) }.flatMap { $0.canBeSeen ? $0 : nil }
        for part in [\Feat.metres, \.seconds, \.climb, \.count] where (f[keyPath: part] ?? 1) <= 0 { f[keyPath: part] = nil }
        return f
    }
}

struct Comment: Codable, Identifiable, Hashable, Sendable {
    var id: UUID
    var author: Fellow
    var text: String
    var at: Date
    /// As much as the server takes, counted as it counts.
    static let most = 300
}
extension Comment {
    /// The server refuses the worst words; what an older version of its list let through is hidden here, as in a chat.
    init(from d: any Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(UUID.self, forKey: .id), author: try c.decode(Fellow.self, forKey: .author), text: Kindness.mild(try c.decode(String.self, forKey: .text)), at: try c.decode(Date.self, forKey: .at))
    }
}

/// One that this version cannot read is left out, not the whole list, as with plans (`Readable`).
struct Legible<T: Decodable & Sendable>: Decodable, Sendable {
    var value: T?
    init(from d: any Decoder) throws { value = try? T(from: d) }
}

/// A part of the list, and where the next one begins.
struct FeedPart: Decodable, Sendable { var posts: [Legible<Post>], next: String? }

/// What stands under a post.
struct PostTalk: Codable, Hashable, Sendable {
    struct Given: Codable, Hashable, Identifiable, Sendable { var sign: Cheer, person: Fellow; var id: UUID { person.id } }
    var comments: [Comment] = []
    var people: [Given] = []
}
/// A post with what stands under it, as the server gives it.
struct WholePost: Decodable, Sendable {
    var post: Post, talk: PostTalk
    private enum CodingKeys: String, CodingKey { case post, comments, people }
    init(from d: any Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        post = try c.decode(Post.self, forKey: .post)
        talk = PostTalk(comments: try c.decode([Legible<Comment>].self, forKey: .comments).compactMap(\.value), people: try c.decodeIfPresent([Legible<PostTalk.Given>].self, forKey: .people)?.compactMap(\.value) ?? [])
    }
}

/// Something new for you: a heart, a comment, somebody who asks to be friends, asks you along or comes along.
struct Notice: Codable, Identifiable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable { case heart, comment, request, invite, coming }
    /// The plan it is about.
    struct Trip: Codable, Hashable, Sendable { var id: UUID, place: String, starts: Date }
    var id: String
    var kind: Kind
    /// Who, the latest first. The hearts under one post are one line.
    var people: [Fellow]
    var sign: Cheer?
    var text: String?
    /// Nil for what this phone knows by itself, without the server's time.
    var at: Date?
    var new: Bool
    var post: UUID?
    var feat: Feat?
    var plan: Trip?
}

/// The list as the server gives it, and the mark until where it goes.
struct NoticeList: Decodable, Sendable {
    /// One line of it, with one person.
    private struct Line: Decodable, Sendable {
        struct About: Decodable, Sendable { var id: UUID, feat: Feat?
            private enum CodingKeys: String, CodingKey { case id }
            init(from d: any Decoder) throws { id = try d.container(keyedBy: CodingKeys.self).decode(UUID.self, forKey: .id); feat = (try? Feat(from: d).plain).flatMap { $0.known ? $0 : nil } }
        }
        var id: String, kind: Notice.Kind, person: Fellow, sign: String?, text: String?, at: Date, new: Bool, post: About?, plan: Notice.Trip?
        var notice: Notice {
            var trip = plan; trip?.place = plan?.place.bare.plain ?? ""
            return Notice(id: id, kind: kind, people: [person], sign: sign.flatMap(Cheer.init(rawValue:)), text: text.map { Kindness.mild($0.plain) }, at: at, new: new, post: post?.id, feat: post?.feat, plan: trip)
        }
    }
    /// The server's own time, given back to it as it came: this phone would lose its last digits.
    var mark: String?
    var notices: [Notice]
    private enum CodingKeys: String, CodingKey { case mark, notices }
    init(from d: any Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        mark = try c.decodeIfPresent(String.self, forKey: .mark)
        notices = Self.gathered(try c.decode([Legible<Line>].self, forKey: .notices).compactMap(\.value?.notice))
    }
    /// The hearts under one post as one line, at the time of the latest. Read ones do not hide among new ones: they are two.
    static func gathered(_ all: [Notice]) -> [Notice] {
        all.sorted { ($0.at ?? .distantPast) > ($1.at ?? .distantPast) }.reduce(into: []) { out, n in
            if n.kind == .heart, let i = out.firstIndex(where: { $0.kind == .heart && $0.post == n.post && $0.new == n.new }) { out[i].people += n.people } else { out.append(n) }
        }
    }
}
