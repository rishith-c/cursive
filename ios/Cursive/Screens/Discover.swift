import MapKit
import SwiftData
import SwiftUI

/// Finds and holds what the screens show.
@MainActor @Observable final class Finder {
    let engine = GemFinder()
    var feed: [Gem] = []
    var lines: [String: String] = [:]
    var answer: Answer?
    var sentence = ""
    var followUp: FollowUp?
    var pending: Wish?
    var status: String?
    var busy = false
    /// The feed is being looked for; `status` says which step it is on.
    private(set) var loading = false
    /// The town you are in, for the header.
    var city: String?
    /// Today's gem: how open its sky is in the next daylight hours, and when.
    var todaySky: (chance: SkyCall.Chance, when: String)?

    func loadFeed(pro: Bool) async {
        guard feed.isEmpty, !loading else { return }
        loading = true; defer { loading = false }
        status = "Waiting for your location…"
        guard let here = await Here.now() else { status = "Location is off. Turn it on in Settings to find places near you."; return }
        status = "Finding places near you…"
        Task { if let r = MKReverseGeocodingRequest(location: here), let item = try? await r.mapItems.first { city = item.addressRepresentations?.cityName } }
        feed = await engine.find(around: here, radius: 10_000, kinds: [.view, .peak, .beach, .trail, .park], count: 8) { self.feed = $0 }
        status = feed.isEmpty ? "Nothing with a good photo was found within \(Gem.distance(10_000))." : nil
        if let first = feed.first, let hours = try? await Sky.live.hours(at: first.coordinate) { todaySky = Finder.best(hours) }
        await write(feed)
    }

    func ask(_ sentence: String, pro: Bool) async {
        self.sentence = sentence
        busy = true; defer { busy = false }
        answer = nil; followUp = nil
        let (wish, _) = await Wish.read(sentence)
        if let question = wish.followUp { pending = wish; followUp = question; return }
        await run(wish, pro: pro)
    }

    func reply(_ option: String, pro: Bool) async {
        guard var wish = pending else { return }
        busy = true; defer { busy = false }
        wish.answer(option); followUp = nil; pending = nil
        await run(wish, pro: pro)
    }

    /// The best open sky in the next 24 daylight hours, said as "today" or "tomorrow".
    static func best(_ hours: [SkyHour], now: Date = .now) -> (chance: SkyCall.Chance, when: String)? {
        let soon = hours.filter { $0.date > now && $0.date < now + 86_400 && $0.daylight }
        let rank = { (c: SkyCall.Chance) in c == .good ? 2 : c == .fair ? 1 : 0 }
        guard let h = soon.max(by: { rank(Sky.open($0)) < rank(Sky.open($1)) }) else { return nil }
        return (Sky.open(h), Calendar.current.isDateInToday(h.date) ? "today" : "tomorrow")
    }

    /// "None fit": look twice as far, up to what the plan allows. False when it is already as far as it can go.
    func widen(pro: Bool) async -> Bool {
        guard var wish = answer?.wish else { return false }
        let now = wish.reach(pro: pro)
        guard now < FreeTier.reach(pro: pro) else { return false }
        wish.driveMinutes = Int(now / 750) * 2
        busy = true; defer { busy = false }
        await run(wish, pro: pro)
        return true
    }

    private func run(_ wish: Wish, pro: Bool) async {
        guard let here = await Here.now() else { status = "Location is off. Turn it on in Settings to find places near you."; return }
        let a = await Asker.answer(wish, byModel: false, here: here, pro: pro, finder: engine)
        answer = a
        await write([a.pick].compactMap { $0 } + a.others)
    }

    private func write(_ gems: [Gem]) async {
        for gem in gems where lines[gem.id] == nil { lines[gem.id] = await Line.write(gem) }
    }
}

/// The places in the app. The bar shows three words; Map opens from Discover and belongs to it.
enum Tab: String, CaseIterable {
    case discover = "Discover", map = "Map", plans = "Plans", you = "You"
    static let bar: [Tab] = [.discover, .plans, .you]
}

/// A floating frosted bar of three words, no icons (Rishith's Discover A), 12 pt above the home indicator.
struct TabBar: View {
    @Binding var tab: Tab
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Tab.bar, id: \.self) { t in
                let on = t == tab || (t == .discover && tab == .map)
                Button { tab = t } label: {
                    Text(t.rawValue).font(Kit.inter(15, on ? 700 : 400)).foregroundStyle(on ? Kit.accent : Kit.muted)
                        .lineLimit(1).frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(Pressed())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, Spacing.x8)
        .background(.regularMaterial, in: .capsule)
        .background(Kit.paper.opacity(0.5), in: .capsule)
        .overlay(Capsule().strokeBorder(Kit.line, lineWidth: 0.5))
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, Spacing.x48).padding(.bottom, Spacing.x12)
        .sensoryFeedback(.selection, trigger: tab)
        .accessibilityIdentifier("tabBar")
    }
}

/// The app: one place per tab, each with its own stack.
struct Root: View {
    @State private var tab = Tab.discover
    @State private var finder = Finder()
    var body: some View {
        switch tab {
        case .discover: Discover(finder: finder, tab: $tab)
        case .map: GemMap(finder: finder, tab: $tab)
        case .plans: PlansHome(tab: $tab)
        case .you: YouHome(finder: finder, tab: $tab)
        }
    }
}

/// Screen 6, Discover: the ask, friends' rings, today's gem full width, then a feed with rhythm.
struct Discover: View {
    @Environment(Store.self) private var store
    var finder: Finder
    @Binding var tab: Tab
    @State private var text = ""
    @State private var paywall = false
    @State private var opened = Opened.today()
    @State private var open: Gem?
    @State private var asking = false
    @State private var filtering = false
    @AppStorage("hiddenKinds") private var hiddenKinds = ""
    @Namespace private var zoom

    private let examples = ["Above the clouds", "A peak for sunset", "Swimming hole", "Hidden beach", "Snowy trail", "Easy and pretty", "Somewhere nobody goes"]
    private var thursday: Bool {
        #if DEBUG
        if Dump.args.contains("-thursday") { return true }
        #endif
        return Calendar.current.component(.weekday, from: .now) == 5
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    VStack(alignment: .leading, spacing: 24) {
                        asks
                        if let news = Friends.news.first { friendsLine(news) }
                        if !finder.feed.isEmpty { tools }
                        feed
                        footer
                    }
                    .padding(.horizontal, Kit.margin)
                }
                .padding(.bottom, 24)
            }
            .ignoresSafeArea(edges: .top)
            .background(Kit.paper)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: Spacing.x24) { TabBar(tab: $tab) }
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $asking) { AskResults(finder: finder) }
            .navigationDestination(item: $open) { gem in
                PlaceView(gem: gem, line: finder.lines[gem.id], sky: nil, wish: Wish(), finder: finder)
                    .navigationTransition(.zoom(sourceID: gem.id, in: zoom))
            }
            .kitSheet(isPresented: $paywall) { Paywall(shot: finder.feed.first?.shot) }
            .sheet(isPresented: $filtering) { Filters(hidden: $hiddenKinds).presentationDetents([.medium]) }
            .task {
                #if DEBUG
                Dump.useFixtures()
                if let sentence = Dump.open {
                    // Unstructured, like a real tap: pushing the results ends this view's task.
                    text = sentence
                    Task { await finder.ask(sentence, pro: true) }
                    asking = true
                    return
                }
                // The paywall shot opens at once, without waiting for the feed.
                if Dump.screen == "pro" { paywall = true }
                #endif
                load()
            }
        }
    }

    /// Unstructured, so opening another tab while it loads does not stop it.
    private func load() { Task { await finder.loadFeed(pro: store.pro) } }

    private func submit() {
        let sentence = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sentence.isEmpty else { return }
        Task { await finder.ask(sentence, pro: store.pro); if finder.followUp == nil { asking = true } }
        if Wish.template(sentence).followUp == nil { asking = true }
    }

    /// The top of Discover: the photo of today's gem with the town and the ask on it, frosting into the page.
    private var header: some View {
        PhotoFrostFade(shot: finder.feed.first?.shot, height: Kit.frost)
            .frame(height: 260).frame(maxWidth: .infinity).clipped()
            .overlay { LinearGradient(stops: [.init(color: .black.opacity(0.3), location: 0), .init(color: .clear, location: 0.45)], startPoint: .top, endPoint: .bottom) }
            .overlay(alignment: .top) {
                VStack(alignment: .leading, spacing: Spacing.x16) {
                    HStack {
                        Color.clear.frame(width: 80, height: 1)
                        Spacer()
                        Label(finder.city ?? "Near you", systemImage: "location").font(Kit.inter(15, 600)).foregroundStyle(Kit.onPhoto)
                            .shadow(color: .black.opacity(0.3), radius: 6, y: 1)
                        Spacer()
                        Button { paywall = true } label: { Text(store.pro ? "Pro" : "Go Pro").font(Kit.inter(15, 600)).foregroundStyle(Kit.onPhoto).frame(height: 44) }
                            .buttonStyle(.plain).shadow(color: .black.opacity(0.3), radius: 6, y: 1)
                    }
                    KitField(text: $text, prompt: "What view do you want?") { submit() }
                }
                .padding(.horizontal, Kit.margin).padding(.top, Spacing.x64)
            }
            .padding(.bottom, -Spacing.x32)
    }

    /// The examples and any follow-up question, on the frosted foot of the header.
    private var asks: some View {
        VStack(alignment: .leading, spacing: Spacing.x12) {
            HRow {
                HStack(spacing: Spacing.x8) { ForEach(examples, id: \.self) { e in KitChip(text: e) { text = e; submit() } } }
            }
            if let q = finder.followUp {
                HStack(spacing: Spacing.x8) {
                    Text(q.text).font(Kit.inter(14, 600)).foregroundStyle(Kit.ink)
                    ForEach(q.options, id: \.self) { o in KitChip(text: o) { asking = true; Task { await finder.reply(o, pro: store.pro) } } }
                }
            }
        }
    }

    /// One line of friends' news with their faces stacked, and a quiet Join. Nothing when no friend has a plan.
    private func friendsLine(_ n: Friends.Plan) -> some View {
        HStack(spacing: Spacing.x12) {
            HStack(spacing: -Spacing.x8) {
                ForEach(n.names.prefix(3), id: \.self) { name in
                    Text(Person(id: name, name: name).initials).font(Kit.inter(13, 600)).foregroundStyle(Kit.ink)
                        .frame(width: 36, height: 36).background(Kit.paper, in: .circle)
                        .overlay(Circle().strokeBorder(Kit.line))
                }
            }
            .accessibilityHidden(true)
            Text(n.sentence).font(Kit.small).foregroundStyle(Kit.ink).lineLimit(2)
            Spacer(minLength: 0)
            KitButton(text: "Join", style: .quiet) { join(n) }
        }
    }

    private func join(_ n: Friends.Plan) {
        if let gem = finder.feed.first(where: { $0.name == n.place }) { open = gem }
    }

    /// Filters and Map, quiet words above the feed.
    private var tools: some View {
        HStack(spacing: Spacing.x24) {
            KitButton(text: "Filters", style: .quiet) { filtering = true }
            KitButton(text: "Map", style: .quiet) { tab = .map }
            Spacer()
        }
    }

    @ViewBuilder private var feed: some View {
        if finder.feed.isEmpty {
            if !finder.loading, let s = finder.status {
                VStack(alignment: .leading, spacing: 16) {
                    Text(s).font(Kit.body).foregroundStyle(Kit.muted)
                    if s.contains("Location") { KitButton(text: "Open Settings") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) } }
                    KitButton(text: "Try again", style: .quiet) { load() }
                }
            } else {
                // Loading: the shapes of the feed in the page's warm tone.
                RoundedRectangle(cornerRadius: Kit.radius).fill(Kit.warm).frame(height: 290)
                    .overlay(alignment: .bottomLeading) { Text(finder.status ?? "Finding places near you…").font(Kit.inter(15, 500)).foregroundStyle(Kit.muted).padding(Kit.margin) }
                HStack(spacing: 12) { ForEach(0..<2, id: \.self) { _ in RoundedRectangle(cornerRadius: Kit.radius).fill(Kit.warm).frame(height: 240) } }
            }
        } else {
            let shown = finder.feed.filter { !hiddenKinds.split(separator: ",").contains(Substring($0.kind.rawValue)) }
            let rest = Array(shown.dropFirst())
            VStack(alignment: .leading, spacing: Spacing.heading) {
                Text("Today's gem").font(Kit.heading()).foregroundStyle(Kit.ink)
                if let top = shown.first {
                    card(top, height: 290, subtitle: [top.id == finder.feed.first?.id ? finder.todaySky.map { "\($0.chance.rawValue.capitalized) sky \($0.when)" } : nil, top.distance].compactMap { $0 }.joined(separator: " · "))
                } else {
                    Text("Every kind is filtered out.").font(Kit.body).foregroundStyle(Kit.muted)
                }
            }
            if thursday { scout }
            ForEach(Array(stride(from: 0, to: rest.count, by: 6)), id: \.self) { i in
                if i < rest.count { card(rest[i], height: 360) }
                if i + 2 < rest.count { HStack(spacing: 12) { card(rest[i + 1], height: 250, small: true); card(rest[i + 2], height: 250, small: true) } }
                if i + 3 < rest.count {
                    HRow {
                        HStack(spacing: 12) { ForEach(rest[(i + 3)..<min(rest.count, i + 6)]) { card($0, height: 200, small: true).frame(width: 170) } }
                    }
                }
            }
        }
    }

    /// Thursdays: Scout, three plans for the weekend. Pro.
    private var scout: some View {
        Button {
            if store.pro { text = "Something for the weekend"; submit() } else { paywall = true }
        } label: {
            HStack(spacing: 16) {
                HStack(spacing: -Spacing.x16) { ForEach(finder.feed.prefix(3)) { Photo(shot: $0.shot).frame(width: 46, height: 46).clipShape(.circle).overlay(Circle().strokeBorder(Kit.paper, lineWidth: 2)) } }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Scout: three plans for the weekend").font(Kit.inter(16, 600)).foregroundStyle(Kit.ink)
                    Text(store.pro ? "Picked from the forecast" : "Comes with Pro").font(Kit.small).foregroundStyle(Kit.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").font(Kit.small).foregroundStyle(Kit.muted)
            }
            .padding(16).background(Kit.surface, in: .rect(cornerRadius: Kit.radiusSmall)).overlay(RoundedRectangle(cornerRadius: Kit.radiusSmall).strokeBorder(Kit.line))
        }
        .buttonStyle(Pressed())
    }

    private func card(_ gem: Gem, height: CGFloat, small: Bool = false, subtitle: String? = nil) -> some View {
        let allowed = FreeTier.canOpen(gem.id, pro: store.pro, openedToday: opened)
        return Button {
            if allowed { Opened.add(gem.id); opened = Opened.today(); open = gem } else { paywall = true }
        } label: {
            KitCard(shot: gem.shot, title: gem.name, subtitle: subtitle ?? (small ? gem.distance : [gem.kind.noun.capitalized, gem.distance, gem.height].compactMap { $0 }.joined(separator: " · ")),
                    height: height, titleSize: small ? 20 : 30) {
                if !allowed { Label("Pro", systemImage: "lock.fill").font(Kit.inter(13, 600)).foregroundStyle(Kit.onPhoto)
                    .padding(.horizontal, 12).padding(.vertical, 4).background(.ultraThinMaterial, in: .capsule) }
            }
        }
        .buttonStyle(Pressed())
        .matchedTransitionSource(id: gem.id, in: zoom)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !store.pro { Text("\(max(0, FreeTier.gemsPerDay - opened.count)) of \(FreeTier.gemsPerDay) free places left today") }
            if finder.feed.contains(where: \.candidate.osm) { Text("Places: Apple Maps and \(OSM.credit)") }
            if finder.feed.contains(where: { $0.shot?.source == .commons }) { Text("Photos: Wikimedia Commons; each photo is credited on its page.") }
        }
        .font(Kit.tiny).foregroundStyle(Kit.muted)
    }
}

/// Which kinds of place the feed shows: one real switch each.
struct Filters: View {
    @Binding var hidden: String
    private let kinds: [Kind] = [.view, .peak, .beach, .trail, .park]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Show").font(Kit.heading()).foregroundStyle(Kit.ink).padding(.bottom, Spacing.heading)
            ForEach(kinds, id: \.self) { k in
                Toggle(k.noun.capitalized, isOn: Binding(get: { !set.contains(k.rawValue) }, set: { on in
                    var s = set; if on { s.remove(k.rawValue) } else { s.insert(k.rawValue) }
                    hidden = s.sorted().joined(separator: ",")
                }))
                .font(Kit.body).foregroundStyle(Kit.ink).tint(Kit.accent).frame(minHeight: Spacing.rowHeight)
            }
        }
        .padding(Spacing.margin)
    }
    private var set: Set<String> { Set(hidden.split(separator: ",").map(String.init)) }
}
