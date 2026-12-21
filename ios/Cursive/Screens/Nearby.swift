import SwiftData
import SwiftUI

/// Placeholder screens: plain SwiftUI until the design arrives.
@MainActor @Observable final class Finder {
    let engine = GemFinder()
    var gems: [Gem] = []
    var lines: [String: String] = [:]
    var photos: [String: UIImage] = [:]
    var state = "Finding gems near you…"
    var radius = 5_000.0
    var kinds = Set(Kind.allCases.filter(\.free))

    func search() async {
        state = "Finding gems near you…"; gems = []
        guard let here = await Here.now() else { state = "Location is off. Turn it on in Settings to find gems near you."; return }
        gems = await engine.find(around: here, radius: radius, kinds: Kind.allCases.filter { kinds.contains($0) })
        state = gems.isEmpty ? "No gems found within \(Int(radius / 1000)) km. Try a wider circle." : ""
        for gem in gems {
            async let line = Line.write(gem)
            async let photo = engine.photo(for: gem)
            lines[gem.id] = await line
            photos[gem.id] = await photo
        }
    }
}

struct Nearby: View {
    @Environment(Store.self) private var store
    @State private var finder = Finder()
    @State private var paywall = false
    @State private var opened = Opened.today()
    @State private var open: Gem?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Within", selection: $finder.radius) {
                        ForEach(store.pro ? FreeTier.proRadii : FreeTier.radii, id: \.self) { Text("\(Int($0 / 1000)) km").tag($0) }
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(Kind.allCases, id: \.self) { kind in
                                let on = finder.kinds.contains(kind)
                                Button { toggle(kind) } label: {
                                    Label(kind.title, systemImage: kind.free || store.pro ? (on ? "checkmark" : "plus") : "lock")
                                }
                                .buttonStyle(.bordered).tint(on ? .accentColor : .secondary)
                            }
                        }
                    }
                }
                if !finder.state.isEmpty { Text(finder.state).foregroundStyle(.secondary) }
                if !store.pro { Text("Free: \(max(0, FreeTier.gemsPerDay - opened.count)) of \(FreeTier.gemsPerDay) gems left today").font(.footnote) }
                ForEach(finder.gems) { gem in
                    let allowed = FreeTier.canOpen(gem.id, pro: store.pro, openedToday: opened)
                    Button {
                        if allowed { Opened.add(gem.id); opened = Opened.today(); open = gem } else { paywall = true }
                    } label: { Row(gem: gem, line: finder.lines[gem.id], photo: finder.photos[gem.id], locked: !allowed) }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle("Hidden gems")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { NavigationLink("Saved") { Saved(finder: finder) } }
                ToolbarItem(placement: .topBarTrailing) { Button(store.pro ? "Pro" : "Go Pro") { paywall = true } }
            }
            .navigationDestination(item: $open) { Detail(gem: $0, finder: finder) }
            .sheet(isPresented: $paywall) { Paywall() }
            .refreshable { await finder.search() }
            .task(id: "\(finder.radius) \(finder.kinds.count) \(store.pro)") { await finder.search() }
        }
    }

    private func toggle(_ kind: Kind) {
        guard kind.free || store.pro else { paywall = true; return }
        if finder.kinds.contains(kind) { if finder.kinds.count > 1 { finder.kinds.remove(kind) } } else { finder.kinds.insert(kind) }
    }
}

struct Row: View {
    var gem: Gem, line: String?, photo: UIImage?, locked = false
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Picture(kind: gem.kind, photo: photo).frame(width: 96, height: 72).clipShape(.rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 4) {
                Text(gem.name).font(.headline)
                Text("\(gem.kind.noun.capitalized) · \(gem.distance)").font(.subheadline).foregroundStyle(.secondary)
                if locked { Label("Unlock with Pro", systemImage: "lock").font(.footnote) }
                else if let line { Text(line).font(.footnote) }
            }
            .blur(radius: locked ? 0 : 0)
        }
    }
}

/// The real photo, or a colour for the kind while there is none.
struct Picture: View {
    var kind: Kind, photo: UIImage?
    var body: some View {
        if let photo { Image(uiImage: photo).resizable().scaledToFill() }
        else {
            let hue = Double(Kind.allCases.firstIndex(of: kind)!) / Double(Kind.allCases.count)
            LinearGradient(colors: [Color(hue: hue, saturation: 0.55, brightness: 0.85), Color(hue: hue + 0.08, saturation: 0.7, brightness: 0.55)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

struct Detail: View {
    @Environment(Store.self) private var store
    @Environment(\.modelContext) private var context
    var gem: Gem, finder: Finder
    @State private var paywall = false
    @State private var line: String?
    @State private var photo: UIImage?

    var body: some View {
        let place = context.place(for: gem)
        List {
            Picture(kind: gem.kind, photo: photo ?? finder.photos[gem.id]).frame(height: 240).listRowInsets(EdgeInsets())
            Section {
                Text("\(gem.kind.noun.capitalized)" + (gem.candidate.metres > 0 ? " · \(gem.distance)" : "") + (gem.area.map { " · \($0)" } ?? ""))
                Text(line ?? finder.lines[gem.id] ?? Line.template(gem))
            }
            Section {
                Button("Directions in Maps", systemImage: "arrow.triangle.turn.up.right.diamond") { finder.engine.directions(to: gem) }
                ShareLink(item: gem.mapsLink, subject: Text(gem.name), message: Text("\(gem.name), a \(gem.kind.noun) I found with Cursive."))
                Button(place.saved ? "Saved" : "Save", systemImage: place.saved ? "bookmark.fill" : "bookmark") {
                    guard store.pro else { paywall = true; return }
                    place.saved.toggle(); place.savedAt = place.saved ? .now : nil
                }
                Button("Been there", systemImage: "checkmark.circle") { place.visits.append(.now) }
                if let last = place.visits.last { Text("Been here \(place.visits.count) time\(place.visits.count == 1 ? "" : "s"), last \(last.formatted(date: .abbreviated, time: .omitted))").foregroundStyle(.secondary) }
            }
        }
        .navigationTitle(gem.name)
        .sheet(isPresented: $paywall) { Paywall() }
        .task {
            if finder.photos[gem.id] == nil { photo = await finder.engine.photo(for: gem) }
            if finder.lines[gem.id] == nil { line = await Line.write(gem) }
        }
    }
}

struct Saved: View {
    @Query(filter: #Predicate<Place> { $0.saved }, sort: \Place.savedAt, order: .reverse) private var saved: [Place]
    @Query(filter: #Predicate<Place> { !$0.visits.isEmpty }, sort: \Place.name) private var visited: [Place]
    var finder: Finder
    var body: some View {
        List {
            Section("Saved") {
                if saved.isEmpty { Text("Gems you save appear here.").foregroundStyle(.secondary) }
                ForEach(saved) { p in NavigationLink(p.name) { Detail(gem: p.gem, finder: finder) } }
            }
            Section("Been there") {
                if visited.isEmpty { Text("Places you have been appear here.").foregroundStyle(.secondary) }
                ForEach(visited) { p in
                    NavigationLink { Detail(gem: p.gem, finder: finder) } label: {
                        LabeledContent(p.name, value: p.visits.last!.formatted(date: .abbreviated, time: .omitted))
                    }
                }
            }
        }
        .navigationTitle("Saved")
    }
}
