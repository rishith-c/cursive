import SwiftData
import SwiftUI

/// One place: its photo fills the top and the page takes its colours.
struct PlaceView: View {
    @Environment(Store.self) private var store
    @Environment(SkyAlerts.self) private var alerts
    @Environment(\.modelContext) private var context
    /// Read for the bookmark, so it fills when the sky switch saves the place.
    @Query(filter: #Predicate<Place> { $0.saved }) private var saved: [Place]
    var gem: Gem
    /// The sharp photo, when the card was opened while only its tiny copy had come.
    @State private var sharp: Shot?
    private var photo: Shot? { sharp ?? gem.shot }
    private var whole: Gem { var g = gem; g.shot = photo; return g }
    var sky: SkyCall?
    var wish = Wish()
    var finder: Finder
    @State private var paywall = false
    @State private var building = false
    @State private var exploring = false
    /// The drive there and the car park, once Apple Maps has answered; `asked` when it has, with or without them.
    @State private var legs: Legs?
    @State private var asked = false

    var body: some View {
        let place = context.existing(gem)
        HeroPage(shot: photo, title: gem.name, subtitle: [gem.kind.noun.capitalized, gem.area].compactMap { $0 }.joined(separator: " · "),
                 trailing: AnyView(HStack(spacing: Spacing.x8) {
                     // The relief is the photo here; this opens it in 3D to turn.
                     if gem.shot?.source == .terrain {
                         Button { exploring = true } label: { Image(systemName: "rotate.3d") }.buttonStyle(Circled()).accessibilityLabel("Turn the 3D model")
                     }
                     Button {
                         let p = context.place(for: gem)
                         p.saved.toggle(); p.savedAt = p.saved ? .now : nil
                         // A place that is not kept is not watched: its switch could not be found again.
                         if !p.saved { alerts.unwatch(gem.id, pro: store.pro) }
                     } label: { Image(systemName: saved.contains { $0.id == gem.id } ? "bookmark.fill" : "bookmark") }.buttonStyle(Circled())
                 })) {
            VStack(alignment: .leading, spacing: 0) {
                Text(heading).kitType(.heading).foregroundStyle(Kit.ink)
                if let facts = Line.why(gem, sky: sky) { Text(facts).kitType(.text).foregroundStyle(Kit.ink).lineHeight(.text).padding(.top, 8) }
                if let sky { KitFact(icon: "cloud", title: sky.chance.cloudsBelow, detail: sky.reason).padding(.top, 24) }
                SkySwitch(gem: whole).padding(.top, Spacing.x16)
                VStack(alignment: .leading, spacing: 4) {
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
        .task { if gem.shot?.waiting ?? false { sharp = await Photos.fetch(gem.candidate, width: 960) } }
        .kitSheet(isPresented: $paywall) { Paywall(shot: photo) }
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
        if let credit = photo?.shortCredit {
            if let page = photo?.page { Link(destination: page) { Text(credit).multilineTextAlignment(.leading).frame(minHeight: 44).contentShape([.interaction, .accessibility], .rect) } } else { Text(credit) }
            if dots { Text("·") }
        }
        Link(destination: report) { Text("Report a problem").frame(minHeight: 44).contentShape([.interaction, .accessibility], .rect) }
        if gem.candidate.osm { if dots { Text("·") }; Text(PlacesAPI.credit) }
    }

    /// The first plan is free each week; the second shows Pro.
    private func planIt() {
        guard FreeTier.canPlan(pro: store.pro, plansThisWeek: Planned.thisWeek()) else { paywall = true; return }
        building = true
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
