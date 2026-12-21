import SwiftData
import SwiftUI

/// Every outing on this iPhone (A19 memory, option 1): the latest route on its land, the totals, what is fastest, the list.
struct HistoryView: View {
    @Query(Outings.newestFirst) private var all: [Outing]
    @State private var period = Period.week
    /// The outings on the latest one's route, by the same activity.
    @State private var same: [Run] = []
    @Environment(\.goHome) private var goHome
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.modelContext) private var context

    enum Period: String, CaseIterable { case week, month, year
        var component: Calendar.Component { switch self { case .week: .weekOfYear; case .month: .month; case .year: .year } }
    }

    var body: some View {
        if let last = all.first { list(last) } else { HistoryEmpty() }
    }

    private func list(_ last: Outing) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                HistoryTop()
                if last.metres > 0 {
                    NavigationLink { OutingView(outing: last) } label: { RouteCard(outing: last).frame(height: 180) }
                        .buttonStyle(Pressed()).accessibilityLabel("\(last.placeName), \(Say.day(last.start)). Open").padding(.top, Spacing.x16)
                }
                latest(last).padding(.top, Spacing.x16)
                Words(all: Period.allCases, chosen: $period) { $0.rawValue.capitalized }.padding(.top, Spacing.x16)
                total
                records(last)
                Text("All outings").kitType(.heading).padding(.top, Spacing.x24).padding(.bottom, Spacing.x4).accessibilityAddTraits(.isHeader)
                ForEach(all) { o in
                    if o.id != last.id { Divider().overlay(Kit.line) }
                    NavigationLink { OutingView(outing: o) } label: { OutingRow(outing: o) }.buttonStyle(.plain)
                }
            }
            .foregroundStyle(Kit.ink).padding(Kit.margin)
        }
        .fadesUnderClock()
        .fadesUnderBar()
        .background(Kit.paper)
        // A page of the You tab: it keeps the bar. You leads back to the tab's first page.
        .floatingBar(fade: Spacing.x32) { TabBar(tab: Binding { .you } set: { goHome($0) }) }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .task(id: all.map(\.id)) { await find(last) }
    }

    private func latest(_ last: Outing) -> some View {
        let been = all.count { $0.placeID == last.placeID && $0.reached }
        let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x4)) : AnyLayout(HStackLayout(spacing: Spacing.x12))
        return row {
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Text(last.placeName).kitType(.heading)
                if been > 0 { Text(been == 1 ? "You’ve been here once" : "You’ve been here \(been) times").kitType(.secondary).accessibilityIdentifier("been") }
            }
            if !type.isAccessibilitySize { Spacer(minLength: 0) }
            // One visit has nothing beside it.
            if all.count(where: { $0.placeID == last.placeID && $0.metres > 0 }) > 1 {
                NavigationLink { CompareView(place: last) } label: { HStack(spacing: Spacing.x8) { Text("Compare"); Image(systemName: "chevron.right") }.kitType(.text, 550).frame(minHeight: 48).contentShape(.rect) }.buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder private var total: some View {
        let t = Outings(context).total(period.component, now: Clock.now)
        if t.count > 0 {
            Reading(value: Say.units.distance(t.metres), unit: Say.units.short, size: 48).padding(.top, Spacing.x8)
            Text(Self.sums(t)).kitType(.secondary).accessibilityIdentifier("sums")
        } else { Text("No outings this \(period.rawValue)").kitType(.text).padding(.top, Spacing.x12).accessibilityIdentifier("sums") }
    }
    /// "3 outings · 2,106 ft climbed".
    static func sums(_ t: Outings.Total) -> String {
        "\(t.count) outing\(t.count == 1 ? "" : "s")" + (t.climb > 0 ? " · \(Say.height(t.climb)) climbed" : "")
    }

    /// The best of what was recorded: only where there is something to be better than.
    @ViewBuilder private func records(_ last: Outing) -> some View {
        let kind = last.kind, mine = all.filter { $0.kind == kind }, best = Outings(context).records(kind)
        VStack(alignment: .leading, spacing: Spacing.x8) {
            if same.count > 1, let fast = same.map(\.seconds).min() { flag("Fastest \(last.placeName) \(kind.rawValue) · \(clock(fast))") }
            if mine.count > 1 {
                if let o = best.longest { flag("Longest \(kind.rawValue) · \(Say.distance(o.metres))") }
                if let o = best.highest, let climb = o.climb { flag("Biggest climb · \(Say.height(climb))") }
            }
        }
        .padding(.top, Spacing.x16)
    }
    private func flag(_ words: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.x8) { Image(systemName: "flag").accessibilityHidden(true); Text(words) }.kitType(.text)
    }

    /// Reads the recordings made at the latest place and keeps those on its route.
    private func find(_ last: Outing) async {
        let id = last.id, data = Outings(context).at(place: last.placeID).filter { $0.kindName == last.kindName && $0.metres > 0 }.compactMap { $0.track?.run }
        same = await Task.detached { SameWay.groups(data.compactMap { try? Packed.decode(Run.self, from: $0) }).first { $0.contains { $0.id == id } } ?? [] }.value
    }
}

private struct HistoryTop: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Button { dismiss() } label: { Image(systemName: "chevron.left").font(Kit.headline).frame(width: 44, height: 44, alignment: .leading).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel("Back")
        Text("History").kitType(.title).accessibilityAddTraits(.isHeader)
    }
}

/// Before the first outing. The land is of the next place planned; with nothing planned there is none.
private struct HistoryEmpty: View {
    @Environment(\.goHome) private var goHome
    private let next = PlanStore.upcoming(Clock.now).first
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HistoryTop()
                if let next {
                    LandView(place: Point(lat: next.lat, lon: next.lon), light: LandLight(at: next.moment, lat: next.lat, lon: next.lon),
                             planned: next.walk.map { Point(lat: $0[0], lon: $0[1]) }, picked: .constant(nil), room: .init(y: 0.4...0.7), touch: false)
                        .mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2), .init(color: .black, location: 0.7), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
                        .frame(height: 316).padding(.horizontal, -Kit.margin).padding(.top, Spacing.x32).accessibilityHidden(true)
                }
                Text("Your first route").kitType(.heading).padding(.top, Spacing.x32)
                Text("Finish a hike, run or ride to see the ground you covered and replay each climb.").kitType(.text).lineHeight(.text).padding(.top, Spacing.x12)
            }
            .foregroundStyle(Kit.ink).padding(Kit.margin).frame(maxWidth: .infinity, alignment: .leading)
        }
        .fadesUnderClock()
        .background(Kit.paper)
        .actionBar {} main: { KitButton(text: "Find a place") { goHome(.discover) } }
        .toolbarVisibility(.hidden, for: .navigationBar)
    }
}

/// One outing in the list.
private struct OutingRow: View {
    var outing: Outing
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let o = outing, numbers = o.metres > 0 ? "\(Say.distance(o.metres)) · \(clock(o.moving))" : "\(clock(o.elapsed)) · no GPS"
        let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x4)) : AnyLayout(HStackLayout(spacing: 0))
        row {
            if !type.isAccessibilitySize { OutingPicture(outing: o, side: 56) }
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Text(o.placeName).kitType(.text, 550).lineLimit(type.isAccessibilitySize ? 3 : 1)
                Text("\(o.kind.rawValue.capitalized) · \(numbers)").kitType(.secondary).monospacedDigit()
            }
            if !type.isAccessibilitySize { Spacer(minLength: Spacing.x12) }
            Text(Say.day(o.start, weekday: false)).kitType(.secondary)
        }
        .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, minHeight: 72, alignment: .leading).contentShape(.rect)
        .accessibilityElement(children: .combine).accessibilityIdentifier("outing")
    }
}

/// An outing's route on its land, as a picture that opens something. Paper with the route where the land is not known.
struct RouteCard: View {
    var outing: Outing
    @State private var way: [Point] = []
    var body: some View {
        let o = outing
        ZStack {
            Kit.control
            if way.count > 1 {
                LandView(place: Point(lat: o.latitude, lon: o.longitude), light: LandLight(at: o.end, lat: o.latitude, lon: o.longitude),
                         walked: way, picked: .constant(nil), room: .init(x: 0.08...0.86, y: 0.36...0.78), touch: false)
            }
        }
        .clipShape(.rect(cornerRadius: Kit.radius)).contentShape(.rect(cornerRadius: Kit.radius))
        .allowsHitTesting(false).accessibilityHidden(true)
        .task(id: o.id) { way = o.run.map { r in r.way().compactMap { r.samples[$0].point } } ?? [] }
    }
}
