import SwiftData
import SwiftUI

/// One place: its photo fills the top and the page takes its colours.
struct PlaceView: View {
    @Environment(Store.self) private var store
    @Environment(\.modelContext) private var context
    var gem: Gem
    var sky: SkyCall?
    var wish = Wish()
    var finder: Finder
    @State private var paywall = false
    @State private var building = false
    @State private var exploring = false
    @State private var buildAfterPro = false
    /// The drive there and the car park, once Apple Maps has answered; `asked` when it has, with or without them.
    @State private var legs: Legs?
    @State private var asked = false
    @AppStorage("pro shown after first plan") private var proShown = false

    var body: some View {
        let place = context.existing(gem)
        HeroPage(shot: gem.shot, title: gem.name, subtitle: [gem.kind.noun.capitalized, gem.area].compactMap { $0 }.joined(separator: " · "),
                 trailing: AnyView(HStack(spacing: Spacing.x8) {
                     // The relief is the photo here; this opens it in 3D to turn.
                     if gem.shot?.source == .terrain {
                         Button { exploring = true } label: { Image(systemName: "rotate.3d") }.buttonStyle(Circled()).accessibilityLabel("Turn the 3D model")
                     }
                     Button {
                         let p = context.place(for: gem)
                         p.saved.toggle(); p.savedAt = p.saved ? .now : nil
                     } label: { Image(systemName: place?.saved == true ? "bookmark.fill" : "bookmark") }.buttonStyle(Circled())
                 })) {
            VStack(alignment: .leading, spacing: 0) {
                Text(heading).kitType(.heading).foregroundStyle(Kit.ink)
                if let facts = Line.why(gem, sky: sky) { Text(facts).kitType(.text).foregroundStyle(Kit.ink).lineHeight(.text).padding(.top, 8) }
                VStack(alignment: .leading, spacing: 4) {
                    if let sky { KitFact(icon: "cloud", title: "\(sky.chance.rawValue.capitalized) chance of clouds below", detail: sky.reason) }
                    KitFact(icon: "car", title: "\(gem.distance) away", detail: drive)
                    if let park = legs?.parkingName { KitFact(icon: "parkingsign", title: "Parking nearby", detail: park) }
                    if let place, let last = place.lastVisit {
                        KitFact(icon: "checkmark.circle", title: "Been here \(place.visits.count) time\(place.visits.count == 1 ? "" : "s")",
                                detail: "Last \(last.formatted(date: .abbreviated, time: .omitted))")
                    }
                }
                .padding(.top, 24)
                // Credits and the report link: one quiet line, or a line each where they do not fit; every link a full
                // tap target.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.x8) { credits(dots: true) }.lineLimit(1)
                    VStack(alignment: .leading, spacing: 0) { credits(dots: false) }
                }
                .kitType(.fine).foregroundStyle(Kit.muted)
                .padding(.top, 32)
            }
        }
        .actionBar {
                KitButton(text: "Directions", icon: "location", style: .quiet) { finder.engine.directions(to: gem) }
        } main: {
                KitButton(text: "Plan it") { planIt() }
        }
        .fullScreenCover(isPresented: $exploring) { TerrainExplorer(title: gem.name, summit: gem.coordinate, moment: sky.map { SkyMoment.judged($0, lat: gem.candidate.latitude, lon: gem.candidate.longitude) }) }
        .navigationDestination(isPresented: $building) { SkyScreen(gem: gem, sky: sky, wish: wish, finder: finder) }
        .kitSheet(isPresented: $paywall, onDismiss: { if buildAfterPro { buildAfterPro = false; building = true } }) { Paywall(shot: gem.shot) }
        .task {
            if let here = await Here.now() {
                var found = await Planner.travel(to: gem, from: here)
                legs = found
                found.parkingName = await Planner.parking(for: gem, found)
                legs = found
            }
            asked = true
        }
        .task {
            #if DEBUG
            if ["sky", "builder", "ticket", "invite"].contains(Dump.screen) { building = true }
            #endif
        }
    }

    @ViewBuilder private func credits(dots: Bool) -> some View {
        if let credit = gem.shot?.shortCredit {
            if let page = gem.shot?.page { Link(destination: page) { Text(credit).multilineTextAlignment(.leading).frame(minHeight: 44).contentShape([.interaction, .accessibility], .rect) } } else { Text(credit) }
            if dots { Text("·") }
        }
        Link(destination: report) { Text("Report a problem").frame(minHeight: 44).contentShape([.interaction, .accessibility], .rect) }
        if gem.candidate.osm { if dots { Text("·") }; Text(OSM.credit) }
    }

    /// The first plan is free each week. Pro is shown once, right after the first "Plan it", the moment it is most wanted.
    private func planIt() {
        guard FreeTier.canPlan(pro: store.pro, plansThisWeek: Planned.thisWeek()) else { paywall = true; return }
        if !store.pro, !proShown { proShown = true; buildAfterPro = true; paywall = true } else { building = true }
    }

    /// What the page leads with: the reason to go, from facts only.
    private var heading: String {
        if let sky, sky.chance != .poor { return "Above the clouds" }
        if let height = gem.height { return "The view from \(height)" }
        return gem.area.map { "\(gem.kind.noun.capitalized) in \($0)" } ?? gem.kind.noun.capitalized
    }

    /// "53 min drive", or nothing when Apple Maps has no way there.
    private var drive: String? {
        if let s = legs?.driveSeconds { return "\(Int((s / 60).rounded(.up))) min drive" }
        return asked || legs != nil ? nil : "Checking the drive…"
    }

    private var report: URL {
        gem.candidate.osm ? URL(string: "https://www.openstreetmap.org/note/new#map=17/\(gem.candidate.latitude)/\(gem.candidate.longitude)")! : gem.mapsLink
    }
}

struct Saved: View {
    @Query(filter: #Predicate<Place> { $0.saved }, sort: \Place.savedAt, order: .reverse) private var saved: [Place]
    @Query(filter: #Predicate<Place> { $0.lastVisit != nil }, sort: \Place.lastVisit, order: .reverse) private var visited: [Place]
    @Environment(\.dismiss) private var dismiss
    var finder: Finder
    var root = false
    @Environment(Store.self) private var store
    @AppStorage("skin") private var skin = Skin.sage.rawValue
    @AppStorage("sounds") private var sounds = true
    @State private var paywall = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Kit.gap) {
                if !root { Button { dismiss() } label: { Image(systemName: "chevron.left").font(Kit.headline).foregroundStyle(Kit.ink) }.buttonStyle(.plain) }
                Text("Saved").kitTitle(34).foregroundStyle(Kit.ink)
                if saved.isEmpty { Text("Places you save appear here.").kitType(.text).foregroundStyle(Kit.muted) }
                grid(saved)
                Text("Been there").kitType(.title).foregroundStyle(Kit.ink).padding(.top, 12)
                if visited.isEmpty { Text("Places you have been appear here.").kitType(.text).foregroundStyle(Kit.muted) }
                grid(visited)
                if root { settings.padding(.top, Spacing.section) }
            }
            .padding(Kit.margin)
        }
        .fadesUnderClock()
        .fadesUnderBar()
        .background(Kit.paper)
        .kitSheet(isPresented: $paywall) { Paywall(shot: nil) }
        .toolbarVisibility(.hidden, for: .navigationBar)
    }

    /// Terrain style and sound. Styles other than Sage are Pro; they change the model, the sky and the dial together.
    private var settings: some View {
        VStack(alignment: .leading, spacing: Spacing.heading) {
            // The way to Pro, now that Discover's header carries only the town and the ask.
            KitButton(text: store.pro ? "Cursive Pro is on" : "Go Pro", style: .quiet) { paywall = true }
            Text("Terrain style").kitType(.heading).foregroundStyle(Kit.ink)
            HRow {
                HStack(spacing: Spacing.x8) {
                    ForEach(Skin.allCases.filter { $0 != .navy }) { s in
                        KitChip(text: s.name, on: Skin.current(pro: store.pro) == s, locked: s.pro && !store.pro) {
                            if s.pro && !store.pro { paywall = true } else { skin = s.rawValue; Haptics.play(.click) }
                        }
                    }
                }
            }
            Toggle("Sounds", isOn: $sounds).kitType(.text).foregroundStyle(Kit.ink).toggleStyle(KitSwitch()).frame(minHeight: Spacing.rowHeight)
            Text("Quiet clicks on the dial and buttons. The mute switch silences them too.").kitType(.secondary).foregroundStyle(Kit.muted)
        }
    }

    private func grid(_ places: [Place]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(places) { p in
                NavigationLink { PlaceView(gem: p.gem, sky: nil, finder: finder) } label: {
                    KitCard(shot: p.gem.shot, title: p.name, subtitle: p.gem.kind.noun.capitalized, height: 220)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
