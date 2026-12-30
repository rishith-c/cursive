import CoreLocation
import SwiftUI

/// The first page: the best mornings near you side by side, then the places a drive away, each with its photo and the real
/// way to it. The name, search and the map stay at the top; the bar starts a workout. A screen and a half, no more.
struct HomePage: View {
    var finder: Finder
    @Binding var tab: Tab
    @State private var open: Finder.Opening?
    @State private var results = false
    @State private var mapping = false
    @State private var searching = false
    @State private var mornings: MorningsRange?
    @State private var filtering = false
    @State private var choosing = false
    @State private var paywall = false
    @AppStorage("hiddenKinds") private var hiddenKinds = ""
    @AppStorage(Radius.key) private var drive = Radius.hour.minutes
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.scenePhase) private var phase
    @Environment(\.setUp) private var setUp
    @Environment(\.accessibilityReduceMotion) private var still
    @Namespace private var zoom

    private var large: Bool { type.isAccessibilitySize }
    private var found: (ranked: BestMornings.Ranked, centre: Mornings.Centre)? {
        if case .found(let r, let c, _) = finder.mornings.state { (r, c) } else { nil }
    }

    var body: some View {
        NavigationStack {
            ScenePage(tall: 512) { SkyGround() } signs: { signs } content: {
                if finder.needTown { nowhere } else { best; nearby }
                Sources(photos: pictured).padding(.horizontal, Kit.margin).padding(.top, Spacing.x24).padding(.bottom, Spacing.x24)
            }
            .floatingBar { TabBar(tab: $tab) }
            .accessibilityHidden(searching)
            .overlay {
                if searching {
                    SearchPage(finder: finder, picture: nil, zoom: zoom, open: { open = .init(gem: $0) }, results: { results = true }, workout: { setUp() }) { withAnimation(fade) { searching = false } }.transition(.opacity)
                }
            }
            .navigationDestination(isPresented: $results) { AskResults(finder: finder) }
            .navigationDestination(isPresented: $mapping) { GemMap(finder: finder) }
            .navigationDestination(item: $mornings) { BestMorningsPage(finder: finder, range: $0) }
            .navigationDestination(item: $open) { it in
                PlaceView(gem: it.gem, sky: it.sky, aim: it.aim, finder: finder)
                    .navigationTransition(.zoom(sourceID: it.gem.id, in: zoom))
            }
            .wall($paywall)
            .kitSheet(isPresented: $filtering) { Filters(hidden: $hiddenKinds) }
            .kitSheet(isPresented: $choosing) { TownSheet(finder: finder) }
            // Held on the Home Screen: "Search places" and "Best mornings" open here.
            .onChange(of: QuickAction.asked, initial: true) {
                if QuickAction.takes(.search) { searching = true }
                if QuickAction.takes(.mornings) { mornings = .all }
            }
            // A place is known now: the town typed, or the phone's.
            .onChange(of: finder.needTown) { was, need in if was, !need { Task { await finder.mornings.load() } } }
            .onChange(of: hiddenKinds) { Task { await finder.retry() } }
            .onChange(of: phase) { if phase == .active { Task { await finder.mornings.refresh() }; Task { await finder.loadFeed(); await finder.back() } } }
            .task {
                #if DEBUG
                Dump.useFixtures()
                if !Dump.jumped, let sentence = Dump.open {
                    // Unstructured, like a real tap: pushing the results ends this view's task.
                    Task { await finder.ask(sentence) }
                    results = true
                    return
                }
                // The paywall's picture opens at once, without waiting for the places.
                switch Dump.jumped ? nil : Dump.screen {
                case "pro": paywall = true
                case "map": mapping = true
                case "mornings": mornings = .all
                case "weekend": mornings = .weekend
                case "search": searching = true
                case "town": choosing = true
                default: break
                }
                #endif
                // Unstructured, so opening another tab while they load does not stop them.
                Task { await finder.mornings.refresh() }
                Task { await finder.loadFeed(); await finder.back() }
            }
        }
    }

    // MARK: What stays at the top

    private var fade: Animation { still ? .linear(duration: 0.08) : .easeOut(duration: 0.15) }
    @ViewBuilder private var signs: some View {
        Lettering().frame(width: 124).padding(.trailing, Spacing.x4)
        Button { withAnimation(fade) { searching = true } } label: {
            // The sign alone where a language or a large text needs more than the pill.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.x8) { glass; Text(tr("Search")).kitType(.text, 550).lineLimit(1) }.frame(maxWidth: .infinity, alignment: .leading)
                glass.frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(GlassPill()).accessibilityLabel(SearchPage.prompt).accessibilityIdentifier("search")
        RoundSign("map", tr("Map")) { mapping = true }
    }
    private var glass: some View { Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).accessibilityHidden(true) }

    // MARK: The best mornings

    /// The few best, each at another place: the good ones in the order they come, those with a photo as long as there are
    /// three. Where there are fewer, the least cloudy ones follow, without rain as long as there is one.
    static func rail(_ r: BestMornings.Ranked) -> [BestMornings.Morning] {
        // The days in their order; of one day's, the better first.
        func turn(_ a: BestMornings.Morning, _ b: BestMornings.Morning) -> Bool { abs(a.date.timeIntervalSince(b.date)) > 6 * 3_600 && a.date < b.date }
        func days(_ l: [BestMornings.Morning]) -> [BestMornings.Morning] { l.enumerated().sorted { turn($0.element, $1.element) || !turn($1.element, $0.element) && $0.offset < $1.offset }.map(\.element) }
        let good = r.list.filter { $0.sight != .none }, seen = good.filter { $0.gem.candidate.photoFile != nil }
        var out = Array((seen.count < 3 ? good : seen).prefix(6))
        for m in r.all where out.count < 3 && m.sight != .none && !out.contains(where: { $0.gem.id == m.gem.id }) { out.append(m) }
        out = days(out)
        let grey = days(r.each.filter { $0.sight == .none })
        for m in grey.filter({ $0.rain != true }) + grey.filter({ $0.rain == true }) where out.count < 3 && !out.contains(where: { $0.gem.id == m.gem.id }) { out.append(m) }
        return out
    }
    /// Whose photos are on the page.
    private var pictured: [Gem] {
        var used: Set<String> = []
        return ((found.map { Self.rail($0.ranked).map(\.gem) } ?? []) + places).filter { used.insert($0.id).inserted }
    }
    @ViewBuilder private var best: some View {
        HStack(spacing: Spacing.x8) {
            Button { mornings = .all } label: {
                HStack(spacing: Spacing.x8) {
                    Whole(tr("Best mornings")).kitType(.heading, 700)
                    Image(systemName: "chevron.forward").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
                }
                .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(Pressed()).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader).accessibilityIdentifier("allMornings")
            Spacer(minLength: 0)
            if !large { town }
        }
        .padding(.horizontal, Kit.margin)
        if large { town.padding(.horizontal, Kit.margin) }
        switch finder.mornings.state {
        case .found(let ranked, let centre, _):
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Spacing.x12) {
                    ForEach(Self.rail(ranked)) { m in
                        Button { open = .init(gem: centre.placed(m.gem), aim: centre.aim(m), sky: centre.call(m)) } label: { MorningTile(morning: m, zone: centre.zone).matchedTransitionSource(id: m.gem.id, in: zoom) }
                            .buttonStyle(Pressed()).accessibilityIdentifier("morning")
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned).contentMargins(.horizontal, Kit.margin, for: .scrollContent).padding(.top, Spacing.x8)
        case .stopped(let sentence, let again):
            VStack(alignment: .leading, spacing: Spacing.x8) {
                Text(sentence).kitType(.text).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("morningsStopped")
                if again { KitButton(text: tr("Try again"), style: .quiet) { Task { await finder.mornings.load() } } }
            }
            .padding(.horizontal, Kit.margin).padding(.top, Spacing.x8)
        default:
            // Their room is kept, so nothing jumps when they come.
            HStack(alignment: .top, spacing: Spacing.x12) {
                ForEach(0..<3, id: \.self) { _ in blank(width: MorningTile.width, height: 104, lines: 3) }
            }
            .frame(width: 0, alignment: .leading).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, Kit.margin).padding(.top, Spacing.x8)
            .accessibilityElement().accessibilityLabel(tr("Checking the sky…"))
        }
    }
    /// Where all this is, and the way to look somewhere else.
    @ViewBuilder private var town: some View {
        if let city = finder.city { TownChip(name: city, here: Here.allowed && finder.elsewhere == nil) { choosing = true } }
    }
    private func blank(width: CGFloat? = nil, height: CGFloat, lines: Int) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x12) {
            RoundedRectangle(cornerRadius: Kit.radiusSmall, style: .continuous).fill(Kit.ink.opacity(0.06)).frame(width: width, height: height)
            ForEach(0..<lines, id: \.self) { i in Capsule().fill(Kit.ink.opacity(0.06)).frame(width: [120, 96, 72][i], height: 12) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Nearby

    /// The places near here, no photo twice, and no row half empty.
    private var places: [Gem] {
        var used: Set<String> = []
        let all = finder.feed.filter { g in g.shot.map { used.insert($0.page?.absoluteString ?? $0.file).inserted } ?? true }
        return all.count > 4 && !all.count.isMultiple(of: 2) ? all.dropLast() : all
    }
    @ViewBuilder private var nearby: some View {
        let title = Whole(tr("Nearby")).kitType(.heading, 700).foregroundStyle(Kit.ink).accessibilityAddTraits(.isHeader)
        let choice = HStack(spacing: 0) {
            DrivePicker(within: Radius(minutes: drive)) { r in Task { await finder.look(within: r) } }
            Sign("slider.horizontal.3", Filters.word(hiddenKinds)) { filtering = true }
        }
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.x8) { title; Spacer(minLength: 0); choice }
            VStack(alignment: .leading, spacing: 0) { title; choice }
        }
        // The sign's own line ends at the margin, not its target.
        .padding(.leading, Kit.margin).padding(.trailing, Kit.margin - Spacing.x12).padding(.top, Spacing.x24)
        if let wide = finder.widened {
            Text(tr("Not much within \(Radius(minutes: drive).words). Showing up to \(wide.words).")).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Kit.margin).accessibilityIdentifier("widened")
        }
        if !places.isEmpty {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.x12, alignment: .top), count: large ? 1 : 2), alignment: .leading, spacing: Spacing.x24) {
                ForEach(places) { gem in
                    Button { open = .init(gem: gem) } label: { NearTile(gem: gem).matchedTransitionSource(id: gem.id, in: zoom) }
                        .buttonStyle(Pressed()).accessibilityIdentifier("nearby")
                }
            }
            .padding(.horizontal, Kit.margin).padding(.top, Spacing.x8)
        } else if let s = finder.status {
            VStack(alignment: .leading, spacing: 0) {
                Text(s).kitType(.text).foregroundStyle(Kit.muted)
                if !finder.fresh { KitButton(text: tr("Try again"), style: .quiet) { Task { await finder.retry() } } }
            }
            .padding(.horizontal, Kit.margin).padding(.top, Spacing.x8)
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.x12, alignment: .top), count: large ? 1 : 2), alignment: .leading, spacing: Spacing.x24) {
                ForEach(0..<4, id: \.self) { _ in blank(height: 96, lines: 2) }
            }
            .padding(.horizontal, Kit.margin).padding(.top, Spacing.x8).accessibilityHidden(true)
        }
    }

    /// The phone's place is not known: the way to it, or an address in its stead.
    private var nowhere: some View {
        VStack(alignment: .leading, spacing: Spacing.x8) {
            Text(tr("Where are you?")).kitType(large ? .title : .hero).fixedSize(horizontal: false, vertical: true)
            KitButton(text: tr("Town or address"), style: .clear) { choosing = true }.padding(.top, Spacing.x16)
            LocationWayBack(finder: finder)
        }
        .foregroundStyle(Kit.ink).padding(.horizontal, Kit.margin).padding(.top, Spacing.x24)
    }
}

/// Which of the mornings a page shows first.
enum MorningsRange: String, Hashable, CaseIterable { case all, weekend }

extension Mornings.Centre {
    /// The place with the clock these mornings are told on, so its page reads the same.
    func placed(_ gem: Gem) -> Gem { var g = gem; if g.candidate.zone == nil { g.candidate.zone = zone.identifier }; return g }
    /// A summit's chance of standing above the clouds, for its page.
    func call(_ m: BestMornings.Morning) -> SkyCall? {
        guard let relief = m.relief else { return nil }
        return SkyCall(chance: .good, hour: m.date, reason: tr("\(m.reason). A chance, not a promise."), relief: relief)
    }
    /// The morning a photo stands for: its page and its plan open on it, however far ahead.
    func aim(_ m: BestMornings.Morning) -> Aim { Aim(date: m.date, name: m.event == .sunrise ? "Sunrise" : "Above the clouds") }
}

/// Where to look when the phone's place is not known, or not wanted: a town, or the very address the drives start from.
struct TownSheet: View {
    var finder: Finder
    @State private var town: Towns.Town?
    @State private var busy = false
    @FocusState private var typing: Bool
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x16) {
                Text(tr("Where will you start?")).kitType(.heading).foregroundStyle(Kit.ink).accessibilityAddTraits(.isHeader)
                TownField(prompt: tr("Town or address"), icon: "magnifyingglass", streets: true, town: town?.short ?? "", typing: $typing) { town = $0; choose() }
                // Back to where the phone is, after looking somewhere else.
                if Here.allowed, finder.elsewhere != nil {
                    Button { dismiss(); Task { await finder.useLocation(); await finder.mornings.load() } } label: { SignRow(icon: "location.fill", text: tr("Use my location")) }.buttonStyle(Pressed()).accessibilityIdentifier("myLocation")
                } else if !Here.allowed, !finder.needTown { LocationWayBack(finder: finder) }
                if busy { Text(tr("Looking…")).kitType(.secondary).foregroundStyle(Kit.muted) }
                else if let s = finder.status, finder.trouble != .town {
                    Text(s).kitType(.text).foregroundStyle(Kit.ink)
                    if town != nil, finder.trouble == .offline { KitButton(text: tr("Try again"), style: .quiet) { choose() } }
                }
            }
            .padding(Spacing.margin).padding(.top, Spacing.x8)
        }
        .scrollBounceBehavior(.basedOnSize).presentationDetents([.large])
        .onAppear { typing = true }
        .onChange(of: finder.needTown) { if !$1 { dismiss() } }
    }
    private func choose() {
        guard let town, !busy else { return }
        // Home asks for the mornings itself once it knows a place at all.
        let again = !finder.needTown
        Task {
            busy = true
            await finder.choose(town.whole) { dismiss(); if again { Task { await finder.mornings.load() } } }
            busy = false
        }
    }
}
