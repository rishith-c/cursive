import CoreLocation
import SwiftUI

/// The first page: the best morning near you as one large picture under the clock, the next days as small skies to touch,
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

    private var large: Bool { type.isAccessibilitySize }
    private var found: (ranked: BestMornings.Ranked, centre: Mornings.Centre, now: Date)? {
        if case .found(let r, let c, let now) = finder.mornings.state { (r, c, now) } else { nil }
    }
    /// The best of all, or the one of the day that was touched.
    private var shown: BestMornings.Morning? { found.flatMap { f in f.ranked.each.first { $0.id == day } ?? f.ranked.list.first } }

    var body: some View {
        NavigationStack {
            ScenePage(tall: 560, words: 348) { picture } signs: { signs } content: {
                if let found, let m = shown { words(m, found.ranked, found.centre); days(found.ranked, found.centre) } else { waiting }
                below
            }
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
                    .navigationTransition(.zoom(sourceID: it.gem.id, in: zoom))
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

    // MARK: The picture and what floats on it

    @ViewBuilder private var picture: some View {
        ZStack {
            SkyGround()
            if let m = shown { Melt { Scenery(gem: m.gem, at: m.date) }.id(m.id).transition(.opacity) }
        }
        .animation(still ? nil : .easeInOut(duration: 0.35), value: shown?.id)
        .contentShape(.rect).simultaneousGesture(swipe)
    }
    /// A swipe across the picture brings the next of the days, or the one before. The page itself still scrolls.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 24).onEnded { d in
            guard abs(d.translation.width) > 1.5 * abs(d.translation.height), abs(d.predictedEndTranslation.width) > 60 else { return }
            turn(by: (d.translation.width < 0) == (direction == .leftToRight) ? 1 : -1)
        }
    }
    private func turn(by step: Int) {
        guard let found, let now = shown else { return }
        let each = found.ranked.each, calendar = Zones.calendar(found.centre.zone)
        guard let i = each.firstIndex(where: { $0.id == now.id }) ?? each.firstIndex(where: { calendar.isDate($0.date, inSameDayAs: now.date) }), each.indices.contains(i + step) else { return }
        day = each[i + step].id; Haptics.play(.tick)
    }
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

    private func words(_ m: BestMornings.Morning, _ ranked: BestMornings.Ranked, _ centre: Mornings.Centre) -> some View {
        Button { go(m, centre) } label: {
            SceneWords(name: m.gem.name, when: BestMornings.brief(m.date, now: Clock.now, zone: centre.zone), icon: m.look.icon, line: ranked.poor && m.sight == .none ? tr("Least cloudy") : m.short)
                .matchedTransitionSource(id: m.gem.id, in: zoom)
        }
        .buttonStyle(Pressed()).padding(.horizontal, Kit.margin)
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
        // The best morning opens the page, and it need not be the one its day has in the row.
        let on = { (m: BestMornings.Morning) in m.id == shown?.id || (day == nil && shown.map { Zones.calendar(centre.zone).isDate($0.date, inSameDayAs: m.date) } == true) }
        return DayStrip(each: ranked.each, seen: day ?? ranked.each.first(where: on)?.id, on: on) { BestMornings.weekday($0.date, now: Clock.now, zone: centre.zone) } said: { "\(BestMornings.brief($0.date, now: Clock.now, zone: centre.zone)), \($0.gem.name), \($0.short)" } choose: { if !on($0) { day = $0.id } }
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
