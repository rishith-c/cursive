import SwiftData
import SwiftUI

/// One place: its photo fills the top and the page takes its colours.
struct PlaceView: View {
    @Environment(Store.self) private var store
    @Environment(\.displayScale) private var scale
    @Environment(\.modelContext) private var context
    var gem: Gem
    /// The photo at the width of the screen, once it is here.
    @State private var sharp: Shot?
    private var photo: Shot? { sharp ?? gem.shot }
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
        HeroPage(shot: photo, title: gem.name, subtitle: [gem.kind.noun.capitalized, gem.area].compactMap { $0 }.joined(separator: " · "),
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
        // The card's photo is as wide as the card: this page asks for one as wide as the screen.
        .task { if let s = await Photos.fetch(gem.candidate, width: Photos.width(for: 393, scale: scale)) { sharp = s } }
        .kitSheet(isPresented: $paywall, onDismiss: { if buildAfterPro { buildAfterPro = false; building = true } }) { Paywall(shot: photo) }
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
