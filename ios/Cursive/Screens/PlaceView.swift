import SwiftData
import SwiftUI

/// One place: the photo fills the top, stretches when pulled and folds into the header when scrolled.
struct PlaceView: View {
    @Environment(Store.self) private var store
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    var gem: Gem
    var line: String?
    var sky: SkyCall?
    var finder: Finder
    @State private var paywall = false
    @State private var scrolled = 0.0
    @State private var written: String?
    private let hero: CGFloat = 520

    var body: some View {
        let place = context.place(for: gem), tint = Tint(gem.shot)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Photo(shot: gem.shot)
                    .frame(height: hero).frame(maxWidth: .infinity).clipped()
                    .visualEffect { content, proxy in
                        let y = proxy.frame(in: .scrollView(axis: .vertical)).minY
                        return content.scaleEffect(y > 0 ? 1 + y / hero : 1, anchor: .bottom).offset(y: y > 0 ? 0 : -y * 0.35)
                    }
                    .overlay(alignment: .bottom) { LinearGradient(colors: [.clear, tint.deep.opacity(0.9)], startPoint: .center, endPoint: .bottom) }
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(gem.name).font(Kit.title(38)).foregroundStyle(Kit.onPhoto)
                            Text(facts).font(Kit.small.weight(.medium)).foregroundStyle(Kit.onPhoto.opacity(0.9))
                        }
                        .padding(Kit.margin)
                    }
                VStack(alignment: .leading, spacing: Kit.gap) {
                    if let credit = gem.shot?.credit {
                        if let page = gem.shot?.page { Link(credit, destination: page).font(Kit.tiny).foregroundStyle(Kit.muted) }
                        else { Text(credit).font(Kit.tiny).foregroundStyle(Kit.muted) }
                    }
                    Text(written ?? line ?? Line.template(gem)).font(Kit.body).foregroundStyle(Kit.ink)
                    if let sky {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Above the clouds: \(sky.chance.rawValue) chance").font(Kit.headline)
                            Text(sky.reason).font(Kit.small)
                        }
                        .foregroundStyle(Kit.ink).padding(Kit.gap).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Kit.surface.opacity(0.7), in: .rect(cornerRadius: Kit.radius))
                    }
                    KitButton(text: "Directions", icon: "arrow.triangle.turn.up.right.diamond") { finder.engine.directions(to: gem) }
                    HStack(spacing: 10) {
                        ShareLink(item: gem.mapsLink, subject: Text(gem.name), message: Text("\(gem.name), a \(gem.kind.noun) I found with Cursive.")) {
                            Label("Share", systemImage: "square.and.arrow.up").font(Kit.headline).foregroundStyle(Kit.ink)
                                .padding(.horizontal, 20).padding(.vertical, 15)
                                .background(Kit.surface, in: .capsule).overlay(Capsule().strokeBorder(Kit.line))
                        }
                        KitButton(text: place.saved ? "Saved" : "Save", icon: place.saved ? "bookmark.fill" : "bookmark", style: .quiet) {
                            guard store.pro else { paywall = true; return }
                            place.saved.toggle(); place.savedAt = place.saved ? .now : nil
                        }
                    }
                    KitButton(text: "Been there", icon: "checkmark.circle", style: .quiet) { place.visits.append(.now) }
                    if let last = place.visits.last {
                        Text("Been here \(place.visits.count) time\(place.visits.count == 1 ? "" : "s"), last \(last.formatted(date: .abbreviated, time: .omitted)).")
                            .font(Kit.small).foregroundStyle(Kit.muted)
                    }
                    Link("Report a problem", destination: report).font(Kit.small).foregroundStyle(Kit.muted)
                    if gem.candidate.osm { Text(OSM.credit).font(Kit.tiny).foregroundStyle(Kit.muted) }
                }
                .padding(Kit.margin)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(tint.fade)
            }
        }
        .background(Kit.paper)
        .ignoresSafeArea(edges: .top)
        .onScrollGeometryChange(for: Double.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in scrolled = y }
        .overlay(alignment: .top) { header(tint) }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .kitSheet(isPresented: $paywall) { Paywall() }
        .task { if line == nil { written = await Line.write(gem) } }
    }

    private var facts: String { [gem.kind.noun.capitalized, gem.distance, gem.height, gem.area].compactMap { $0 }.joined(separator: " · ") }

    /// Where a wrong place is fixed: OpenStreetMap for its places, Apple Maps for Apple's.
    private var report: URL {
        gem.candidate.osm ? URL(string: "https://www.openstreetmap.org/note/new#map=17/\(gem.candidate.latitude)/\(gem.candidate.longitude)")! : gem.mapsLink
    }

    /// The back button over the photo, then a small title bar once the photo has scrolled away.
    private func header(_ tint: Tint) -> some View {
        let folded = min(1, max(0, (scrolled - hero + 140) / 60))
        return HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").font(Kit.headline).foregroundStyle(folded > 0.5 ? Kit.ink : Kit.onPhoto)
                    .frame(width: 40, height: 40).background(.ultraThinMaterial.opacity(1 - folded), in: .circle)
            }
            .buttonStyle(.plain)
            Text(gem.name).font(Kit.headline).foregroundStyle(Kit.ink).opacity(folded).lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 12).padding(.bottom, 8)
        .background { Rectangle().fill(.regularMaterial).overlay(tint.deep.opacity(0.08)).opacity(folded).ignoresSafeArea(edges: .top) }
    }
}

struct Saved: View {
    @Query(filter: #Predicate<Place> { $0.saved }, sort: \Place.savedAt, order: .reverse) private var saved: [Place]
    @Query(filter: #Predicate<Place> { !$0.visits.isEmpty }, sort: \Place.name) private var visited: [Place]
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
