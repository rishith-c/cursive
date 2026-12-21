import SwiftData
import SwiftUI

/// One place: its photo fills the top and the page takes its colours.
struct PlaceView: View {
    @Environment(Store.self) private var store
    @Environment(\.modelContext) private var context
    var gem: Gem
    var line: String?
    var sky: SkyCall?
    var wish = Wish()
    var finder: Finder
    @State private var paywall = false
    @State private var written: String?
    @State private var plan: Plan?
    @State private var planning = false
    @State private var problem: String?

    var body: some View {
        let place = context.existing(gem)
        HeroPage(shot: gem.shot, title: gem.name, subtitle: [gem.kind.noun.capitalized, gem.area].compactMap { $0 }.joined(separator: " · "),
                 trailing: AnyView(Button {
                     guard store.pro else { paywall = true; return }
                     let p = context.place(for: gem)
                     p.saved.toggle(); p.savedAt = p.saved ? .now : nil
                 } label: { Image(systemName: place?.saved == true ? "bookmark.fill" : "bookmark") }.buttonStyle(Circled()))) {
            VStack(alignment: .leading, spacing: 0) {
                Text(heading).font(Kit.heading(22)).foregroundStyle(Kit.ink)
                Text(written ?? line ?? Line.template(gem)).font(Kit.body).foregroundStyle(Kit.muted).lineSpacing(3).padding(.top, 8)
                VStack(alignment: .leading, spacing: 4) {
                    if let sky { KitFact(icon: "cloud", title: "\(sky.chance.rawValue.capitalized) chance of clouds below", detail: sky.reason) }
                    KitFact(icon: "car", title: "\(gem.distance) away", detail: "Drive time and parking come with the plan")
                    if let place, let last = place.lastVisit {
                        KitFact(icon: "checkmark.circle", title: "Been here \(place.visits.count) time\(place.visits.count == 1 ? "" : "s")",
                                detail: "Last \(last.formatted(date: .abbreviated, time: .omitted))")
                    }
                }
                .padding(.top, 20)
                if let problem { Text(problem).font(Kit.small).foregroundStyle(Kit.muted).padding(.top, 12) }
                VStack(alignment: .leading, spacing: 6) {
                    if let credit = gem.shot?.shortCredit {
                        if let page = gem.shot?.page { Link(credit, destination: page) } else { Text(credit) }
                    }
                    HStack(spacing: 6) {
                        Link("Report a problem", destination: report)
                        if gem.candidate.osm { Text("·"); Text(OSM.credit) }
                    }
                }
                .font(Kit.tiny).foregroundStyle(Kit.muted).lineLimit(1).minimumScaleFactor(0.85).padding(.top, 28).padding(.bottom, 12)
            }
        }
        .safeAreaInset(edge: .bottom) {
            KitActions {
                KitButton(text: "Directions", icon: "location", style: .quiet) { finder.engine.directions(to: gem) }
            } main: {
                KitButton(text: "Plan it", busy: planning) { Task { await makePlan() } }
            }
        }
        .navigationDestination(item: $plan) { PlanView(plan: $0, finder: finder) }
        .kitSheet(isPresented: $paywall) { Paywall() }
        .task { if line == nil { written = await Line.write(gem) } }
    }

    /// The first plan is free each week; the paywall comes right after it, the moment it is most wanted, and never before.
    private func makePlan() async {
        guard FreeTier.canPlan(pro: store.pro, plansThisWeek: Planned.thisWeek()) else { paywall = true; return }
        planning = true; defer { planning = false }
        guard let here = await Here.now() else { problem = "Location is off, so the drive cannot be planned."; return }
        guard let made = await Planner.build(gem, wish: wish, sky: sky, from: here) else { problem = "There is no time left this week for that. Try another day."; return }
        Planned.add(); plan = made
    }

    /// What the page leads with: the reason to go, from facts only.
    private var heading: String {
        if sky != nil { return "Above the clouds" }
        if let height = gem.height { return "The view from \(height)" }
        return gem.area.map { "\(gem.kind.noun.capitalized) in \($0)" } ?? gem.kind.noun.capitalized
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
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Kit.gap) {
                Button { dismiss() } label: { Image(systemName: "chevron.left").font(Kit.headline).foregroundStyle(Kit.ink) }.buttonStyle(.plain)
                Text("Saved").font(Kit.title()).foregroundStyle(Kit.ink)
                if saved.isEmpty { Text("Places you save appear here.").font(Kit.body).foregroundStyle(Kit.muted) }
                grid(saved)
                Text("Been there").font(Kit.title(28)).foregroundStyle(Kit.ink).padding(.top, 12)
                if visited.isEmpty { Text("Places you have been appear here.").font(Kit.body).foregroundStyle(Kit.muted) }
                grid(visited)
            }
            .padding(Kit.margin)
        }
        .background(Kit.paper)
        .toolbarVisibility(.hidden, for: .navigationBar)
    }

    private func grid(_ places: [Place]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(places) { p in
                NavigationLink { PlaceView(gem: p.gem, line: nil, sky: nil, finder: finder) } label: {
                    KitCard(shot: p.gem.shot, title: p.name, subtitle: p.gem.kind.noun.capitalized, height: 220)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
