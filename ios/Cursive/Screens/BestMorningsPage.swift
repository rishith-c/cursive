import CoreLocation
import Observation
import SwiftUI

/// The search behind the page: around the phone, or around a typed town.
@MainActor @Observable final class Mornings {
    struct Centre: Equatable {
        var location: CLLocation
        /// nil: near the person.
        var town: String?
        var zone: TimeZone
    }
    enum State: Equatable {
        case looking
        /// One sentence; with `again`, Try again under it.
        case stopped(String, again: Bool)
        case found(BestMornings.Ranked, Centre, now: Date)
    }
    private(set) var state = State.looking
    /// Said under the field when a typed town could not be had.
    private(set) var townProblem: String?
    /// The town looked at; nil is near the person.
    private(set) var town: String?
    private var typed: (location: CLLocation, name: String, zone: TimeZone?)?
    private var asked = 0
    let source: MorningsSource

    init(source: MorningsSource = .live) { self.source = source }

    func loadIfNew() async { if asked == 0 { await load() } }

    /// Another town, or back to near the person with an empty name.
    func choose(_ name: String) async {
        townProblem = nil
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { typed = nil; town = nil; await load(); return }
        guard let found = await source.town(name) else {
            townProblem = await source.online() ? "\(name) was not found. Try another town." : Finder.noConnection
            return
        }
        typed = found; town = found.name
        await load()
    }

    func load() async {
        asked += 1
        let mine = asked
        state = .looking
        func say(_ s: State) { if mine == asked { state = s } }
        let location: CLLocation
        if let typed { location = typed.location }
        else if let here = await source.here() { location = here }
        else { say(.stopped("Where are you? Type a town to see its best mornings.", again: false)); return }
        let now = Clock.now, coordinate = location.coordinate
        let zone = typed == nil ? TimeZone.current : typed?.zone ?? BestMornings.zone(lat: coordinate.latitude, lon: coordinate.longitude, at: now)
        let places: [Gem]
        do { places = try await source.places(location) }
        catch {
            say(.stopped(error as? PlacesError == .offline ? "You are offline, so there is no forecast to rank." : "Places could not be reached just now.", again: true)); return
        }
        guard mine == asked else { return }
        if places.isEmpty { say(.stopped("No places are known near \(town ?? "you") yet.", again: false)); return }
        async let height = source.ground(location)
        let forecasts = await Forecasts.shared.hours(for: places, from: source.sky(), now: now)
        let ground = await height
        guard var ranked = BestMornings.rank(places: places, forecasts: forecasts, now: now, zone: zone, ground: ground) else {
            say(.stopped(await source.online() ? "The forecast could not be reached just now." : "You are offline, so there is no forecast to rank.", again: true)); return
        }
        let centre = Centre(location: location, town: town, zone: zone)
        say(.found(ranked, centre, now: now))
        // The photos come after the words, the first one large.
        for i in ranked.list.indices where ranked.list[i].gem.shot?.waiting ?? true && ranked.list[i].gem.candidate.photoFile != nil {
            guard mine == asked else { return }
            guard let shot = await Photos.fetch(ranked.list[i].gem.candidate, width: Photos.width(for: i == 0 ? 393 : 120, scale: UITraitCollection.current.displayScale)) else { continue }
            ranked.list[i].gem.shot = shot
            say(.found(ranked, centre, now: now))
        }
    }
}

/// "Best mornings": when and where to get up, best first. The first fills the top; the others are plain rows. Free sees
/// the first, the days and skies of the next three without their places, and how many more there are.
struct BestMorningsPage: View {
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var type
    var finder: Finder
    @State private var model = Mornings()
    @State private var town = ""
    @State private var paywall = false
    @State private var opened: BestMornings.Morning?

    var body: some View {
        GeometryReader { g in page(g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom, wide: g.size.width) }
            .background(Kit.paper)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(item: $opened) { m in PlaceView(gem: m.gem, sky: call(m), finder: finder) }
            .kitSheet(isPresented: $paywall) { Paywall(shot: first?.gem.shot) }
            .task { await model.loadIfNew() }
    }

    private var first: BestMornings.Morning? { if case .found(let r, _, _) = model.state { r.list.first } else { nil } }

    /// The place page says a summit's chance. Its clock is the phone's, so for a town on another clock it is left to judge
    /// for itself rather than show a second time.
    private func call(_ m: BestMornings.Morning) -> SkyCall? {
        guard let relief = m.relief, case .found(_, let c, _) = model.state, c.zone.secondsFromGMT(for: m.date) == TimeZone.current.secondsFromGMT(for: m.date) else { return nil }
        return SkyCall(chance: .good, hour: m.date, reason: m.reason + ". A chance, not a promise.", relief: relief)
    }

    @ViewBuilder private func page(_ height: CGFloat, wide: CGFloat) -> some View {
        switch model.state {
        case .looking:
            HeroPage(title: "Best mornings") {
                VStack(alignment: .leading, spacing: Spacing.x24) {
                    Text("Looking at the sky…").kitType(.text).foregroundStyle(Kit.muted)
                }
            }
        case .stopped(let sentence, let again):
            HeroPage(title: "Best mornings") {
                VStack(alignment: .leading, spacing: Spacing.x24) {
                    Text(sentence).kitType(.text).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("morningsStopped")
                    if again { KitButton(text: "Try again") { Task { await model.load() } } }
                    field
                }
            }
        case .found(let ranked, let centre, let now):
            found(ranked, centre, now, height: height, wide: wide)
        }
    }

    private func found(_ ranked: BestMornings.Ranked, _ centre: Mornings.Centre, _ now: Date, height: CGFloat, wide: CGFloat) -> some View {
        let mine = FreeTier.mornings(ranked.list, pro: store.pro), hidden = ranked.list.count - mine.count, top = mine[0]
        let days = "the next \(ranked.days) days", place = centre.town.map { "Around \($0)" } ?? "Near you"
        // As drawn on a 393 pt wide screen.
        return HeroPage(shot: top.gem.shot, title: top.gem.name, height: height * (mine.count > 1 ? 0.5 : 0.56) * 393 / max(1, wide), name: "Best mornings",
                        under: AnyView(lines(top, now: now, zone: centre.zone, poor: ranked.poor, type: .text)), open: { opened = top }) {
            VStack(alignment: .leading, spacing: Spacing.x24) {
                VStack(alignment: .leading, spacing: Spacing.x4) {
                    if ranked.poor { Text("Nothing looks good in \(days). This is the least cloudy time.").kitType(.text, 600) }
                    // The sentence above has already said how many days.
                    Text(ranked.poor ? place : "\(place), \(days)").kitType(.secondary).foregroundStyle(Kit.muted)
                    if centre.zone.secondsFromGMT(for: now) != TimeZone.current.secondsFromGMT(for: now) {
                        Text("Times are \(centre.town ?? "local")’s own.").kitType(.secondary).foregroundStyle(Kit.muted)
                    }
                }
                .foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true)
                ForEach(mine.dropFirst()) { m in Button { opened = m } label: { row(m, now: now, zone: centre.zone) }.buttonStyle(Pressed()) }
                if hidden > 0 {
                    // The next ones by their real day and sky; where they are comes with Pro.
                    VStack(alignment: .leading, spacing: Spacing.x16) {
                        ForEach(ranked.list.dropFirst(mine.count).prefix(3)) { m in
                            lines(m, now: now, zone: centre.zone, type: .text).fixedSize(horizontal: false, vertical: true)
                                .accessibilityElement(children: .combine).accessibilityIdentifier("morningHidden")
                            Hairline()
                        }
                        KitButton(text: "\(hidden) more with Pro") { paywall = true }
                    }
                }
                field
                credit(mine)
            }
        }
    }

    /// Any town, so it also plans a trip.
    private var field: some View {
        VStack(alignment: .leading, spacing: Spacing.x8) {
            KitField(text: $town, prompt: "Try another town") { let name = town; town = ""; Task { await model.choose(name) } }
            if let p = model.townProblem { Text(p).kitType(.secondary).foregroundStyle(Kit.ink) }
            if model.town != nil { KitButton(text: "Back to near me", style: .quiet) { Task { await model.choose("") } } }
        }
    }

    private func lines(_ m: BestMornings.Morning, now: Date, zone: TimeZone, poor: Bool = false, type: TextStyle) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x4) {
            Text(BestMornings.when(m.date, now: now, zone: zone)).kitType(type, 600)
            Text((poor ? "Least cloudy: " : "") + m.reason).kitType(type)
        }
        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading)
    }

    private func row(_ m: BestMornings.Morning, now: Date, zone: TimeZone) -> some View {
        let large = type.isAccessibilitySize
        return (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x12)) : AnyLayout(HStackLayout(spacing: Spacing.x16))) {
            if m.gem.shot != nil {
                Photo(shot: m.gem.shot).frame(maxWidth: large ? .infinity : 88).frame(height: large ? 180 : 96)
                    .clipShape(.rect(cornerRadius: Kit.radiusSmall, style: .continuous)).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Text(m.gem.name).kitType(.text, 650).foregroundStyle(Kit.ink)
                lines(m, now: now, zone: zone, type: .secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine).accessibilityIdentifier("morningRow")
    }

    /// Who took the photos shown, each a link to its page.
    private func credit(_ shown: [BestMornings.Morning]) -> some View {
        var seen: Set<String> = []
        let shots = shown.compactMap(\.gem.shot).filter { s in s.shortCredit.map { seen.insert($0).inserted } ?? false }
        // Apart at the large sizes, where each name wraps and they would read as one block.
        return VStack(alignment: .leading, spacing: type.isAccessibilitySize ? Spacing.x16 : 0) {
            ForEach(shots, id: \.file) { s in
                let words = Text(s.shortCredit!).multilineTextAlignment(.leading).frame(minHeight: 44)
                if let page = s.page { Link(destination: page) { words.contentShape([.interaction, .accessibility], .rect) } } else { words }
            }
        }
        .kitType(.secondary).foregroundStyle(Kit.muted)
    }
}
