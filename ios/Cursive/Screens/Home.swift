import CoreLocation
import SwiftData
import SwiftUI

/// The first page: each day's best morning near you as a case to swipe through and open, the days as small skies to touch,
/// the weekend, then places nearby. Search and the map float at the top; the bar starts a workout.
struct HomePage: View {
    var finder: Finder
    @Binding var tab: Tab
    @State private var open: Finder.Opening?
    /// The day whose morning is on top; nil is the best one.
    @State private var day: String?
    @State private var results = false
    @State private var mapping = false
    @State private var searching = false
    @State private var mornings: MorningsRange?
    @State private var filtering = false
    @State private var choosing = false
    @State private var paywall = false
    @State private var paywallShot: Shot?
    @AppStorage("hiddenKinds") private var hiddenKinds = ""
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.scenePhase) private var phase
    @Environment(\.setUp) private var setUp
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.layoutDirection) private var direction
    @Namespace private var zoom
    @Query(sort: \Place.lastVisit, order: .reverse) private var known: [Place]
    private var visited: [Place] { known.filter { $0.lastVisit != nil } }
    /// The case whose lid is moving, how far it is open, and the push that waits for it.
    @State private var opening: String?
    @State private var lid = 0.0
    @State private var push: Task<Void, Never>?
    /// The case the open place came out of.
    @State private var source: String?
    @State private var screen = CGSize(width: 402, height: 874)

    private var large: Bool { type.isAccessibilitySize }
    private var found: (ranked: BestMornings.Ranked, centre: Mornings.Centre, now: Date)? {
        if case .found(let r, let c, let now) = finder.mornings.state { (r, c, now) } else { nil }
    }
    /// The best of all, or the one of the day that was touched.
    private var shown: BestMornings.Morning? { found.flatMap { f in f.ranked.each.first { $0.id == day } ?? f.ranked.list.first } }
    /// One morning for each day. On its day the best of all stands, also where the days name another.
    private func cases(_ ranked: BestMornings.Ranked, _ centre: Mornings.Centre) -> [BestMornings.Morning] {
        guard let best = ranked.list.first else { return ranked.each }
        let calendar = Zones.calendar(centre.zone), all = ranked.each.map { calendar.isDate($0.date, inSameDayAs: best.date) ? best : $0 }
        return all.contains { $0.id == best.id } ? all : [best] + all
    }

    var body: some View {
        NavigationStack {
            ScenePage(tall: 560) { SkyGround(look: shown?.look ?? .fog).animation(still ? nil : .easeInOut(duration: 0.35), value: shown?.id) } signs: { signs } content: {
                if let found, let m = shown { row(m, found.ranked, found.centre); words(m, found.ranked, found.centre); days(found.ranked, found.centre) } else { waiting }
                below
            }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { screen = $0 }
            // Back from the place, the lid comes down.
            .onChange(of: open == nil) { if $1 { shut(after: 0.25) } }
            .floatingBar(fade: Spacing.x32) { TabBar(tab: $tab) }
            .accessibilityHidden(searching)
            .overlay {
                if searching {
                    SearchPage(finder: finder, picture: shown?.gem, zoom: zoom, open: { open = .init(gem: $0) }, results: { results = true }, workout: { setUp() }) { withAnimation(fade) { searching = false } }.transition(.opacity)
                }
            }
            .navigationDestination(isPresented: $results) { AskResults(finder: finder) }
            .navigationDestination(isPresented: $mapping) { GemMap(finder: finder) }
            .navigationDestination(item: $mornings) { BestMorningsPage(finder: finder, range: $0) }
            .navigationDestination(item: $open) { it in
                PlaceView(gem: it.gem, sky: it.sky, aim: it.aim, welcome: it.welcome, finder: finder)
                    .navigationTransition(.zoom(sourceID: source ?? it.gem.id, in: zoom))
            }
            .kitSheet(isPresented: $paywall) { Paywall(shot: paywallShot) }
            .kitSheet(isPresented: $filtering) { Filters(hidden: $hiddenKinds) }
            .kitSheet(isPresented: $choosing) { TownSheet(finder: finder) }
            // Just paid for: their own morning, opened.
            .onAppear { if let it = finder.opening { finder.opening = nil; open = it } }
            // A place is known now: the town typed, or the phone's.
            .onChange(of: finder.needTown) { was, need in if was, !need { Task { await finder.mornings.load() } } }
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
                case "pro": paywallShot = finder.feed.first?.shot; paywall = true
                case "map": mapping = true
                case "mornings": mornings = .all
                case "weekend": mornings = .weekend
                case "search": searching = true
                default: break
                }
                #endif
                // Unstructured, so opening another tab while they load does not stop them.
                Task { await finder.mornings.refresh() }
                Task { await finder.loadFeed(); await finder.back() }
            }
        }
    }

    // MARK: What floats at the top

    private var fade: Animation { still ? .linear(duration: 0.08) : .easeOut(duration: 0.15) }
    @ViewBuilder private var signs: some View {
        Button { withAnimation(fade) { searching = true } } label: {
            HStack(spacing: Spacing.x8) {
                Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium)).accessibilityHidden(true)
                Text(SearchPage.prompt).kitType(.text, 600).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(FrostPill()).accessibilityIdentifier("search")
        RoundSign("map", tr("Map")) { mapping = true }
    }

    // MARK: The morning

    /// The days as cases: the photo through the lid, the place's stamp and medal inside.
    private func row(_ m: BestMornings.Morning, _ ranked: BestMornings.Ranked, _ centre: Mornings.Centre) -> some View {
        let all = cases(ranked, centre)
        // The name, the days and the bar stay in sight under it on every phone.
        let size = CaseMath.size(width: large ? screen.width * 0.8 : screen.width, room: max(200, screen.height - 392))
        let items = all.map { n in CaseRow.Item(id: n.id, gem: n.gem, top: BestMornings.weekday(n.date, now: Clock.now, zone: centre.zone), line: n.gem.reach, said: "\(n.gem.name), \(BestMornings.brief(n.date, now: Clock.now, zone: centre.zone)), \(n.short)") }
        return CaseRow(items: items, been: { g in visited.first { $0.id == g.id }?.lastVisit }, size: size, width: screen.width,
                       middle: Binding { shown?.id } set: { if let id = $0, id != shown?.id { day = id } }, opening: opening, open: lid, zoom: zoom,
                       tap: { item in if let n = all.first(where: { $0.id == item.id }) { swing(n, centre) } }, held: { if lid > 0 { shut() } })
            .padding(.top, Spacing.x16)
    }
    /// The lid swings open and the place comes out of the case; a second tap, or a finger on the row, shuts it again.
    private func swing(_ m: BestMornings.Morning, _ centre: Mornings.Centre) {
        guard push == nil else { shut(); return }
        opening = m.id; Haptics.play(.click)
        withAnimation(still ? .easeOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.14)) { lid = 1 }
        push = Task {
            try? await Task.sleep(for: .seconds(still ? 0.2 : Self.swinging))
            guard !Task.isCancelled else { return }
            source = "case-" + m.id; go(m, centre)
        }
    }
    /// How long the stamp and the medal are seen before the place comes. Debug: `-slowcase` leaves time for a picture.
    private static var swinging: Double {
        #if DEBUG
        if Dump.args.contains("-slowcase") { return 6 }
        #endif
        return 0.6
    }
    private func shut(after wait: Double = 0) {
        push?.cancel(); push = nil; source = nil
        guard lid > 0 else { return }
        withAnimation((still ? Animation.easeOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0)).delay(wait)) { lid = 0 } completion: { if lid == 0 { opening = nil } }
    }

    private func words(_ m: BestMornings.Morning, _ ranked: BestMornings.Ranked, _ centre: Mornings.Centre) -> some View {
        Button { swing(m, centre) } label: {
            SceneWords(name: m.gem.name, when: BestMornings.brief(m.date, now: Clock.now, zone: centre.zone), icon: m.look.icon, line: ranked.poor && m.sight == .none ? tr("Least cloudy") : m.short)
        }
        .buttonStyle(Pressed()).padding(.horizontal, Kit.margin).padding(.top, Spacing.x24)
        .contentTransition(.opacity).animation(still ? nil : .easeInOut(duration: 0.25), value: m.id)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityIdentifier("morning")
    }

    /// Each of the next days as its own small sky.
    private func days(_ ranked: BestMornings.Ranked, _ centre: Mornings.Centre) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x8) {
            PartHead(tr("Best mornings")) { mornings = .all }.padding(.horizontal, Kit.margin).accessibilityIdentifier("allMornings")
            discs(ranked, centre)
        }
        .padding(.top, Spacing.x16)
    }
    private func discs(_ ranked: BestMornings.Ranked, _ centre: Mornings.Centre) -> some View {
        let on = { (m: BestMornings.Morning) in shown.map { Zones.calendar(centre.zone).isDate($0.date, inSameDayAs: m.date) } == true }
        let all = cases(ranked, centre)
        return DayStrip(each: all, seen: all.first(where: on)?.id, on: on) { BestMornings.weekday($0.date, now: Clock.now, zone: centre.zone) } said: { "\(BestMornings.brief($0.date, now: Clock.now, zone: centre.zone)), \($0.gem.name), \($0.short)" } choose: { if !on($0) { day = $0.id } }
    }
    private func go(_ m: BestMornings.Morning, _ centre: Mornings.Centre) { open = .init(gem: centre.placed(m.gem), aim: centre.aim(m), sky: centre.call(m)) }

    /// No ranking yet, or none to be had: what is missing, and the way to it.
    private var waiting: some View {
        VStack(alignment: .leading, spacing: Spacing.x8) {
            if finder.needTown {
                Text(tr("Where are you?")).kitType(large ? .title : .hero).fixedSize(horizontal: false, vertical: true)
                KitButton(text: tr("Choose a town")) { choosing = true }.padding(.top, Spacing.x16)
                LocationWayBack(finder: finder)
            } else if case .stopped(let sentence, let again) = finder.mornings.state {
                Text(sentence).kitType(.heading).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("morningsStopped")
                if again { KitButton(text: tr("Try again"), style: .quiet) { Task { await finder.mornings.load() } } }
            } else {
                Text(tr("Best mornings")).kitType(large ? .title : .hero)
                Text(tr("Checking the sky…")).kitType(.text)
                HStack(spacing: Spacing.x16) { ForEach(0..<5, id: \.self) { _ in Circle().fill(Kit.track).frame(width: 52, height: 52) } }.padding(.top, Spacing.x24).accessibilityHidden(true)
            }
        }
        .foregroundStyle(Kit.ink).padding(.horizontal, Kit.margin)
    }

    // MARK: Further down

    /// The places near here with a photograph, no photo twice, and none of the kinds filtered out.
    private var places: [Gem] {
        var used: Set<String> = []
        let off = Set(hiddenKinds.split(separator: ",").map(String.init))
        return finder.feed.filter { g in !off.contains(g.kind.rawValue) && (g.shot.map { used.insert($0.page?.absoluteString ?? $0.file).inserted } ?? true) }
    }
    @ViewBuilder private var below: some View {
        if let found {
            // A place once, on its better day, and not the one again that opens the page.
            let good = BestMornings.weekend(found.ranked.all, now: found.now, zone: found.centre.zone).filter { $0.gem.id != found.ranked.list.first?.gem.id }
            let weekend = good.reduce(into: [BestMornings.Morning]()) { all, m in if !all.contains(where: { $0.gem.id == m.gem.id }) { all.append(m) } }.prefix(3)
            if !weekend.isEmpty {
                PartHead(tr("This weekend")) { mornings = .weekend }.padding(.horizontal, Kit.margin).padding(.top, Spacing.x32)
                VStack(spacing: 0) {
                    ForEach(weekend) { m in
                        Button { go(m, found.centre) } label: { PlaceLine(gem: m.gem, at: m.date, line: "\(BestMornings.brief(m.date, now: Clock.now, zone: found.centre.zone)) · \(m.short)", icon: m.look.icon) }
                            .buttonStyle(Pressed()).accessibilityIdentifier("morningRow")
                    }
                }
                .padding(.horizontal, Kit.margin)
            }
        }
        if !places.isEmpty {
            HStack(spacing: Spacing.x8) {
                PartHead(tr("Nearby"))
                Sign("slider.horizontal.3", Filters.word(hiddenKinds)) { filtering = true }
            }
            .padding(.horizontal, Kit.margin).padding(.top, Spacing.x32)
            LazyVStack(alignment: .leading, spacing: Spacing.x24) {
                ForEach(places) { gem in
                    Button { open = .init(gem: gem) } label: {
                        VStack(alignment: .leading, spacing: Spacing.x12) {
                            Scenery(gem: gem).aspectRatio(large ? 2 : 1.62, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: Kit.radius, style: .continuous))
                                .overlay(alignment: .bottomTrailing) { CreditMark(shot: gem.shot).padding(Spacing.x4) }
                            // Under each other at the largest text, where side by side they break in the middle of a word.
                            (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.x12))) {
                                Whole(gem.name).font(Kit.font("Manrope", 19, 700, .title3)).tracking(-0.7).fixedSize(horizontal: false, vertical: true)
                                if !large { Spacer(minLength: 0) }
                                Text(gem.reach).kitType(.secondary).foregroundStyle(Kit.muted)
                            }
                        }
                        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).contentShape(.rect)
                    }
                    .buttonStyle(Pressed()).accessibilityElement(children: .combine).accessibilityIdentifier("nearby")
                }
            }
            .padding(.horizontal, Kit.margin).padding(.top, Spacing.x8)
        } else if let s = finder.status, !finder.needTown {
            VStack(alignment: .leading, spacing: 0) {
                Text(s).kitType(.text).foregroundStyle(Kit.muted)
                if !finder.fresh { KitButton(text: tr("Try again"), style: .quiet) { Task { await finder.retry() } } }
            }
            .padding(.horizontal, Kit.margin).padding(.top, Spacing.x32)
        }
        VStack(alignment: .leading, spacing: 0) {
            if !finder.more.isEmpty { Button { mapping = true } label: { SignRow(icon: "map", text: tr("\(finder.more.count) more on the map")) }.buttonStyle(Pressed()).accessibilityIdentifier("moreOnMap") }
            // Without the phone's place these stand around a town, and that can be another one.
            if !Here.allowed, !finder.needTown { Button { choosing = true } label: { SignRow(icon: "mappin.and.ellipse", text: tr("Choose another town")) }.buttonStyle(Pressed()).accessibilityIdentifier("otherTown") }
            Sources()
        }
        .padding(.horizontal, Kit.margin).padding(.top, Spacing.x24).padding(.bottom, Spacing.x24)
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

/// Where to look when the phone's place is not known, or not wanted.
struct TownSheet: View {
    var finder: Finder
    @State private var town: Towns.Town?
    @State private var busy = false
    @FocusState private var typing: Bool
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x16) {
                Text(tr("Choose a town")).kitType(.heading).foregroundStyle(Kit.ink).accessibilityAddTraits(.isHeader)
                TownField(prompt: tr("Your town"), icon: "magnifyingglass", town: town?.short ?? "", typing: $typing) { town = $0; choose() }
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
