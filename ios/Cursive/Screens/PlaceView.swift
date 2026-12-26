import SwiftData
import SwiftUI

/// One place: its photo fills the top and the page takes its colours.
struct PlaceView: View {
    @Environment(Store.self) private var store
    @Environment(SkyAlerts.self) private var alerts
    @Environment(\.displayScale) private var scale
    @Environment(\.modelContext) private var context
    /// Read for the bookmark, so it fills when the sky switch saves the place.
    @Query(filter: #Predicate<Place> { $0.saved }) private var saved: [Place]
    var gem: Gem
    /// The photo at the width of the screen, once it is here.
    @State private var sharp: Shot?
    private var photo: Shot? { sharp ?? gem.shot }
    private var whole: Gem { var g = gem; g.shot = photo; return g }
    var sky: SkyCall?
    var wish = Wish()
    var finder: Finder
    @State private var paywall = false
    @State private var building = false
    @State private var exploring = false
    /// The drive there and the car park, once Apple Maps has answered.
    @State private var legs: Legs?
    /// The forecast for the light of the coming day; none when the sky cannot be reached.
    @State private var hours: [SkyHour] = []
    /// The one place whose light is free to slide.
    @AppStorage("lightPlace") private var lightPlace = ""

    var body: some View {
        let place = context.existing(gem)
        HeroPage(shot: photo, title: gem.name, subtitle: [gem.kind.noun.capitalized, gem.area].compactMap { $0 }.joined(separator: " · "), height: 316,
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
                // The sky first, in the words the plan uses; then the switch; then the way there (A27).
                if let sky {
                    VStack(alignment: .leading, spacing: Spacing.x4) {
                        if sky.chance != .poor, let hour = sky.hour { Text(hour.formatted(.dateTime.weekday(.wide).hour().minute())).kitType(.text, 600) }
                        Text(sky.chance.cloudsBelow + ".").kitType(.text)
                    }
                    .foregroundStyle(Kit.ink).padding(.bottom, Spacing.x24)
                }
                SkySwitch(gem: whole)
                if let facts = Line.why(gem, sky: sky) { Text(facts).kitType(.text).foregroundStyle(Kit.ink).lineHeight(.text).padding(.top, Spacing.x24) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(["\(gem.distance) away", drive].compactMap { $0 }.joined(separator: " · ")).kitType(.text, 600).foregroundStyle(Kit.ink)
                    if let park = legs?.parkingName { KitFact(icon: "parkingsign", title: "Parking nearby", detail: park) }
                    if let place, let last = place.lastVisit {
                        KitFact(icon: "checkmark.circle", title: "Been here \(place.visits.count) time\(place.visits.count == 1 ? "" : "s")",
                                detail: "Last \(last.formatted(date: .abbreviated, time: .omitted))")
                    }
                }
                .padding(.top, Spacing.x16)
                VStack(alignment: .leading, spacing: Spacing.x16) {
                    Text("The light on \(lightOpens.formatted(.dateTime.weekday(.wide)))").kitType(.heading).foregroundStyle(Kit.ink).accessibilityAddTraits(.isHeader)
                    DayLand(place: Point(lat: gem.candidate.latitude, lon: gem.candidate.longitude), opens: lightOpens, hours: hours, height: 300,
                            unlock: FreeTier.canSlide(pro: store.pro, place: gem.id, first: lightPlace) ? nil : { paywall = true }) { if lightPlace.isEmpty, !store.pro { lightPlace = gem.id } }
                        .id(lightOpens)
                        // The sky starts out of the paper, with no hard edge.
                        .overlay(alignment: .top) { LinearGradient(colors: [Kit.paper, Kit.paper.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x32).allowsHitTesting(false).accessibilityHidden(true) }
                        .padding(.horizontal, -Kit.margin)
                }
                .padding(.top, Spacing.x32)
                // Credits and the report link: one quiet line, or a line each where they do not fit; every link a full
                // tap target.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.x8) { credits(dots: true) }.lineLimit(1)
                    VStack(alignment: .leading, spacing: 0) { credits(dots: false) }
                }
                .kitType(.fine).foregroundStyle(Kit.muted)
                .padding(.top, Spacing.x16)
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
        .task { hours = (try? await Sky.live.hours(at: gem.coordinate)) ?? [] }
        .kitSheet(isPresented: $paywall) { Paywall(shot: photo) }
        .task {
            if let here = await Here.now() {
                var found = await Planner.travel(to: gem, from: here)
                legs = found
                found.parkingName = await Planner.parking(for: gem, found)
                legs = found
            }
        }
        .task {
            #if DEBUG
            if ["sky", "builder", "ticket", "invite"].contains(Dump.screen) { building = true }
            #endif
        }
    }

    /// The sky's best hour while it is still to come, else tomorrow's sunrise.
    private var lightOpens: Date {
        if let sky, sky.chance != .poor, let hour = sky.hour, hour > Clock.now { return hour }
        let day = Calendar.current.date(byAdding: .day, value: 1, to: Clock.now)!
        return Sun.crossings(-0.833, on: day, lat: gem.candidate.latitude, lon: gem.candidate.longitude, calendar: .current).rise ?? Calendar.current.startOfDay(for: day) + 12 * 3_600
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

    /// "53 min drive"; nothing until Apple Maps answers, or when it has no way there. Never broken in two at the largest text.
    private var drive: String? { legs?.driveSeconds.map { "\(Int(($0 / 60).rounded(.up)))\u{00A0}min\u{00A0}drive" } }

    private var report: URL {
        gem.candidate.osm ? URL(string: "https://www.openstreetmap.org/note/new#map=17/\(gem.candidate.latitude)/\(gem.candidate.longitude)")! : gem.mapsLink
    }
}
