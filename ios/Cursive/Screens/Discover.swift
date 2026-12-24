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
                KitButton(text: "Use my location", style: .quiet, busy: busy) {
                    Task { busy = true; await finder.useLocation(); busy = false; allowed = Here.manager.authorizationStatus }
                }
            case .denied:
                // Short enough to stay whole on two lines at the largest text.
                KitButton(text: "Turn on location", style: .quiet) {
                    UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
                }
                .accessibilityHint("Opens Cursive's page in Settings")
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
    var feed: [Gem] = []
    /// The best places near you that have no photograph of their own.
    var more: [Gem] = []
    var answer: Answer?
    var sentence = ""
    var followUp: FollowUp?
    var pending: Wish?
    var status: String?
    var busy = false
    /// The town you are in, for the header.
    var city: String?
    /// Discover's own sky photo, never one of the cards' photos.
    var header: Shot?
    /// Today's gem: how open its sky is in the next daylight hours, and when.
    var todaySky: (chance: SkyCall.Chance, when: String)?
    /// The peaks within reach, from the database (not only the feed's cards), and the ground here: what the wishes
    /// offered are judged on (coordinator, 2026-12-21: SF did not offer above the clouds; Dallas offered a peak for an
    /// 830 ft knob).
    var peaks: [Gem] = []
    var ground: Double?

    func land(_ here: CLLocation) async {
        async let rows = try? PlacesAPI.live.search(.init(near_lat: here.coordinate.latitude, near_lon: here.coordinate.longitude,
                                                          radius_km: Wish.farthest / 1_000, kinds: ["peak", "volcano"], lim: 30))
        async let grid = try? Relief.grid(around: here.coordinate, cells: 48)
        peaks = (await rows ?? []).map(Feed.gem)
        ground = (await grid).map { Double($0.low) }
    }

    /// True while an answer's rows are shown and their pictures, towns and sky are still coming.
    var filling = false
    /// The phone's place is not known and none was before: the screen asks for a town, its field ready.
    var needTown = false
    static let townLine = "Where are you? Type a town to see places near it."
    /// A typed town with no connection: not "not found", which it may well be.
    static let noConnection = "There is no connection, so the town cannot be looked up."

    /// A typed town in place of the phone's: kept, then the feed (and the ask waiting, if any) for it.
    func choose(_ town: String) async {
        guard let (_, name) = await Here.choose(town) else {
            status = await Here.online() ? "\(town) was not found. Try another town." : Finder.noConnection
            return
        }
        city = name; needTown = false; status = nil; fresh = false
        if !sentence.isEmpty, answer == nil { await ask(sentence) }
        await loadFeed()
    }

    /// "Use my location" from the town line: iOS asks now, on this tap, then the ask waiting (if any) and the feed.
    func useLocation() async {
        Here.explained = true
        status = nil; fresh = false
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

    func loadFeed() async {
        guard !fresh, !loading else { return }
        loading = true; defer { loading = false }
        status = nil
        let t0 = Date.now
        func mark(_ s: String) { Finder.log.debug("feed \(s, privacy: .public) \(Date.now.timeIntervalSince(t0), format: .fixed(precision: 2)) s") }
        guard let here = await Here.now() else { needTown = true; status = Finder.townLine; return }
        needTown = false
        Task { if let r = MKReverseGeocodingRequest(location: here), let item = try? await r.mapItems.first { city = item.addressRepresentations?.cityName } }
        let found: Feed.Found
        mark("here")
        do { found = try await Feed.find(here, api: PlacesAPI.live) }
        catch {
            // With a saved feed nothing is said; on a first start, one sentence and Try again.
            if feed.isEmpty { status = error as? PlacesError == .offline ? "You are offline. Places show here once you are connected." : "Places could not be reached just now." }
            return
        }
        fresh = true
        if let saved, Feed.sameTown(saved, here) {
            feed = Feed.merge(shown: feed, fresh: found.cards); more = Feed.merge(shown: more, fresh: found.rows)
        } else { feed = found.cards; more = found.rows }
        status = feed.isEmpty ? "No places are known near here yet." : nil
        mark("cards \(feed.count)")
        Task { await land(here) }
        let place = Feed.Saved(cards: feed, rows: more, city: city, lat: here.coordinate.latitude, lon: here.coordinate.longitude)
        Feed.save(place)
        await photos { [self] in
            mark("first photo")
            // Saved as soon as the first card has its photo, so the next start draws it from the first frame.
            Feed.save(.init(cards: feed, rows: more, city: city, lat: place.lat, lon: place.lon))
        }
        mark("photos")
        // Today's gem speaks of its sky only when it is good soon (coordinator, a97094c: "Poor sky tomorrow" led). The
        // card on screen does not move; a later card with a good sky leads from the next start.
        var order = feed
        for (i, g) in feed.prefix(4).enumerated() {
            guard let hours = try? await Sky.live.hours(at: g.coordinate), let b = Finder.best(hours), b.chance == .good else { continue }
            if i == 0 { todaySky = b } else if Feed.wide.contains(g.kind), !Picks.ids(near: here).contains(feed[0].id) { order.insert(order.remove(at: i), at: 0) }
            break
        }
        Feed.save(.init(cards: order, rows: more, city: city, lat: here.coordinate.latitude, lon: here.coordinate.longitude))
        saved = Feed.load()
        await areas()
        // A far place says its drive, measured once.
        for i in feed.indices where feed[i].far && feed[i].drive == nil {
            let id = feed[i].id, drive = await Planner.travel(to: feed[i], from: here).driveSeconds
            if let j = feed.firstIndex(where: { $0.id == id }) { feed[j].drive = drive }
        }
    }

    /// Every card's tiny photo first (A25), then the first card's sharp one, then the others side by side; a card
    /// without a photo, or whose photo never comes, shows its land.
    private func photos(first: () -> Void = {}) async {
        let scale = UITraitCollection.current.displayScale
        func put(_ id: String, _ shot: Shot?) { if let shot, let j = feed.firstIndex(where: { $0.id == id }) { feed[j].shot = shot } }
        let pictured = feed.filter { $0.candidate.photoFile != nil }.map(\.candidate)
        // Land stands in for a photo that did not come; the photo is asked for again at the next start.
        func bare(_ s: Shot?) -> Bool { s == nil || s?.source == .terrain }
        await withTaskGroup(of: (String, Shot?).self) { g in
            for c in pictured where bare(feed.first { $0.id == c.id }?.shot) { g.addTask { (c.id, await Photos.fetchTiny(c)) } }
            for await (id, s) in g { put(id, s) }
        }
        func sharp(_ i: Int) async {
            guard i < feed.count, feed[i].shot?.waiting ?? true || (feed[i].candidate.photoFile != nil && bare(feed[i].shot)) else { return }
            let gem = feed[i]
            var shot = gem.candidate.photoFile != nil ? await Photos.fetch(gem.candidate, width: Photos.width(for: i == 0 ? 393 : 200, scale: scale)) : nil
            // The photo did not come: the land, sharp, rather than a small copy left blurred.
            if shot == nil, gem.shot?.waiting ?? true { shot = await engine.shot(for: gem.candidate) }
            put(gem.id, shot)
        }
        await sharp(0)
        first()
        await withTaskGroup(of: Void.self) { g in for i in feed.indices.dropFirst() where feed[i].candidate.photoFile != nil { g.addTask { await sharp(i) } } }
        for i in feed.indices where feed[i].candidate.photoFile == nil { await sharp(i) }
    }

    /// The town each place is in, from Apple Maps, once the cards are up.
    private func areas() async {
        for i in feed.indices + more.indices.map({ $0 + 10_000 }) {
            let gem = i < 10_000 ? feed[i] : more[i - 10_000]
            guard gem.area == nil, let r = MKReverseGeocodingRequest(location: CLLocation(latitude: gem.candidate.latitude, longitude: gem.candidate.longitude)),
                  let item = try? await r.mapItems.first else { continue }
            let area = item.addressRepresentations?.cityWithContext ?? item.addressRepresentations?.regionName
            if i < 10_000, i < feed.count, feed[i].id == gem.id { feed[i].area = area }
            else if i >= 10_000, i - 10_000 < more.count, more[i - 10_000].id == gem.id { more[i - 10_000].area = area }
        }
    }

    /// Try again, after a first start that could not reach places.
    func retry() async { fresh = false; await loadFeed() }

    func ask(_ sentence: String) async {
        self.sentence = sentence
        busy = true; defer { busy = false }
        answer = nil; followUp = nil
        let t0 = Date.now
        let (wish, _) = await Wish.read(sentence)
        Finder.log.debug("ask read \(Date.now.timeIntervalSince(t0), format: .fixed(precision: 2)) s")
        if let question = wish.followUp { pending = wish; followUp = question; return }
        await run(wish)
    }

    func reply(_ option: String) async {
        guard var wish = pending else { return }
        busy = true; defer { busy = false }
        wish.answer(option); followUp = nil; pending = nil
        await run(wish)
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
        guard now < Wish.farthest else { return false }
        wish.driveMinutes = Int(now / 750) * 2
        busy = true; defer { busy = false }
        await run(wish)
        return true
    }

    private func run(_ wish: Wish) async {
        guard let here = await Here.now() else { needTown = true; status = Finder.townLine; return }
        // The rows first (busy ends with them), then their pictures and towns, then the sky, each in place.
        let t0 = Date.now
        func mark(_ s: String) { Finder.log.debug("ask \(s, privacy: .public) \(Date.now.timeIntervalSince(t0), format: .fixed(precision: 2)) s") }
        let shown = await Asker.rows(wish, byModel: false, here: here, finder: engine)
        answer = shown; busy = false; filling = true
        defer { filling = false }
        mark("rows \(shown.gems.count)")
        let dressed = await engine.dress(shown.gems)
        mark("dressed")
        guard answer?.wish == wish, answer?.pick?.id == shown.pick?.id else { return }
        answer?.dress(dressed)
        guard var a = answer else { return }
        await Asker.sky(&a, here: here, source: Sky.live)
        if answer?.pick?.id == a.pick?.id { answer?.sky = a.sky; answer?.notes = a.notes }
        mark("sky")
    }
}

/// The app: one place per tab, each with its own stack.
struct Root: View {
    @State private var tab = Tab.discover
    @State private var finder = Finder()
    /// Bumped by `goHome`, so the tab's stack starts again at its root.
    @State private var fresh = 0
    /// A fresh install starts with the first run (A23), never shown again once finished or skipped.
    @State private var firstRun = FirstRunGate.now
    @Environment(Tracker.self) private var tracker
    @Environment(Social.self) private var social
    var body: some View {
        Group {
            if firstRun { FirstRun(finder: finder) { firstRun = false } }
            // Never in the way of an outing being recorded, or one that waits to be saved.
            else if Gate.needed, !social.signedIn, tracker.live == nil, tracker.unfinished == nil { Door().transition(.opacity) }
            else { app }
        }
            .animation(.easeInOut(duration: 0.35), value: social.signedIn)
            // An invitation's link; during the first run it waits for the end of it.
            .onOpenURL { url in if url.host() == "join", let code = Social.code(in: url.path()) { social.code = code } }
    }
    private var app: some View {
        Group {
            switch tab {
            case .discover: Discover(finder: finder, tab: $tab)
            case .map: GemMap(finder: finder, tab: $tab)
            case .plans: PlansHome(finder: finder, tab: $tab)
            case .you: YouHome(finder: finder, tab: $tab)
            }
        }
        .id(fresh)
        .modifier(KeepsRecording())
        .environment(\.goHome) { t in tab = t; fresh += 1 }
        .sheet(item: Binding { social.code.map { Invited(id: $0) } } set: { social.code = $0?.id }) { i in
            JoinSheet(text: i.id).presentationBackground(Kit.paper).presentationDragIndicator(.visible).presentationCornerRadius(Kit.radius + 10)
        }
        .onChange(of: social.tapped, initial: true) { if social.tapped != nil { tab = .plans; fresh += 1 } }
    }
}

private struct Invited: Identifiable { var id: String }

extension EnvironmentValues {
    /// Leaves whatever is open for a tab's root (audit 13: Done after an outing).
    @Entry var goHome: (Tab) -> Void = { _ in }
}

/// Screen 6, Discover: the ask, friends' rings, today's gem full width, then a feed with rhythm.
struct Discover: View {
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still
    var finder: Finder
    @Binding var tab: Tab
    /// A25 option 2: with no place yet, the ask large in the middle; it moves up into its place when the first card comes,
    /// but never under a finger that is typing.
    @State private var settled = false
    @Environment(Social.self) private var social
    @Namespace private var askSpace
    private var centered: Bool { !settled && finder.feed.isEmpty }
    @State private var text = ""
    @State private var paywall = false
    /// The photo the paywall opened with: it does not change under it when the feed comes.
    @State private var paywallShot: Shot?
    @State private var open: Gem?
    @State private var asking = false
    @State private var filtering = false
    @State private var mornings = false
    /// The town line and the top of the examples, in the header.
    @State private var town = CGRect(x: 24, y: 63, width: 200, height: 44)
    @State private var asksTop: CGFloat = 207
    @State private var headHeight: CGFloat = 267
    @State private var scrolled: CGFloat = 0
    /// The status bar's height and the screen's, live: the header starts below the one, and Today's gem fits the other.
    @State private var topInset: CGFloat = 47
    @State private var screen: CGFloat = 874
    @AppStorage("hiddenKinds") private var hiddenKinds = ""
    @Namespace private var zoom

    private var examples: [String] { Finder.wishes(finder.feed + finder.more + finder.peaks, ground: finder.ground) }

    var body: some View {
        NavigationStack {
            ScrollView {
                if centered { intro } else {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        header.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { asksTop = $0 }
                        asks.padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x16)
                    }
                    .fadesUnderBar()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headHeight = $0 }
                    .coordinateSpace(.named("top"))
                    VStack(alignment: .leading, spacing: Spacing.x16) {
                        if let asked = social.invitations.first {
                            friendsLine([asked.host?.name ?? "A friend"], "\(asked.host?.name.split(separator: " ").first.map(String.init) ?? "A friend") asked you to \(asked.details.placeName), \(asked.details.moment.formatted(.dateTime.weekday(.wide)))", "Answer") { social.code = asked.invite_code }.fadesUnderBar()
                        } else if let news = Friends.news.first { friendsLine(news.names, news.sentence, "Join") { join(news) }.fadesUnderBar() }
                        feed
                        footer.fadesUnderBar()
                    }
                    .padding(.horizontal, Kit.margin)
                }
                .padding(.bottom, 24)
                .transition(.opacity)
                }
            }
            .ignoresSafeArea(edges: .top)
            .onChange(of: finder.feed.isEmpty, initial: true) { settle() }
            .onChange(of: text) { settle() }
            // A place known (the town found, or the phone's): the field is for wishes again.
            .onChange(of: finder.needTown) { _, need in if !need { text = "" } }
            .onGeometryChange(for: CGSize.self) { CGSize(width: $0.safeAreaInsets.top, height: $0.frame(in: .global).maxY + $0.safeAreaInsets.bottom) } action: {
                topInset = $0.width; screen = $0.height
            }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { scrolled = $1 }
            .fadesUnderClock()
            // The hour's own photo (docs/gems.md) behind the town, frosted from the examples on; paper without one. It
            // moves with the page, outside its fade under the clock, so it reaches the top of the screen.
            .background(alignment: .top) {
                if let sky = finder.header {
                    HeaderPhoto(shot: sky, textTop: asksTop - HeaderMath.lead, line: town).frame(height: headHeight).offset(y: -scrolled).ignoresSafeArea()
                }
            }
            .background(Kit.paper)
            .task {
                #if DEBUG
                if Dump.args.contains("-noheader") { return }
                if Dump.args.contains("-header") { finder.header = await finder.engine.header() ?? SkyPhotos.aboveCloud; return }
                #endif
            }
            .scrollDismissesKeyboard(.interactively)
            .floatingBar(fade: Spacing.x32) { TabBar(tab: $tab) }
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $asking) { AskResults(finder: finder) }
            .navigationDestination(isPresented: $mornings) { BestMorningsPage(finder: finder) }
            .navigationDestination(item: $open) { gem in
                PlaceView(gem: gem, sky: nil, wish: Wish(), finder: finder)
                    .navigationTransition(.zoom(sourceID: gem.id, in: zoom))
            }
            .kitSheet(isPresented: $paywall) { Paywall(shot: paywallShot) }
            .kitSheet(isPresented: $filtering) { Filters(hidden: $hiddenKinds) }
            .task {
                #if DEBUG
                Dump.useFixtures()
                if let sentence = Dump.open {
                    // Unstructured, like a real tap: pushing the results ends this view's task.
                    text = sentence
                    Task { await finder.ask(sentence) }
                    asking = true
                    return
                }
                // The paywall shot opens at once, without waiting for the feed.
                if Dump.screen == "pro" { paywallShot = finder.feed.first?.shot; paywall = true }
                #endif
                // Unstructured, so opening another tab while it loads does not stop it.
                Task { await finder.loadFeed() }
            }
        }
    }

    private func settle() {
        guard !settled, !finder.feed.isEmpty, text.isEmpty else { return }
        withAnimation(still ? .easeOut(duration: 0.3) : .spring(duration: 0.5, bounce: 0)) { settled = true }
    }

    /// No place yet: "What do you want to see?" and the ask, large and centred (A25 option 2). A problem is said under it.
    private var intro: some View {
        VStack(spacing: Spacing.x24) {
            Text("What do you want to see?").kitTitle(34).foregroundStyle(Kit.ink).multilineTextAlignment(.center)
            if finder.needTown {
                // Asking for a town: its line and the way back above the field, so with the keyboard up the field is
                // the lowest thing and nothing sits under the tab bar. No examples: they are wishes, not towns.
                if let s = finder.status {
                    Text(s).kitType(.text).foregroundStyle(Kit.ink).multilineTextAlignment(.center).accessibilityIdentifier("townLine")
                    if s == Finder.noConnection { KitButton(text: "Try again", style: .quiet) { submit() } }
                }
                LocationWayBack(finder: finder)
            }
            // The keyboard comes up by itself only once iOS has answered: after Skip, Use my location is as near.
            KitField(text: $text, prompt: finder.needTown ? "Your town" : "Ask for a view",
                     ready: finder.needTown && Here.manager.authorizationStatus != .notDetermined) { submit() }.matched("ask", still ? nil : askSpace)
            if !finder.needTown {
                VStack(spacing: 0) { ForEach(examples.prefix(2), id: \.self) { e in KitChip(text: e, plain: true) { text = e; submit() } } }
            }
            if let s = finder.status, !finder.needTown {
                Text(s).kitType(.text).foregroundStyle(Kit.muted).multilineTextAlignment(.center)
                if s.contains("Location") { KitButton(text: "Open Settings", style: .quiet) { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) } }
                else if !finder.fresh { KitButton(text: "Try again", style: .quiet) { Task { await finder.retry() } } }
            }
        }
        .padding(.horizontal, Kit.margin)
        .frame(maxWidth: .infinity, minHeight: screen - 160)
        .transition(.opacity)
    }

    private func submit() {
        let sentence = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sentence.isEmpty else { return }
        // The town stays in the field until a place is known, so Try again (or a fix to it) needs no retyping.
        if finder.needTown { Task { await finder.choose(sentence) }; return }
        Task { await finder.ask(sentence); if finder.followUp == nil { asking = true } }
        if Wish.template(sentence).followUp == nil { asking = true }
    }

    /// The top of Discover: the town and the ask on a calm sky of its own, frosting into the page.
    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.x16) {
            Label(finder.city ?? "Near you", systemImage: "location").font(Kit.inter(15, 600)).foregroundStyle(Kit.ink).frame(minHeight: 44)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("top")) } action: { town = $0 }
                .accessibilityIdentifier("town")
            KitField(text: $text, prompt: finder.needTown ? "Your town" : "What do you want to see?", ready: finder.needTown) { submit() }.matched("ask", still ? nil : askSpace)
        }
        .padding(.horizontal, Kit.margin).padding(.top, topInset + Spacing.x16).padding(.bottom, Spacing.x24)
    }

    /// The examples and any follow-up question, on the frosted foot of the header.
    private var asks: some View {
        VStack(alignment: .leading, spacing: Spacing.x12) {
            // As many whole examples as fit, spread to both edges: no word is ever cut or faded (coordinator, a97094c).
            ViewThatFits(in: .horizontal) {
                ForEach([4, 3, 2, 1], id: \.self) { n in
                    HStack(spacing: Spacing.x16) {
                        ForEach(Array(examples.prefix(n).enumerated()), id: \.offset) { i, e in
                            if i > 0 { Spacer(minLength: 0) }
                            KitChip(text: e, plain: true) { text = e; submit() }.fixedSize()
                        }
                    }
                }
                // At the largest sizes even one example can be wider than the page: then it wraps, by the word, instead
                // of widening the whole page past the screen (every card and row sat 10 pt off the margin at AX5).
                if let e = examples.first { KitChip(text: e, plain: true) { text = e; submit() }.fixedSize(horizontal: false, vertical: true) }
            }
            if let q = finder.followUp {
                HStack(spacing: Spacing.x8) {
                    Text(q.text).font(Kit.inter(14, 600)).foregroundStyle(Kit.ink)
                    ForEach(q.options, id: \.self) { o in KitChip(text: o) { asking = true; Task { await finder.reply(o) } } }
                }
            }
        }
    }

    /// One line of friends' news with their faces stacked, and a quiet Join. Nothing when no friend has a plan.
    private func friendsLine(_ names: [String], _ sentence: String, _ word: String, action: @escaping () -> Void) -> some View {
        // Faces, sentence and Join stacked at the accessibility sizes, where the sentence broke by the letter beside them.
        (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x12)) : AnyLayout(HStackLayout(spacing: Spacing.x12))) {
            HStack(spacing: -Spacing.x8) {
                ForEach(names.prefix(3), id: \.self) { name in
                    Text(Person(id: name, name: name).initials).font(Kit.inter(13, 600)).foregroundStyle(Kit.ink)
                        .lineLimit(1).minimumScaleFactor(0.4).padding(Spacing.x4)
                        .frame(width: 36, height: 36).background(Kit.paper, in: .circle)
                        .overlay(Circle().strokeBorder(Kit.line))
                }
            }
            .accessibilityHidden(true)
            Text(sentence).font(Kit.inter(15, 500)).foregroundStyle(Kit.ink).lineLimit(type.isAccessibilitySize ? nil : 2)
            Spacer(minLength: 0)
            KitButton(text: word, style: .quiet, action: action)
        }
    }

    /// Opens the place of the friends' plan: the card's own gem when it is in the feed, else the place itself.
    private func join(_ n: Friends.Plan) {
        if let gem = finder.feed.first(where: { $0.name == n.place }) { open = gem; return }
        let id = "friends-\(n.place)@\(n.latitude),\(n.longitude)"
        Task {
            let metres = await Here.now()?.distance(from: CLLocation(latitude: n.latitude, longitude: n.longitude)) ?? 0
            open = Gem(candidate: Candidate(id: id, name: n.place, kind: n.kind, metres: metres, latitude: n.latitude, longitude: n.longitude))
        }
    }

    /// Map and Filters, quiet words at the end of the "Today's gem" row.
    private var tools: some View {
        HStack(spacing: Spacing.x16) {
            KitButton(text: "Map", style: .quiet) { tab = .map }
            KitButton(text: Filters.word(hiddenKinds), style: .quiet) { filtering = true }
        }
        .fixedSize()
    }

    /// The cards Discover shows: each leads with a photograph (a relief belongs to the place page and the ticket),
    /// and no photo twice on the screen.
    private var shown: [Gem] {
        var seen: Set<String> = finder.header.map { [$0.page?.absoluteString ?? $0.file] } ?? []
        return finder.feed.filter { g in
            guard !hiddenKinds.split(separator: ",").contains(Substring(g.kind.rawValue)) else { return false }
            guard let s = g.shot else { return true }
            return seen.insert(s.page?.absoluteString ?? s.file).inserted
        }
    }

    @ViewBuilder private var feed: some View {
        if finder.feed.isEmpty {
            if let s = finder.status { Text(s).kitType(.text).foregroundStyle(Kit.muted) }
        } else {
            let shown = self.shown
            let rest = Array(shown.dropFirst())
            VStack(alignment: .leading, spacing: Spacing.x4) {
                // Map and Filters go under the heading at the accessibility sizes, so it never breaks by the letter.
                (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))) {
                    Text("Today's gem").kitType(.heading).foregroundStyle(Kit.ink)
                    Spacer(minLength: Spacing.x16)
                    tools
                }
                .fadesUnderBar()
                Button { mornings = true } label: {
                    HStack(spacing: Spacing.x8) {
                        Text("Best mornings, next 10 days").kitType(.secondary, 550)
                        Image(systemName: "chevron.right").font(Kit.inter(13, 500)).accessibilityHidden(true)
                    }
                    // At the top of its touch box, so the space above and below the words is about the same.
                    .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).frame(minHeight: 44, alignment: .top)
                }
                .buttonStyle(Pressed())
                .padding(.bottom, type.isAccessibilitySize ? Spacing.x12 : 0)
                .fadesUnderBar()
                if let top = shown.first {
                    // Whole above the word bar at rest: about 515 pt of header, heading and bar on every phone.
                    // Under the facts, the one thing known about it now: its sky, when there is a forecast.
                    let sky = top.id == finder.feed.first?.id ? finder.todaySky.map { "\($0.chance.rawValue.capitalized) sky \($0.when)" } : nil
                    card(top, height: min(360, max(280, screen - 551)), titleSize: 26, subtitle: [Line.facts(top), sky].compactMap { $0 }.joined(separator: "\n"))
                } else {
                    Text("Every kind is filtered out.").kitType(.text).foregroundStyle(Kit.muted)
                }
            }
            ForEach(Array(stride(from: 0, to: rest.count, by: 6)), id: \.self) { i in
                if i < rest.count { card(rest[i], height: 360) }
                if i + 2 < rest.count {
                    // One a row at the largest sizes, so a long name is never cut ("Memoria...").
                    (type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))) {
                        card(rest[i + 1], height: 250, small: true); card(rest[i + 2], height: 250, small: true)
                    }
                }
                if i + 3 < rest.count {
                    let tiles = rest[(i + 3)..<min(rest.count, i + 6)]
                    // Three scroll sideways; one or two share the page's width.
                    if type.isAccessibilitySize {
                        VStack(spacing: 12) { ForEach(tiles) { card($0, height: 250, small: true) } }
                    } else if tiles.count == 3 {
                        HRow { HStack(spacing: 12) { ForEach(tiles) { card($0, height: 200, small: true).frame(width: 170) } } }
                    } else {
                        HStack(spacing: 12) { ForEach(tiles) { card($0, height: 200, small: true) } }
                    }
                }
            }
            if !more.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.x16) {
                    Text("More nearby").kitType(.heading).foregroundStyle(Kit.ink).padding(.top, Spacing.x16)
                    ForEach(more) { g in GemRow(gem: g) { open = g }.accessibilityIdentifier("moreRow") }
                }
                .fadesUnderBar()
            }
        }
    }

    /// The best places near here without a photograph of their own, as plain rows.
    private var more: [Gem] { finder.more.filter { !hiddenKinds.split(separator: ",").contains(Substring($0.kind.rawValue)) } }

    private func card(_ gem: Gem, height: CGFloat, small: Bool = false, titleSize: CGFloat? = nil, subtitle: String? = nil) -> some View {
        Button { open = gem } label: {
            KitCard(shot: gem.shot, title: gem.name, subtitle: subtitle ?? (small ? gem.reach : Line.facts(gem)),
                    height: height, titleSize: titleSize ?? (small ? 20 : 28))
        }
        .buttonStyle(Pressed())
        .matchedTransitionSource(id: gem.id, in: zoom)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            if finder.feed.contains(where: \.candidate.osm) { Text("Places: \(PlacesAPI.credit), Wikidata") }
            if finder.feed.contains(where: { $0.shot?.source == .commons }) { Text("Photos: Wikimedia Commons; each photo is credited on its page.") }
            if let sky = finder.header?.shortCredit { Text("Sky: " + sky) }
        }
        .kitType(.fine).foregroundStyle(Kit.muted)
    }
}

/// Which kinds of place the feed shows: one real switch each.
struct Filters: View {
    @Binding var hidden: String
    private let kinds: [Kind] = [.view, .peak, .beach, .trail, .park]
    /// "Filters", with how many kinds are off (audit 29).
    static func word(_ hidden: String) -> String { hidden.isEmpty ? "Filters" : "Filters \(hidden.split(separator: ",").count)" }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Show").kitType(.heading).foregroundStyle(Kit.ink).padding(.bottom, Spacing.heading)
                ForEach(kinds, id: \.self) { k in
                    let on = Binding(get: { !set.contains(k.rawValue) }, set: { on in
                        var s = set; if on { s.remove(k.rawValue) } else { s.insert(k.rawValue) }
                        hidden = s.sorted().joined(separator: ",")
                    })
                    // The whole 56 pt row is the target and the one element VoiceOver and tests see (audit 32): a button
                    // drawing the switch, since a system Toggle reports its 27 pt switch as a second, smaller target.
                    Button { on.wrappedValue.toggle() } label: {
                        HStack {
                            Text(k.noun.capitalized).kitType(.text).foregroundStyle(Kit.ink)
                            Spacer()
                            Capsule().fill(on.wrappedValue ? Kit.ink : Color(uiColor: .systemGray5)).frame(width: 51, height: 31)
                                .overlay(alignment: on.wrappedValue ? .trailing : .leading) {
                                    Circle().fill(.white).shadow(color: .black.opacity(0.15), radius: 2, y: 1).frame(width: 27, height: 27).frame(width: 31, height: 31)
                                }
                        }
                        .frame(minHeight: Spacing.rowHeight).contentShape([.interaction, .accessibility], .rect)
                    }
                    .buttonStyle(.plain)
                    .animation(.snappy(duration: 0.2), value: on.wrappedValue)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(k.noun.capitalized).accessibilityValue(on.wrappedValue ? "1" : "0")
                    .accessibilityAddTraits(.isToggle)
                }
            }
            .padding(Spacing.margin).padding(.top, Spacing.x8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.medium, .large])
    }
    private var set: Set<String> { Set(hidden.split(separator: ",").map(String.init)) }
}
