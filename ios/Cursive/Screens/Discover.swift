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
    /// The town you are in, for the header.
    var city: String?
    /// Discover's own sky photo, never one of the cards' photos.
    var header: Shot?
    /// Today's gem: how open its sky is in the next daylight hours, and when.
    var todaySky: (chance: SkyCall.Chance, when: String)?

    func loadFeed(pro: Bool) async {
        guard feed.isEmpty else { return }
        status = "Finding places near you…"
        guard let here = await Here.now() else { status = "Location is off. Turn it on in Settings to find places near you."; return }
        if let r = MKReverseGeocodingRequest(location: here), let item = try? await r.mapItems.first { city = item.addressRepresentations?.cityName }
        feed = await engine.find(around: here, radius: 10_000, kinds: [.view, .peak, .beach, .trail, .park], count: 8)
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
                    // The words grow with the text size up to 22 pt, all three alike (Kit's fonts ignore the
                    // dynamicTypeSize cap below, so the cap is in the font itself).
                    Text(t.rawValue).font(Font(UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: Kit.uiFont("Inter", 15, on ? 700 : 400), maximumPointSize: 22)))
                        .foregroundStyle(Kit.accent)
                        .lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(Pressed())
                // As the system tab bar: a long press shows the word large.
                .accessibilityShowsLargeContentViewer()
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, Spacing.x8)
        // White frosted, floating over the paper on a soft shadow, no outline (buttons.css nav).
        .background(Kit.paper.opacity(0.7), in: .capsule)
        .background(.regularMaterial, in: .capsule)
        .shadow(color: Kit.ink.opacity(0.08), radius: 8, y: 2)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x12)
        .sensoryFeedback(.selection, trigger: tab)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tabBar")
    }
}

/// The app: one place per tab, each with its own stack.
struct Root: View {
    @State private var tab = Tab.discover
    @State private var finder = Finder()
    /// Bumped by `goHome`, so the tab's stack starts again at its root.
    @State private var fresh = 0
    var body: some View {
        Group {
            switch tab {
            case .discover: Discover(finder: finder, tab: $tab)
            case .map: GemMap(finder: finder, tab: $tab)
            case .plans: PlansHome(finder: finder, tab: $tab)
            case .you: YouHome(finder: finder, tab: $tab)
            }
        }
        .id(fresh)
        .environment(\.goHome) { t in tab = t; fresh += 1 }
    }
}

extension EnvironmentValues {
    /// Leaves whatever is open for a tab's root (audit 13: Done after an outing).
    @Entry var goHome: (Tab) -> Void = { _ in }
}

/// Screen 6, Discover: the ask, friends' rings, today's gem full width, then a feed with rhythm.
struct Discover: View {
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    var finder: Finder
    @Binding var tab: Tab
    @State private var text = ""
    @State private var paywall = false
    @State private var opened = Opened.today()
    @State private var open: Gem?
    @State private var asking = false
    @State private var filtering = false
    /// The search field in the scroll view, live: the frost begins behind it and the page is paper 180 pt below it.
    @State private var field = CGRect(x: 0, y: 110, width: 0, height: 52)
    /// The status bar's height and the screen's, live: the header starts below the one, and Today's gem fits the other.
    @State private var topInset: CGFloat = 47
    @State private var screen: CGFloat = 874
    @AppStorage("hiddenKinds") private var hiddenKinds = ""
    @Namespace private var zoom

    private let examples = ["Above the clouds", "A peak for sunset", "Swimming hole", "Hidden beach", "Snowy trail", "Easy and pretty", "Somewhere nobody goes"]
    /// The warm-clouds header fits the hour only while the sun is low: from civil dawn to 12° up, and back.
    static func warmHeader(at date: Date, lat: Double, lon: Double) -> Bool {
        (-6.0...12.0).contains(Sun.altitude(at: date, lat: lat, lon: lon))
    }

    private var thursday: Bool {
        #if DEBUG
        if Dump.args.contains("-thursday") { return true }
        #endif
        return Calendar.current.component(.weekday, from: .now) == 5
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    VStack(alignment: .leading, spacing: Spacing.x16) {
                        asks
                        if let news = Friends.news.first { friendsLine(news) }
                        feed
                        footer
                    }
                    .padding(.horizontal, Kit.margin)
                }
                .padding(.bottom, 24)
            }
            .ignoresSafeArea(edges: .top)
            .onGeometryChange(for: CGSize.self) { CGSize(width: $0.safeAreaInsets.top, height: $0.frame(in: .global).maxY + $0.safeAreaInsets.bottom) } action: {
                topInset = $0.width; screen = $0.height
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            // The cards fade to the bare page over the last 120 pt, so the word bar floats on paper (as approved).
            .fadesUnderBar()
            // The header's calm sky, sharp to the search field's foot, then frosting into the white page. Until the
            // photo is in (loading, offline) the header is white paper, so its ink labels read.
            .background { PhotoFrostFade(shot: finder.header, sharp: field.maxY, fade: 200, ramp: 240, fallback: [Kit.paper, Kit.paper]).ignoresSafeArea() }
            .task {
                #if DEBUG
                if Dump.args.contains("-noheader") { return }
                #endif
                // The header photo fits the moment (docs/gems.md): its warm clouds only near sunrise and sunset;
                // at other hours the top is paper.
                if finder.header == nil, let here = await Here.now(), Self.warmHeader(at: .now, lat: here.coordinate.latitude, lon: here.coordinate.longitude) {
                    finder.header = await finder.engine.header()
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .floatingBar(fade: Spacing.x32) { TabBar(tab: $tab) }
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
                await finder.loadFeed(pro: store.pro)
            }
        }
    }

    private func submit() {
        let sentence = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sentence.isEmpty else { return }
        Task { await finder.ask(sentence, pro: store.pro); if finder.followUp == nil { asking = true } }
        if Wish.template(sentence).followUp == nil { asking = true }
    }

    /// The top of Discover: the town and the ask on a calm sky of its own, frosting into the page.
    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.x16) {
            Label(finder.city ?? "Near you", systemImage: "location").font(Kit.inter(15, 600)).foregroundStyle(Kit.accent).frame(minHeight: 44)
                .accessibilityIdentifier("town")
            KitField(text: $text, prompt: "What do you want to see?") { submit() }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .scrollView(axis: .vertical)) } action: { field = $0 }
        }
        .padding(.horizontal, Kit.margin).padding(.top, topInset + Spacing.x16).padding(.bottom, Spacing.x24)
    }

    /// The examples and any follow-up question, on the frosted foot of the header.
    private var asks: some View {
        VStack(alignment: .leading, spacing: Spacing.x12) {
            HRow {
                HStack(spacing: Spacing.x16) { ForEach(examples, id: \.self) { e in KitChip(text: e, plain: true) { text = e; submit() } } }
            }
            // The row ends in a 32 pt fade to the sky, so no word is ever cut at the edge.
            .mask {
                GeometryReader { g in
                    LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: max(0, 1 - Spacing.x32 / max(1, g.size.width))),
                                           .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing)
                }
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
        // Faces, sentence and Join stacked at the accessibility sizes, where the sentence broke by the letter beside them.
        (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x12)) : AnyLayout(HStackLayout(spacing: Spacing.x12))) {
            HStack(spacing: -Spacing.x8) {
                ForEach(n.names.prefix(3), id: \.self) { name in
                    Text(Person(id: name, name: name).initials).font(Kit.inter(13, 600)).foregroundStyle(Kit.ink)
                        .lineLimit(1).minimumScaleFactor(0.4).padding(Spacing.x4)
                        .frame(width: 36, height: 36).background(Kit.paper, in: .circle)
                        .overlay(Circle().strokeBorder(Kit.line))
                }
            }
            .accessibilityHidden(true)
            Text(n.sentence).font(Kit.inter(15, 500)).foregroundStyle(Kit.ink).lineLimit(type.isAccessibilitySize ? nil : 2)
            Spacer(minLength: 0)
            KitButton(text: "Join", style: .quiet) { join(n) }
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
            KitButton(text: "Filters", style: .quiet) { filtering = true }
        }
        .fixedSize()
    }

    /// The cards Discover shows: each leads with a photograph (a relief belongs to the place page and the ticket),
    /// and no photo twice on the screen.
    private var shown: [Gem] {
        var seen: Set<String> = finder.header.map { [$0.page?.absoluteString ?? $0.file] } ?? []
        return finder.feed.filter { g in
            guard let s = g.shot, s.source != .terrain, !hiddenKinds.split(separator: ",").contains(Substring(g.kind.rawValue)) else { return false }
            return seen.insert(s.page?.absoluteString ?? s.file).inserted
        }
    }

    @ViewBuilder private var feed: some View {
        if finder.feed.isEmpty {
            if let s = finder.status, !s.hasPrefix("Finding") {
                VStack(alignment: .leading, spacing: 16) {
                    Text(s).kitType(.text).foregroundStyle(Kit.muted)
                    if s.contains("Location") { KitButton(text: "Open Settings") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) } }
                }
            } else {
                // Loading: the shapes of the feed in the page's warm tone.
                RoundedRectangle(cornerRadius: Kit.radius).fill(Kit.warm).frame(height: 290)
                    .overlay(alignment: .bottomLeading) { Text("Finding places near you…").font(Kit.inter(15, 500)).foregroundStyle(Kit.muted).padding(Kit.margin) }
                HStack(spacing: 12) { ForEach(0..<2, id: \.self) { _ in RoundedRectangle(cornerRadius: Kit.radius).fill(Kit.warm).frame(height: 240) } }
            }
        } else {
            let shown = self.shown
            let rest = Array(shown.dropFirst())
            VStack(alignment: .leading, spacing: Spacing.heading) {
                // Map and Filters go under the heading at the accessibility sizes, so it never breaks by the letter.
                (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))) {
                    Text("Today's gem").kitType(.heading).foregroundStyle(Kit.ink)
                    Spacer(minLength: Spacing.x16)
                    tools
                }
                if let top = shown.first {
                    // Whole above the word bar at rest: about 515 pt of header, heading and bar on every phone.
                    // The written line already says the kind and distance: no kicker repeating it.
                    card(top, height: min(360, max(280, screen - 515)), titleSize: 26, kicker: finder.lines[top.id] == nil ? [top.kind.noun.capitalized, top.distance].joined(separator: " · ") : nil,
                         subtitle: finder.lines[top.id] ?? (top.id == finder.feed.first?.id ? finder.todaySky.map { "\($0.chance.rawValue.capitalized) sky \($0.when)" } : nil) ?? top.area ?? top.distance)
                } else {
                    Text("Every kind is filtered out.").kitType(.text).foregroundStyle(Kit.muted)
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
                    Text(store.pro ? "Picked from the forecast" : "Comes with Pro").kitType(.secondary).foregroundStyle(Kit.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").kitType(.secondary).foregroundStyle(Kit.muted)
            }
            .padding(16).background(Kit.surface, in: .rect(cornerRadius: Kit.radiusSmall)).overlay(RoundedRectangle(cornerRadius: Kit.radiusSmall).strokeBorder(Kit.line))
        }
        .buttonStyle(Pressed())
    }

    private func card(_ gem: Gem, height: CGFloat, small: Bool = false, titleSize: CGFloat? = nil, kicker: String? = nil, subtitle: String? = nil) -> some View {
        let allowed = FreeTier.canOpen(gem.id, pro: store.pro, openedToday: opened)
        return Button {
            if allowed { Opened.add(gem.id); opened = Opened.today(); open = gem } else { paywall = true }
        } label: {
            KitCard(shot: gem.shot, title: gem.name, subtitle: subtitle ?? (small ? gem.distance : [gem.kind.noun.capitalized, gem.distance, gem.height].compactMap { $0 }.joined(separator: " · ")),
                    kicker: kicker, height: height, titleSize: titleSize ?? (small ? 20 : 28)) {
                if !allowed { Label("Pro", systemImage: "lock.fill").font(Kit.inter(13, 600)).foregroundStyle(Kit.ink)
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
            if let sky = finder.header?.shortCredit { Text("Sky: " + sky) }
        }
        .kitType(.fine).foregroundStyle(Kit.muted)
    }
}

/// Which kinds of place the feed shows: one real switch each.
struct Filters: View {
    @Binding var hidden: String
    private let kinds: [Kind] = [.view, .peak, .beach, .trail, .park]
    var body: some View {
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
        .padding(Spacing.margin)
    }
    private var set: Set<String> { Set(hidden.split(separator: ",").map(String.init)) }
}
