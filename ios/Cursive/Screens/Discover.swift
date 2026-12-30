import MapKit
import os
import SwiftData
import SwiftUI

/// The way back to the phone's place, under the town line: "Use my location" while iOS has not asked (it asks on this
/// tap, never before), or a line to Cursive's page in Settings once it was refused. Nothing when Screen Time blocks it.
struct LocationWayBack: View {
    var finder: Finder
    @State private var allowed = Here.manager.authorizationStatus
    @State private var busy = false
    var body: some View {
        Group {
            switch allowed {
            case .notDetermined:
                KitButton(text: tr("Use my location"), style: .quiet, busy: busy) {
                    Task { busy = true; await finder.useLocation(); busy = false; allowed = Here.manager.authorizationStatus }
                }
            case .denied:
                // Short enough to stay whole on two lines at the largest text.
                KitButton(text: tr("Turn on location"), style: .quiet) {
                    UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
                }
                .accessibilityHint(tr("Opens Cursive's page in Settings"))
            default: EmptyView()
            }
        }
        // Back from Settings with location on: the places near, with no question (iOS has its answer).
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            let was = allowed
            allowed = Here.manager.authorizationStatus
            if was == .denied, [.authorizedWhenInUse, .authorizedAlways].contains(allowed) { Task { await finder.useLocation() } }
        }
    }
}

/// Finds and holds what the screens show.
@MainActor @Observable final class Finder {
    let engine = GemFinder()
    /// The best mornings near the person: Home's photograph.
    let mornings = Mornings()
    var feed: [Gem] = []
    /// A place to open, with the morning it is opened for.
    struct Opening: Hashable {
        var gem: Gem
        var aim: Aim?
        var sky: SkyCall?
    }
    /// Where places are looked for, as soon as that is known.
    private(set) var near: CLLocation?
    /// A town or an address looked around instead of the phone's own place, while location is on. The drives still start
    /// where the person is. Forgotten with the next start.
    private(set) var elsewhere: CLLocation?
    /// What else there is within the drive, for the map.
    var more: [Gem] = []
    /// There was too little within the drive asked for: it looked this far.
    private(set) var widened: Radius?
    var answer: Answer?
    var sentence = ""
    var followUp: FollowUp?
    var pending: Wish?
    var status: String? { didSet { if status == nil { trouble = nil } } }
    /// What `status` speaks of, where a screen has to know: its words are in the language of the person.
    enum Trouble { case town, unknown, offline }
    var trouble: Trouble?
    var busy = false
    /// The town you are in, for the header.
    var city: String?
    /// Discover's own sky photo, never one of the cards' photos.
    var header: Shot?
    /// The peaks within reach, from the database (not only the feed's cards), and the ground here: what the wishes
    /// offered are judged on (coordinator, 2026-12-21: SF did not offer above the clouds; Dallas offered a peak for an
    /// 830 ft knob).
    var peaks: [Gem] = []
    var ground: Double?
    /// The ground here is known, or known not to come. Until then nothing is judged by another town's.
    private(set) var measured = false

    func land(_ here: CLLocation) async {
        let rows = try? await PlacesAPI.live.search(.init(near_lat: here.coordinate.latitude, near_lon: here.coordinate.longitude,
                                                          radius_km: Wish.farthest / 1_000, kinds: ["peak", "volcano"], lim: 30))
        peaks = (rows ?? []).map(Feed.gem)
    }

    /// True while an answer's rows are shown and their pictures, towns and sky are still coming.
    var filling = false
    /// The phone's place is not known and none was before: the screen asks for a town, its field ready.
    var needTown = false
    static var townLine: String { tr("Where are you? Type a town to see places near it.") }
    /// A typed town with no connection: not "not found", which it may well be.
    static var noConnection: String { tr("There is no connection, so the town cannot be looked up.") }

    /// A typed town in place of the phone's: kept, then the feed (and the ask waiting, if any) for it. `found`: the maps know it.
    func choose(_ town: String, found: () -> Void = {}) async {
        guard let (at, name) = await Here.choose(town) else {
            let online = await Here.online()
            status = online ? tr("\(town) was not found. Try another town.") : Finder.noConnection; trouble = online ? .unknown : .offline
            return
        }
        city = name; needTown = false; status = nil; fresh = false; elsewhere = Here.allowed ? at : nil
        found()
        if !sentence.isEmpty, answer == nil { await ask(sentence) }
        await loadFeed(at: at)
    }

    /// "Use my location" from the town line: iOS asks now, on this tap, then the ask waiting (if any) and the feed.
    func useLocation() async {
        Here.explained = true
        status = nil; fresh = false; elsewhere = nil
        if !sentence.isEmpty, answer == nil { await ask(sentence) }
        await loadFeed()
    }

    /// Wishes the land here allows, from the kinds within an hour or so (coordinator, 2026-12-21: above the clouds was
    /// offered in Chicago, Houston and Dallas). Above the clouds needs a peak at least 1,000 ft (305 m) over the town;
    /// a peak for sunset one at least 500 ft (150 m) over it. Without the ground known, the heights count from the sea.
    static func wishes(_ places: [Gem], ground: Double? = nil) -> [String] {
        let near = places.filter { $0.candidate.metres <= Wish.farthest }, kinds = Set(near.map(\.kind))
        func over(_ m: Double) -> Bool { near.contains { [.peak, .volcano].contains($0.kind) && ($0.candidate.ele ?? 0) - (ground ?? 0) >= m } }
        var w: [String] = []
        if over(305) { w.append("Above the clouds") }
        if over(150) { w.append("A peak for sunset") } else if kinds.contains(.view) { w.append("Sunset at a lookout") }
        if kinds.contains(.beach) { w.append("A quiet beach") }
        if kinds.contains(.beach) || kinds.contains(.lighthouse) { w.append("Sunrise by the ocean") }
        if kinds.contains(.waterfall) { w.append("A waterfall") }
        return w + ["Somewhere nobody goes", "Easy and pretty"]
    }
    /// A wish as it is shown: it is asked in English, which `Wish` reads. A sentence someone typed stays as it is.
    static func word(_ wish: String) -> String {
        switch wish {
        case "Above the clouds": tr("Above the clouds")
        case "A peak for sunset": tr("A peak for sunset")
        case "Sunset at a lookout": tr("Sunset at a lookout")
        case "A quiet beach": tr("A quiet beach")
        case "Sunrise by the ocean": tr("Sunrise by the ocean")
        case "A waterfall": tr("A waterfall")
        case "Somewhere nobody goes": tr("Somewhere nobody goes")
        case "Easy and pretty": tr("Easy and pretty")
        case "3 mile run": tr("3 mile run")
        case "5 km run": tr("5 km run")
        case "30 minute walk": tr("30 minute walk")
        default: wish
        }
    }

    /// The last good feed, drawn before anything is asked (docs/brief-v1.md 5A6).
    private var saved = Feed.load()
    /// True once this start has its own places (or knows it cannot have them).
    var fresh = false

    init() {
        #if DEBUG
        // The paywall's shots open before any feed, as a first start does.
        if Dump.screen == "pro" || ProcessInfo.processInfo.arguments.contains("-fresh") { saved = nil }
        if ProcessInfo.processInfo.arguments.contains("-fresh") { Here.chosen = nil }
        #endif
        if let saved { feed = saved.cards; more = saved.rows; city = saved.city }
        Finder.log.debug("feed saved \(self.feed.count) cards, first photo \(self.feed.first?.shot.map { $0.waiting ? "tiny" : "sharp" } ?? "none", privacy: .public)")
    }

    static let log = Logger(subsystem: "app.cursive.prototype", category: "feed")

    /// A load is under way: coming back to this tab does not start a second one.
    private var loading = false
    /// Which load counts: a town chosen meanwhile takes the place of the one under way.
    @ObservationIgnored private var load = 0

    /// Somewhere else is asked for on the way in: the places of the town before go, and a load still under way for it says
    /// nothing any more.
    func forget() { load += 1; loading = false; fresh = false; near = nil; feed = []; more = [] }

    /// `place`: the town or address just chosen; else where the phone is.
    func loadFeed(at place: CLLocation? = nil) async {
        guard place != nil || !fresh && !loading else { return }
        load += 1
        let mine = load
        loading = true; defer { if mine == load { loading = false } }
        status = nil
        let t0 = Date.now
        #if DEBUG
        var times: [String] = []
        #endif
        func mark(_ s: String) {
            Finder.log.debug("feed \(s, privacy: .public) \(Date.now.timeIntervalSince(t0), format: .fixed(precision: 2)) s")
            #if DEBUG
            // How long each step took, to be read from outside: the simulator's log does not show debug lines.
            times.append(String(format: "%@ %.2f", s, Date.now.timeIntervalSince(t0))); try? times.joined(separator: "\n").write(to: URL.cachesDirectory.appending(path: "feed-times.txt"), atomically: true, encoding: .utf8)
            #endif
        }
        var at = place ?? elsewhere
        if at == nil { await Here.precise(); at = await Here.now() }
        guard mine == load else { return }
        guard let here = at else { needTown = true; status = Finder.townLine; trouble = .town; return }
        needTown = false; near = here
        let from = Here.start(for: here), radius = Radius.chosen, stood = place == nil && elsewhere == nil && Here.allowed
        Roads.shared.stand(at: from)
        // Asked for before the places: a first morning is judged by it, and on a new phone it comes over the network.
        measured = false
        Task {
            let low = await Relief.low(near: here.coordinate)
            if mine == load { ground = low; measured = true }
        }
        #if DEBUG
        if Dump.args.contains("-slowfeed") { try? await Task.sleep(for: .seconds(8)) }
        #endif
        Task { if let r = MKReverseGeocodingRequest(location: here), let item = try? await r.mapItems.first, mine == load { city = item.addressRepresentations?.cityName } }
        let found: Feed.Found
        mark("here")
        do { found = try await Feed.find(here, from: from, within: radius, api: PlacesAPI.live) }
        catch {
            guard mine == load else { return }
            // With a saved feed nothing is said; on a first start, one sentence and Try again.
            if feed.isEmpty { status = error as? PlacesError == .offline ? tr("You are offline. Places show here once you are connected.") : tr("Places could not be reached just now.") }
            return
        }
        guard mine == load else { return }
        fresh = true
        feed = Feed.merge(shown: feed, fresh: found.cards); more = Feed.merge(shown: more, fresh: found.rows); widened = found.widened
        status = feed.isEmpty ? tr("No places are known near here yet.") : nil
        mark("cards \(feed.count)")
        Task { await land(here) }
        func keep() {
            Feed.save(.init(cards: feed, rows: more, city: city, lat: here.coordinate.latitude, lon: here.coordinate.longitude, stood: stood, within: radius.minutes, widened: widened))
        }
        keep()
        await photos { [self] in
            guard mine == load else { return }
            mark("first photo")
            // Saved as soon as the first card has its photo, so the next start draws it from the first frame.
            keep()
        }
        guard mine == load else { return }
        mark("photos")
        await areas()
        guard mine == load else { return }
        // Not every drive was known when the places were chosen. Now that they are, one that is too far gives way.
        await Roads.shared.measure(feed, from: from)
        let far = radius.seconds * (widened == nil ? 1.1 : 4)
        if mine == load, feed.contains(where: { Roads.shared.apart.contains($0.id) || (Roads.shared.way(to: $0.id)?.seconds ?? 0) > far }), let again = try? await Feed.find(here, from: from, within: radius, api: PlacesAPI.live), mine == load {
            withAnimation(.easeInOut(duration: 0.3)) { feed = Feed.merge(shown: feed, fresh: again.cards); more = Feed.merge(shown: more, fresh: again.rows); widened = again.widened }
            await photos()
            guard mine == load else { return }
        }
        keep(); saved = Feed.load()
    }

    /// Another drive: the places and the mornings within it.
    func look(within radius: Radius) async {
        guard radius != .chosen else { return }
        Radius.chosen = radius
        fresh = false; load += 1; loading = false
        async let sky: Void = mornings.load(quietly: true)
        await loadFeed()
        await sky
    }

    /// Every card's sharp photo, in the order they are on screen; the first three also get their small copy (A25), which
    /// goes ahead, for a slow network. A card without a photo, or whose photo never comes, shows its land.
    private func photos(first: () -> Void = {}) async {
        let scale = UITraitCollection.current.displayScale
        func put(_ id: String, _ shot: Shot?) { if let shot, let j = feed.firstIndex(where: { $0.id == id }) { feed[j].shot = shot } }
        // Land stands in for a photo that did not come; the photo is asked for again at the next start.
        func bare(_ s: Shot?) -> Bool { s == nil || s?.source == .terrain }
        func small(_ i: Int) async {
            guard i < feed.count, feed[i].candidate.photoFile != nil, bare(feed[i].shot) else { return }
            let gem = feed[i], shot = await Photos.fetchTiny(gem.candidate)
            // Never over the sharp one, when that was quicker.
            if bare(feed.first { $0.id == gem.id }?.shot) { put(gem.id, shot) }
        }
        func sharp(_ i: Int) async {
            guard i < feed.count else { return }
            let gem = feed[i], width = Photos.width(for: 200, scale: scale)
            // A copy fetched for a small row is not enough for a card.
            let short = gem.shot.map { $0.source == .commons && (Photos.widest($0).width ?? width) < width } ?? false
            guard gem.shot?.waiting ?? true || (gem.candidate.photoFile != nil && (short || bare(gem.shot))) else { return }
            var shot = gem.candidate.photoFile != nil ? await Photos.fetch(gem.candidate, width: width, ahead: i == 0) : nil
            // The photo did not come: the land, sharp, rather than a small copy left blurred.
            if shot == nil, gem.shot?.waiting ?? true { shot = await engine.shot(for: gem.candidate) }
            put(gem.id, shot)
        }
        let below = feed.indices.dropFirst().filter { feed[$0].candidate.photoFile != nil }
        // Photos.Line lets two through at a time: beside the first sharp one come the small copies, then the rest, so a
        // slow network never has two large photos in front of the small ones.
        async let others: Void = {
            for i in 0..<3 { await small(i) }
            await withTaskGroup(of: Void.self) { g in for i in below { g.addTask { await sharp(i) } } }
        }()
        await sharp(0)
        first()
        await others
        for i in feed.indices where i < feed.count && feed[i].candidate.photoFile == nil { await sharp(i) }
    }

    /// The town each place is in, from Apple Maps, once the cards are up.
    private func areas() async {
        for i in feed.indices {
            // Another town's places may have come in meanwhile, and fewer of them.
            guard i < feed.count else { return }
            let gem = feed[i]
            guard gem.area == nil, let r = MKReverseGeocodingRequest(location: CLLocation(latitude: gem.candidate.latitude, longitude: gem.candidate.longitude)),
                  let item = try? await r.mapItems.first else { continue }
            let area = item.addressRepresentations?.cityWithContext ?? item.addressRepresentations?.regionName
            if i < feed.count, feed[i].id == gem.id { feed[i].area = area }
        }
    }

    /// Back on Home. A few miles on, the drives are measured from where the person is now; in another town, the places near
    /// that one come in.
    func back() async {
        guard let here = await Here.now(), !loading, fresh, let near else { return }
        if elsewhere == nil, near.distance(from: here) > 8_000 { fresh = false; await loadFeed(); return }
        await Roads.shared.measure(feed, from: elsewhere == nil ? here : Here.start(for: near))
    }

    /// Try again, after a first start that could not reach places.
    func retry() async { fresh = false; await loadFeed() }

    /// Which question counts: a newer one takes the place of the one still being answered.
    @ObservationIgnored private var asked = 0
    private func begin() -> Int { asked += 1; busy = true; filling = false; return asked }

    func ask(_ sentence: String) async {
        self.sentence = sentence
        let mine = begin(); defer { if mine == asked { busy = false } }
        answer = nil; followUp = nil
        let t0 = Date.now
        let (wish, _) = await Wish.read(sentence)
        guard mine == asked else { return }
        Finder.log.debug("ask read \(Date.now.timeIntervalSince(t0), format: .fixed(precision: 2)) s")
        if let question = wish.followUp { pending = wish; followUp = question; return }
        await run(wish, mine)
    }
    /// The same for a wish that is understood already.
    func ask(_ sentence: String, as wish: Wish) async {
        self.sentence = sentence
        let mine = begin(); defer { if mine == asked { busy = false } }
        answer = nil; followUp = nil
        if let question = wish.followUp { pending = wish; followUp = question; return }
        await run(wish, mine)
    }

    func reply(_ option: String) async {
        guard var wish = pending else { return }
        let mine = begin(); defer { if mine == asked { busy = false } }
        wish.answer(option); followUp = nil; pending = nil
        await run(wish, mine)
    }

    /// The best open sky in the next 24 daylight hours, said as "today" or "tomorrow".
    static func best(_ hours: [SkyHour], now: Date = .now) -> (chance: SkyCall.Chance, when: String)? {
        let soon = hours.filter { $0.date > now && $0.date < now + 86_400 && $0.daylight }
        let rank = { (c: SkyCall.Chance) in c == .good ? 2 : c == .fair ? 1 : 0 }
        guard let h = soon.max(by: { rank(Sky.open($0)) < rank(Sky.open($1)) }) else { return nil }
        return (Sky.open(h), Calendar.current.isDateInToday(h.date) ? "today" : "tomorrow")
    }

    /// "None fit": look twice as far, up to 50 miles. False when it is already as far as it can go.
    func widen() async -> Bool {
        guard var wish = answer?.wish else { return false }
        let now = wish.reach()
        guard now < (wish.spot == nil ? Wish.farthest : 160_000) else { return false }
        wish.driveMinutes = Int(now / 750) * 2
        let mine = begin(); defer { if mine == asked { busy = false } }
        await run(wish, mine)
        return true
    }

    private func run(_ wish: Wish, _ mine: Int) async {
        var wish = wish
        let person = await Here.now()
        if wish.near != nil, wish.spot == nil { wish.spot = await Wish.Spot.find(wish, from: person) }
        guard mine == asked else { return }
        // A place that is named needs no other.
        guard let here = person ?? wish.spot?.location else { needTown = true; status = Finder.townLine; trouble = .town; return }
        // The rows first (busy ends with them), then their pictures and towns, then the sky, each in place.
        let t0 = Date.now
        func mark(_ s: String) { Finder.log.debug("ask \(s, privacy: .public) \(Date.now.timeIntervalSince(t0), format: .fixed(precision: 2)) s") }
        // Its own finder: why it found nothing, and the nearest instead, are kept in there.
        let from = person.map { p in p.distance(from: here) < 300_000 ? p : here } ?? here
        let shown = await Asker.rows(wish, byModel: false, here: here, finder: GemFinder())
        guard mine == asked else { return }
        answer = shown; busy = false; filling = true
        Task { await Roads.shared.measure(shown.gems, from: from) }
        defer { if mine == asked { filling = false } }
        mark("rows \(shown.gems.count)")
        let dressed = await engine.dress(shown.gems)
        mark("dressed")
        guard mine == asked else { return }
        answer?.dress(dressed)
        guard var a = answer else { return }
        await Asker.sky(&a, here: here, source: Sky.live)
        guard mine == asked else { return }
        answer?.sky = a.sky; answer?.skies = a.skies; answer?.notes = a.notes
        mark("sky")
    }
}

/// The app: one place per tab, each with its own stack.
struct Root: View {
    @State private var tab = Root.first
    /// Debug: `-tab You` starts there.
    private static var first: Tab {
        #if DEBUG
        if let i = Dump.args.firstIndex(of: "-tab"), i + 1 < Dump.args.count, let t = Tab(rawValue: Dump.args[i + 1]) { return t }
        #endif
        return .home
    }
    @State private var finder = Finder()
    /// Bumped by `goHome`, so the tab's stack starts again at its root.
    @State private var fresh = 0
    @State private var starts = 0
    /// A fresh install starts with the first run (A23), never shown again once finished.
    @State private var firstRun = FirstRunGate.now
    /// Not paid for: the way in, on every start until it is. Settled once, as the app opens, so nobody is put out in the
    /// middle of something; nil while the purchases are being read.
    @State private var unpaid: Bool? = !PayGate.needed || PayGate.paid ? false : nil
    /// Not paid for, but asked along by someone who has: their plans open, and nothing else (docs/business-plan.md). So it
    /// is for who stopped paying and still has an outing to finish or to save.
    private var guest: Bool { unpaid == true && (social.asked() || finishing || tracker.live != nil) }
    @State private var finishing = false
    private func settle(paid: Bool) { finishing = tracker.live != nil || tracker.unfinished != nil; unpaid = !paid }
    /// Came as a guest and pays now: the way in starts at its first question.
    @State private var joined = false
    @Environment(Store.self) private var store
    @Environment(Tracker.self) private var tracker
    @Environment(Social.self) private var social
    var body: some View {
        Group {
            // A fresh install starts at its first page at once, whatever the purchases say.
            if unpaid == nil, !firstRun { Kit.paper.ignoresSafeArea() }
            else if firstRun || unpaid == true, !guest {
                FirstRun(finder: finder, start: joined ? .taste : .promise, back: !firstRun && (Feed.load() != nil || Here.chosen != nil)) {
                    // What Siri was asked for before that is minutes old.
                    Asked.shared.workout = nil; firstRun = false; unpaid = false
                }.id(starts)
            }
            // Never in the way of an outing being recorded, or one that waits to be saved.
            else if Gate.needed, !social.signedIn, tracker.live == nil, tracker.unfinished == nil { Door().transition(.opacity) }
            else { app }
        }
            .animation(.easeInOut(duration: 0.35), value: social.signedIn)
            .animation(.easeInOut(duration: 0.18), value: unpaid)
            .onChange(of: store.checked, initial: true) { if store.checked, PayGate.needed { settle(paid: store.pro) } }
            // The App Store does not always answer. What it says later still counts.
            .task { if unpaid == nil { try? await Task.sleep(for: .seconds(3)); if unpaid == nil { settle(paid: false) } } }
            #if DEBUG
            .onChange(of: store.startsAgain) { finder.feed = []; firstRun = true; unpaid = true; starts += 1; tab = .home }
            #endif
            // An invitation opens at once, before any price. With no code yet, it asks for it.
            .onOpenURL { url in if url.host() == "join", let code = Social.code(in: url.path()) { social.code = code } }
            .sheet(item: Binding { tracker.offers ? nil : social.code.map { Invited(id: $0) } } set: { if $0 != nil || !tracker.offers { social.code = $0?.id } }) { i in
                JoinSheet(text: i.id).environment(\.guest, unpaid == true).presentationBackground(Kit.paper).presentationDragIndicator(.visible).presentationCornerRadius(Kit.radius + 10)
            }
    }
    private var app: some View {
        Group {
            if guest { PlansHome(finder: finder, tab: $tab) { joined = true; unpaid = false }.environment(\.guest, true) }
            else {
                switch tab {
                case .home: HomePage(finder: finder, tab: $tab)
                case .plans: PlansHome(finder: finder, tab: $tab)
                case .you: YouHome(finder: finder, tab: $tab)
                }
            }
        }
        .id(fresh)
        .modifier(KeepsRecording())
        .environment(\.goHome) { t in
            #if DEBUG
            Dump.jumped = true
            #endif
            tab = t; fresh += 1
        }
        .onChange(of: social.tapped, initial: true) { if social.tapped != nil { tab = .plans; fresh += 1 } }
    }
}

private struct Invited: Identifiable { var id: String }

extension EnvironmentValues {
    /// Leaves whatever is open for a tab's root (audit 13: Done after an outing).
    @Entry var goHome: (Tab) -> Void = { _ in }
    /// Someone who has not paid, in for a friend's plan.
    @Entry var guest = false
}

/// Which kinds of place the feed shows: one real switch each.
struct Filters: View {
    @Binding var hidden: String
    /// The families of places, each called by one of its kinds.
    private let kinds: [Kind] = [.peak, .view, .beach, .lake, .trail, .park]
    /// The family a kind goes with.
    nonisolated static func family(_ k: Kind) -> Kind {
        switch k {
        case .peak, .volcano: .peak
        case .beach, .cape, .island, .lighthouse, .pier: .beach
        case .lake, .waterfall, .river, .swim, .spring, .hotSpring, .geyser, .wetland: .lake
        case .trail: .trail
        case .park, .nationalPark, .natureReserve, .garden: .park
        default: .view
        }
    }
    /// The kinds that are not wanted, from what is kept in the settings.
    nonisolated static func off(_ hidden: String = UserDefaults.standard.string(forKey: "hiddenKinds") ?? "") -> Set<Kind> {
        let families = Set(hidden.split(separator: ",").map(String.init))
        return Set(Kind.allCases.filter { families.contains(family($0).rawValue) })
    }
    /// "Filters", with how many kinds are off (audit 29).
    static func word(_ hidden: String) -> String { hidden.isEmpty ? tr("Filters") : tr("Filters \(hidden.split(separator: ",").count)") }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageTitle(tr("Show")).foregroundStyle(Kit.ink).accessibilityAddTraits(.isHeader).padding(.bottom, Spacing.x16)
                ForEach(kinds, id: \.self) { k in
                    let on = Binding(get: { !set.contains(k.rawValue) }, set: { on in
                        var s = set; if on { s.remove(k.rawValue) } else { s.insert(k.rawValue) }
                        hidden = s.sorted().joined(separator: ",")
                    })
                    // The whole 56 pt row is the target and the one element VoiceOver and tests see (audit 32): a button
                    // drawing the switch, since a system Toggle reports its 27 pt switch as a second, smaller target.
                    Button { on.wrappedValue.toggle() } label: {
                        HStack {
                            SignWord(icon: Self.icon(k), text: k == .lake ? tr("Water") : k.title)
                            Spacer()
                            SwitchTrack(on: on.wrappedValue)
                        }
                        .frame(minHeight: Spacing.rowHeight).contentShape([.interaction, .accessibility], .rect)
                    }
                    .buttonStyle(.plain)
                    .animation(.snappy(duration: 0.2), value: on.wrappedValue)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(k == .lake ? tr("Water") : k.title).accessibilityValue(on.wrappedValue ? "1" : "0")
                    .accessibilityAddTraits(.isToggle)
                }
            }
            .padding(Spacing.margin).padding(.top, Spacing.x8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.medium, .large])
    }
    private var set: Set<String> { Set(hidden.split(separator: ",").map(String.init)) }
    private static func icon(_ k: Kind) -> String { switch k { case .peak: "mountain.2"; case .beach: "beach.umbrella"; case .lake: "water.waves"; case .trail: "figure.hiking"; case .park: "tree"; default: "binoculars" } }
}
