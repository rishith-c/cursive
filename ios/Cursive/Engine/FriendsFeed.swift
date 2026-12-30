import Foundation
import Observation

/// What friends showed of what they did, with hearts and comments, and what is new for you.
///
/// A tap counts at once and is taken back when the server refuses. So two things are kept apart: `held`, what the server said
/// last, and `wishes`, what was tapped since; a page shows the one with the other on it. What came last stays on the phone, and
/// is there without a connection too. While our server does not know the questions yet, there is simply nothing here.
@MainActor @Observable final class FriendsFeed {
    @ObservationIgnored private weak var social: Social?
    @ObservationIgnored private let api: SocialAPI
    @ObservationIgnored private let defaults: UserDefaults
    private static let key = "friends feed"

    /// Each post as the server said it last, and the list, the newest first.
    private var held: [UUID: Post] = [:]
    private var order: [UUID] = []
    /// What stands under the posts that were opened.
    private var talks: [UUID: PostTalk] = [:]
    /// Where the next part of the list begins. Nil: that was all.
    private(set) var next: String?
    /// What was tapped and is not answered yet: a sign, or none.
    private struct Wish: Equatable { var cheer: Cheer? }
    private var wishes: [UUID: Wish] = [:]
    /// Comments on their way, by post.
    private var going: [UUID: [Comment]] = [:]
    /// What is typed under each post, also after its page was closed. A comment that was refused is back here.
    var drafts: [UUID: String] = [:]
    /// Why the last tap was taken back, until it has been read.
    var problem: String?
    /// Something came from the server once, now or before the app was closed.
    private(set) var loaded = false
    /// Why there is nothing, where nothing ever came.
    private(set) var trouble: String?
    /// Our server knows about posts. Until it does, nothing is offered that it would refuse.
    private(set) var open = false
    /// What this account showed, by `Feat.mark`: its post on the server.
    private var shown: [UUID: UUID] = [:]

    /// What is new, as the server said it, and the mark until where that goes.
    private var heard: [Notice] = []
    @ObservationIgnored private var mark: String?
    /// Seen until this moment; and what has no moment, by its name.
    private var until = Date.distantPast
    private var met: Set<String> = []

    /// Counts what was changed from here. A post that was changed after a list was asked for is newer than that list.
    @ObservationIgnored private var changes = 0
    @ObservationIgnored private var touched: [UUID: Int] = [:]
    /// Taken back or gone: no list that was on its way brings it back.
    @ObservationIgnored private var gone: Set<UUID> = []
    /// How many lists were asked for, and the newest that was used, as in `Social`.
    @ObservationIgnored private var asks = 0
    @ObservationIgnored private var taken = 0
    @ObservationIgnored private var busy: Set<UUID> = []
    @ObservationIgnored private var turning = false
    @ObservationIgnored private var later = Date.distantPast
    /// The last posts of the first part, to keep as much with its own `next`.
    @ObservationIgnored private var first: (ids: Set<UUID>, next: String?) = ([], nil)
    /// Comments whose answer never came: the same words once more are the same comment, and the server has it only once.
    @ObservationIgnored private var unsure: [UUID: Comment] = [:]

    init(_ social: Social, api: SocialAPI, defaults: UserDefaults) {
        self.social = social; self.api = api; self.defaults = defaults
        #if DEBUG
        if social.demo { sample(social); return }
        #endif
        guard let me = social.me?.id, let s = defaults.data(forKey: Self.key).flatMap({ try? JSONDecoder().decode(Saved.self, from: $0) }), s.account == me else { return }
        for p in s.posts.compactMap(\.value) { held[p.id] = p; order.append(p.id) }
        next = s.next; first = (Set(order), next); talks = s.talks; shown = s.shown; heard = s.heard; mark = s.mark; until = s.until; met = s.met; open = s.open; loaded = true
    }
    private var demo: Bool {
        #if DEBUG
        social?.demo ?? false
        #else
        false
        #endif
    }

    // MARK: What a page shows

    /// Everything there is, the newest first, with what was just tapped.
    var posts: [Post] { order.compactMap(post) }
    func post(_ id: UUID) -> Post? {
        guard var p = held[id] else { return nil }
        if let wish = wishes[id] { p = p.with(wish.cheer) }
        p.comments += going[id]?.count ?? 0
        return p
    }
    /// The comments, the oldest first, and who gave which sign. Nil until they were loaded once.
    func talk(_ id: UUID) -> PostTalk? {
        guard var t = talks[id] ?? (going[id]?.isEmpty == false ? PostTalk() : nil) else { return nil }
        t.comments += going[id] ?? []
        if let wish = wishes[id] { t = given(wish.cheer, in: t) }
        return t
    }
    /// A comment that the server has not yet.
    func isGoing(_ c: Comment, under id: UUID) -> Bool { going[id]?.contains { $0.id == c.id } ?? false }
    private func given(_ cheer: Cheer?, in t: PostTalk) -> PostTalk {
        guard let me = social?.me else { return t }
        var t = t; t.people.removeAll { $0.person.id == me.id }
        if let cheer { t.people.insert(.init(sign: cheer, person: Fellow(me)), at: 0) }
        return t
    }

    // MARK: The list

    /// The newest part of it. `whole`: pulled down by hand, so nothing further down stays that could be gone by now.
    func load(whole: Bool = false) async {
        guard let me = social?.me?.id, !demo else { return }
        asks += 1; let ask = asks, at = changes, part: FeedPart
        do { part = try await self.ask("friends_feed", Part()) } catch {
            if ask > taken { trouble = (error as? SocialError)?.absent == true ? nil : Self.words(error) }
            return
        }
        guard ask > taken, social?.me?.id == me else { return }
        taken = ask; trouble = nil; loaded = true
        let ids = take(part, since: at), top = ids.first.flatMap { held[$0]?.at } ?? .distantPast
        // Shown from this phone while the list was on its way: it is not in it.
        let new = order.filter { touched[$0, default: 0] > at && !ids.contains($0) && held[$0]?.at ?? .distantPast > top }
        // What was scrolled to stays, where it goes on from this part without a gap.
        var rest: [UUID] = []
        if !whole, part.next != nil, let last = ids.last, let i = order.firstIndex(of: last) { rest = order[(i + 1)...].filter { !ids.contains($0) } }
        if rest.isEmpty { next = part.next }
        first = (Set(ids), part.next); order = new + ids + rest
        save()
    }
    /// The next part, when the end of the list comes into sight.
    func more() async {
        guard let from = next, let me = social?.me?.id, !turning, !demo else { return }
        turning = true; defer { turning = false }
        let at = changes
        guard let part: FeedPart = try? await ask("friends_feed", Part(before: from)), social?.me?.id == me, next == from else { return }
        let ids = take(part, since: at)
        order += ids.filter { !order.contains($0) }; next = part.next
    }
    private struct Part: Encodable { var before: String?, most = 20 }
    /// The posts of a list that was asked for when `at` changes had been made here.
    private func take(_ part: FeedPart, since at: Int) -> [UUID] {
        part.posts.compactMap(\.value).filter { !gone.contains($0.id) }.map { p in
            if touched[p.id, default: 0] <= at { held[p.id] = p }
            if let mark = p.mark { shown[mark] = p.id }
            return p.id
        }
    }
    private func touch(_ id: UUID) { changes += 1; touched[id] = changes }

    /// One post with what stands under it. False: it is gone, or not for you any more.
    @discardableResult func look(at id: UUID) async throws -> Bool {
        guard let me = social?.me?.id, !demo else { return held[id] != nil }
        // Something was changed here while the answer was on its way: once more.
        for _ in 0..<3 {
            let at = changes, whole: WholePost? = try await ask("one_post", ["post": id])
            guard social?.me?.id == me else { return false }
            guard let whole else { drop(id); save(); return false }
            guard touched[id, default: 0] <= at else { continue }
            held[id] = whole.post; talks[id] = whole.talk; save()
            break
        }
        return true
    }

    // MARK: Hearts

    /// Gives a sign, or takes it back when it was given already. The answer to a tap that is still on its way is waited for:
    /// then the last one goes, so any number of taps ends where it should.
    @discardableResult func tap(_ cheer: Cheer, on id: UUID) -> Task<Void, Never>? {
        guard let p = post(id) else { return nil }
        problem = nil; wishes[id] = Wish(cheer: p.mine == cheer ? nil : cheer)
        guard busy.insert(id).inserted else { return nil }
        return Task { await send(id); busy.remove(id) }
    }
    private func send(_ id: UUID) async {
        struct Ask: Encodable { var post: UUID, given: Cheer? }
        let me = social?.me?.id
        while let wish = wishes[id], let was = held[id], wish.cheer != was.mine {
            do {
                let now: Post = demo ? was.with(wish.cheer) : try await ask("react_to_post", Ask(post: id, given: wish.cheer))
                guard social?.me?.id == me, held[id] != nil else { return }
                touch(id); held[id] = now
                if let t = talks[id] { talks[id] = given(now.mine, in: t) }
                if wishes[id] == wish { break }
            } catch {
                guard social?.me?.id == me else { return }
                // As it was before, and why. What was tapped meanwhile stood on this one, and goes too.
                wishes[id] = nil; refused(error, id); return
            }
        }
        wishes[id] = nil; save()
    }
    private func refused(_ error: any Error, _ id: UUID) {
        problem = Self.words(error)
        if error as? SocialError == .gone { drop(id); save() }
    }

    // MARK: Comments

    /// Puts a comment under a post. It stands there at once; refused, its words are back in `drafts`, and why is thrown.
    func say(_ text: String, on id: UUID) async throws {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines).cut(Comment.most)
        guard let me = social?.me, held[id] != nil, !text.isEmpty else { return }
        guard Kindness.clean(text) else { drafts[id] = text; throw SocialError(words: tr("That has words we do not allow.")) }
        struct Ask: Encodable { var post: UUID, comment: UUID, said: String }
        let new = unsure[id].flatMap { $0.text == text ? $0 : nil } ?? Comment(id: UUID(), author: Fellow(me), text: text, at: .now)
        going[id, default: []].append(new); drafts[id] = nil
        defer { going[id]?.removeAll { $0.id == new.id } }
        do {
            let said: Comment = demo ? new : try await ask("comment_on_post", Ask(post: id, comment: new.id, said: text))
            guard social?.me?.id == me.id, held[id] != nil else { return }
            unsure[id] = nil; touch(id); held[id]?.comments += 1
            talks[id, default: PostTalk()].comments.append(said); save()
        } catch {
            guard social?.me?.id == me.id else { throw error }
            // Written on meanwhile: that stays, after what came back.
            unsure[id] = new; drafts[id] = [text, drafts[id] ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
            if error as? SocialError == .gone { drop(id); save() }
            throw error
        }
    }
    /// Whoever wrote it may take it away, and whoever's post it stands under.
    func mayDelete(_ c: Comment, under id: UUID) -> Bool { [c.author.id, held[id]?.author.id].contains(social?.me?.id) }
    func delete(_ c: Comment, under id: UUID) async throws {
        guard let i = talks[id]?.comments.firstIndex(where: { $0.id == c.id }), let me = social?.me?.id else { return }
        talks[id]?.comments.remove(at: i); held[id]?.comments -= 1; touch(id)
        do { if !demo { try await tell("delete_comment", ["comment": c.id]) } } catch {
            if social?.me?.id == me, talks[id]?.comments.contains(where: { $0.id == c.id }) == false {
                let all = talks[id]?.comments ?? []
                talks[id]?.comments.insert(c, at: min(i, all.count)); held[id]?.comments += 1; touch(id)
            }
            throw error
        }
        // A look that was asked for before the server took it away still has it.
        touch(id); save()
    }

    // MARK: Your own

    /// Shows it to friends. The same thing twice is one post, also after a lost answer.
    @discardableResult func share(_ feat: Feat, words: String? = nil) async throws -> Post {
        guard let me = social?.me else { throw SocialError.closed }
        var feat = feat, said = (words ?? feat.words ?? "").trimmingCharacters(in: .whitespacesAndNewlines).cut(Feat.sentence)
        said = said.canBeSeen ? said : ""; feat.words = said.isEmpty ? nil : said
        guard Kindness.clean(said) else { throw SocialError(words: tr("That has words we do not allow.")) }
        let mark = feat.mark(of: me.id)
        let new: Post = demo ? Post(id: UUID(), author: Fellow(me), at: .now, feat: feat, mark: mark) : try await ask("share_post", ["post": Shown(feat: feat, mark: mark)])
        guard social?.me?.id == me.id else { return new }
        gone.remove(new.id); touch(new.id); held[new.id] = new; shown[mark] = new.id; loaded = true
        place(new.id); save()
        return new
    }
    /// What goes to the server: what is shown, and the number that keeps it from being there twice. Nothing else.
    struct Shown: Encodable {
        var feat: Feat, mark: UUID
        private enum Key: String, CodingKey { case mark }
        func encode(to e: any Encoder) throws { try feat.encode(to: e); var c = e.container(keyedBy: Key.self); try c.encode(mark, forKey: .mark) }
    }
    /// The post that this was shown with, if it was.
    func shared(_ feat: Feat) -> UUID? { social?.me.flatMap { shown[feat.mark(of: $0.id)] } }
    /// Takes one of your own back, with all that stands under it.
    func takeBack(_ id: UUID) async throws {
        guard let me = social?.me?.id else { throw SocialError.closed }
        let was = (post: held[id], talk: talks[id], marks: shown.filter { $0.value == id }, listed: order.contains(id))
        drop(id)
        do { if !demo { try await tell("take_back_post", ["post": id]) } } catch {
            if social?.me?.id == me {
                gone.remove(id); held[id] = was.post; talks[id] = was.talk; shown.merge(was.marks) { a, _ in a }; touch(id)
                if was.listed { place(id) }
            }
            throw error
        }
        save()
    }
    /// Where it belongs in the list by its time.
    private func place(_ id: UUID) {
        guard let at = held[id]?.at, !order.contains(id) else { return }
        order.insert(id, at: order.firstIndex { held[$0].map { $0.at < at } ?? false } ?? order.endIndex)
    }
    private func drop(_ id: UUID) {
        gone.insert(id); held[id] = nil; talks[id] = nil; wishes[id] = nil; order.removeAll { $0 == id }; shown = shown.filter { $0.value != id }
        heard.removeAll { $0.post == id }
    }

    // MARK: Who may be here

    /// The server's list of friends: what anybody else showed is out of sight, as it is there.
    func keep(_ friends: [UUID]) {
        guard let me = social?.me?.id else { return }
        let circle = Set(friends + [me]), others = held.values.filter { !circle.contains($0.author.id) }.map(\.id)
        guard !others.isEmpty else { return }
        others.forEach { drop($0); gone.remove($0) }; save()
    }
    /// Somebody who is no friend any more. Their posts go, and what they wrote and tapped under yours; blocked, under everybody's.
    func forget(_ person: UUID, blocked: Bool = false) {
        guard let me = social?.me?.id else { return }
        for p in held.values where p.author.id == person { drop(p.id); gone.remove(p.id) }
        for (id, t) in talks where blocked || held[id]?.author.id == me {
            let said = t.comments.count { $0.author.id == person }, sign = t.people.first { $0.person.id == person }?.sign
            guard said > 0 || sign != nil else { continue }
            talks[id]?.comments.removeAll { $0.author.id == person }; talks[id]?.people.removeAll { $0.person.id == person }
            held[id]?.comments -= said
            if let sign, let n = held[id]?.signs[sign] { held[id]?.signs[sign] = n > 1 ? n - 1 : nil }
            touch(id)
        }
        heard = heard.compactMap { n in var n = n; n.people.removeAll { $0.id == person }; return n.people.isEmpty ? nil : n }
        save()
    }
    /// A post or a comment that should not be here, for us to look at (App Store guideline 1.2). Whose it is the server knows.
    func report(post: UUID? = nil, comment: UUID? = nil, reason: String) async throws {
        guard let me = social?.me, !demo else { return }
        struct New: Encodable { var reporter: UUID, post_id: UUID?, comment_id: UUID?, reason: String }
        try await api.call("reports", "POST", New(reporter: me.id, post_id: post, comment_id: comment, reason: reason))
    }

    // MARK: What is new

    /// The newest first. Who asks to be friends and who asks you along this phone knows by itself too, without the time; what
    /// was answered in the meantime is no question any more.
    var notices: [Notice] {
        let asked = asked, open = Set(asked.map(\.id)), said = heard.filter { ![.request, .invite].contains($0.kind) || open.contains($0.id) }, there = Set(said.map(\.id))
        return (asked.filter { !there.contains($0.id) } + said).map { n in var n = n; n.new = isNew(n); return n }
    }
    /// How many of them, for the bell.
    var new: Int { notices.count(where: \.new) }
    private var asked: [Notice] {
        guard let social else { return [] }
        return social.asking.compactMap { f in f.from.map { Notice(id: "request " + f.id.uuidString.lowercased(), kind: .request, people: [Fellow($0)], new: true) } }
            + social.invitations.map { p in
                Notice(id: "invite " + p.id.uuidString.lowercased(), kind: .invite, people: [p.host?.profiles.map(Fellow.init) ?? Fellow(id: p.owner)], new: true, plan: .init(id: p.id, place: p.details.placeName, starts: p.details.moment))
            }
    }
    private func isNew(_ n: Notice) -> Bool { n.new && !met.contains(n.id) && n.at.map { $0 > until } ?? true }

    /// Asks the server what is new. With each look at friends and plans (`Social.refresh`); one that does not know the question is
    /// left alone for a while.
    func hear() async {
        guard let me = social?.me?.id, !demo, .now > later else { return }
        guard let list: NoticeList = try? await ask("my_notices", [String: String]()), social?.me?.id == me else { return }
        heard = list.notices; mark = list.mark
        // It was seen here and the server does not know: the mark did not arrive.
        if heard.contains(where: \.new), !notices.contains(where: \.new) { await tellSeen() }
        // The list is there when its page opens for the first time.
        if !loaded { await load() }
        save()
    }
    /// All of it was on the screen.
    func saw() async {
        guard notices.contains(where: \.new) else { return }
        for case let id? in notices.map({ $0.kind == .invite ? $0.plan?.id : nil }) { social?.saw(invitation: id) }
        until = heard.compactMap(\.at).max() ?? until; met = Set(asked.map(\.id)); save()
        await tellSeen()
    }
    private func tellSeen() async { if let mark, open, !demo { try? await tell("saw_notices", ["mark": mark]) } }

    // MARK: Asking

    private func ask<T: Decodable & Sendable>(_ name: String, _ body: some Encodable & Sendable) async throws -> T { try SocialAPI.decode(T.self, try await tell(name, body)) }
    @discardableResult private func tell(_ name: String, _ body: some Encodable & Sendable) async throws -> Data {
        let me = social?.me?.id
        do {
            let said = try await api.call("rpc/" + name, "POST", body)
            if !open, social?.me?.id == me { open = true }
            return said
        } catch let e as SocialError where e.absent {
            later = .now + 600
            if social?.me?.id == me { open = false; loaded = true }
            throw e
        }
    }
    private static func words(_ error: any Error) -> String { (error as? SocialError ?? .server).words }

    // MARK: Kept on the phone

    private struct Saved: Codable {
        var account: UUID, posts: [Kept], next: String?, talks: [UUID: PostTalk], shown: [UUID: UUID], heard: [Notice], mark: String?, until: Date, met: Set<String>, open: Bool
        /// One that the version before could show, and this one cannot, is left out.
        struct Kept: Codable {
            var value: Post?
            init(_ p: Post) { value = p }
            init(from d: any Decoder) throws { value = try? Post(from: d) }
            func encode(to e: any Encoder) throws { try value?.encode(to: e) }
        }
    }
    /// The first part of the list with what stands under it, and what is new.
    private func save() {
        guard let me = social?.me?.id, !demo else { return }
        let end = order.lastIndex { first.ids.contains($0) } ?? order.endIndex - 1, top = order.isEmpty ? [] : Array(order[...end]), kept = Set(top)
        let s = Saved(account: me, posts: top.compactMap { held[$0].map(Saved.Kept.init) }, next: first.next, talks: talks.filter { kept.contains($0.key) }, shown: shown, heard: heard, mark: mark, until: until, met: met, open: open)
        defaults.set(try? JSONEncoder().encode(s), forKey: Self.key)
    }
    /// Signed out: nothing of it is the business of whoever comes next.
    func clear() {
        defaults.removeObject(forKey: Self.key)
        held = [:]; order = []; talks = [:]; next = nil; wishes = [:]; going = [:]; drafts = [:]; problem = nil; loaded = false; trouble = nil; open = false; shown = [:]
        heard = []; mark = nil; until = .distantPast; met = []; touched = [:]; gone = []; first = ([], nil); unsure = [:]
        // What is still on its way was for the account before.
        taken = asks
    }

    #if DEBUG
    /// -social: what the three invented people showed, and what they said to it.
    private func sample(_ social: Social) {
        guard let you = social.me, let maya = social.friends.first(where: { $0.handle == "mayalin" }), let eli = social.friends.first(where: { $0.handle == "elipark" }) else { return }
        open = true; loaded = true
        func ago(_ hours: Double) -> Date { .now - hours * 3_600 }
        func add(_ who: Profile, _ hours: Double, _ feat: Feat, _ signs: [(Profile, Cheer)] = [], _ said: [(Profile, Double, String)] = []) {
            var p = Post(id: UUID(), author: Fellow(who), at: ago(hours), feat: feat, comments: said.count)
            for (person, sign) in signs { p.signs[sign, default: 0] += 1; if person.id == you.id { p.mine = sign } }
            if who.id == you.id { p.mark = feat.mark(of: you.id); shown[feat.mark(of: you.id)] = p.id }
            held[p.id] = p; order.append(p.id)
            talks[p.id] = PostTalk(comments: said.map { Comment(id: UUID(), author: Fellow($0.0), text: $0.2, at: ago($0.1)) }, people: signs.map { .init(sign: $0.1, person: Fellow($0.0)) })
        }
        func day(_ hours: Double) -> String { Feat.day(ago(hours), nil) }
        var hike = Feat(.outing, key: "", day: day(5), sport: .hike, metres: 8_690, seconds: 8_640, climb: 268, place: "Mount Livermore"); hike.words = "The fog stayed under us the whole way."
        add(maya, 3, hike, [(eli, .heart)], [(eli, 2.5, "Was it windy at the top?"), (maya, 2.2, "A little. Bring a jacket.")])
        add(eli, 26, Feat(.record, key: "", day: day(27), sport: .run, metres: 5_000, seconds: 1_661, record: .fastest), [(maya, .clap), (you, .heart)])
        add(you, 49, Feat(.badge, key: "sample", day: day(50), badge: .highGround), [(eli, .heart), (maya, .peak)], [(maya, 0.7, "That last hill is no joke")])
        add(maya, 74, Feat(.streak, key: "", day: day(74), count: 12), [(eli, .heart)])
        add(eli, 98, Feat(.week, key: "", day: day(200), metres: 31_200, seconds: 18_600, count: 3))
        add(maya, 146, Feat(.record, key: "", day: day(147), sport: .hike, seconds: 4_320, climb: 609.6, record: .climb), [(you, .peak), (eli, .clap)], [(eli, 145, "How are your legs today?")])
        add(eli, 170, Feat(.outing, key: "", day: day(171), sport: .ride, metres: 32_400, seconds: 5_940, climb: 410, place: "Rodeo Beach"), [(maya, .sun)])
        let badge = order[2], feat = held[badge]?.feat
        heard = [Notice(id: "comment 1", kind: .comment, people: [Fellow(maya)], text: "That last hill is no joke", at: ago(0.7), new: true, post: badge, feat: feat),
                 Notice(id: "heart 1", kind: .heart, people: [Fellow(eli), Fellow(maya)], sign: .heart, at: ago(5), new: true, post: badge, feat: feat)]
        heard += asked.map { n in var n = n; n.at = ago(n.kind == .request ? 7 : 20); n.new = n.kind == .request; return n }
        if let plan = social.plans.first { heard.append(Notice(id: "coming 1", kind: .coming, people: [Fellow(maya)], at: ago(31), new: false, plan: .init(id: plan.id, place: plan.details.placeName, starts: plan.details.moment))) }
    }
    #endif
}
