import SwiftData
import SwiftUI

/// Every outing on this iPhone: what a week, a month or a year adds up to, the days it was made on, the outings, and what
/// was best.
struct HistoryView: View {
    /// Asks the store once more after it could not be read.
    @State private var tries = 0
    enum Period: String, CaseIterable { case week, month, year
        var name: String { switch self { case .week: tr("Week"); case .month: tr("Month"); case .year: tr("Year") } }
        /// Said where it holds nothing.
        var empty: String { switch self { case .week: tr("No outings this week"); case .month: tr("No outings this month"); case .year: tr("No outings this year") } }
        var component: Calendar.Component { switch self { case .week: .weekOfYear; case .month: .month; case .year: .year } }
    }
    /// What it opens on.
    var period = Period.month
    var body: some View { HistoryPage(period: period) { tries += 1 }.id(tries) }

    /// "3 outings · 2,106 ft climbed".
    static func sums(_ t: Outings.Total) -> String {
        (t.count == 1 ? tr("1 outing") : tr("\(t.count) outings")) + (t.climb > 0 ? " · " + tr("\(Say.height(t.climb)) climbed") : "")
    }
}

private struct HistoryPage: View {
    @State var period: HistoryView.Period
    var again: () -> Void
    @Query(Outings.newestFirst) private var all: [Outing]
    /// The outings on the route of the latest one to a place, by the same activity.
    @State private var same: [Run] = []
    @Environment(\.modelContext) private var context

    /// More than this stands on a page of its own, so the records stay within reach.
    private static let most = 6

    var body: some View {
        YouPage(title: tr("History")) {
            if !all.isEmpty { page }
            else if _all.fetchError != nil {
                NothingYet(icon: "exclamationmark", words: tr("History unavailable"))
                KitButton(text: tr("Try again"), style: .quiet, action: again).frame(maxWidth: .infinity)
            } else { NothingYet(icon: "point.topleft.down.to.point.bottomright.curvepath", words: tr("Finish an outing to see it here."), way: .workout) }
        }
        .task(id: all.map(\.id)) { await find() }
    }

    @ViewBuilder private var page: some View {
        let t = Outings(context).total(period.component, now: Clock.now), rows = mine.prefix(Self.most).map { $0.outing }
        Words(all: HistoryView.Period.allCases, chosen: $period) { $0.name }.padding(.top, Spacing.x12)
        Group { if t.count > 0, t.metres == 0 { Reading(value: clock(t.moving)) } else { Reading(value: t.count > 0 ? Say.units.distance(t.metres) : "0", unit: Say.units.short) } }.padding(.top, Spacing.x24)
        Text(t.count > 0 ? HistoryView.sums(t) : period.empty).kitType(.text).foregroundStyle(Kit.soft).monospacedDigit().fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("sums")
        SkyBars(slots: slots, width: period == .week ? 24 : period == .month ? 8 : 16).padding(.horizontal, -Spacing.x4).padding(.top, Spacing.x24).accessibilityHidden(true)
        OutingRows(outings: rows).padding(.top, Spacing.x16)
        VStack(alignment: .leading, spacing: 0) {
            if all.count > rows.count { NavigationLink { AllOutings() } label: { SignRow(icon: "list.bullet", text: tr("All outings"), value: "\(all.count)") }.accessibilityIdentifier("allOutings") }
            if let last = all.first(where: \.placed) { been(last) }
            records
        }
        .padding(.top, Spacing.x24)
    }

    /// The outings of the period, the latest first, each with its day: the date where it was made, as its row says.
    private var mine: [(outing: Outing, day: Date)] {
        let c = Calendar.current
        guard let span = c.dateInterval(of: period.component, for: Clock.now) else { return [] }
        // The latest first: years of outings are not gone through. Two clocks can be more than a day apart.
        return all.prefix { $0.start >= span.start - 2 * 86_400 }.map { ($0, $0.effort.day(c)) }.filter { span.start <= $0.1 && $0.1 < span.end }
    }

    /// The days of the week or the month, or the months of the year, with how far each went.
    private var slots: [SkyBars.Slot] {
        let c = Calendar.current, unit: Calendar.Component = period == .year ? .month : .day
        guard let span = c.dateInterval(of: period.component, for: Clock.now) else { return [] }
        var parts: [(day: Date, outings: [Outing])] = [], from = span.start
        let near = mine
        while from < span.end, let next = c.date(byAdding: unit, value: 1, to: from) {
            let to = c.startOfDay(for: next)   // where the clocks change at midnight a day begins at one
            parts.append((from, near.filter { from <= $0.day && $0.day < to }.map { $0.outing })); from = to
        }
        let far = parts.map { $0.outings.reduce(0) { $0 + $1.metres } }, most = max(1, far.max() ?? 1)
        return parts.indices.map { i in .init(name: name(parts[i].day, i), part: far[i] / most, light: parts[i].outings.max { $0.moving < $1.moving }?.light) }
    }
    private func name(_ day: Date, _ i: Int) -> String? {
        switch period {
        case .week: day.formatted(.dateTime.weekday(.abbreviated))
        case .month: i % 5 == 0 ? "\(i + 1)" : nil
        case .year: day.formatted(.dateTime.month(.narrow))
        }
    }

    /// The best of what was recorded: only where there is something to be better than.
    @ViewBuilder private var records: some View {
        if let kind = all.first?.kind {
            let mine = all.filter { $0.kind == kind }, best = Outings(context).records(kind)
            if same.count > 1, let last = all.first(where: \.placed), let fast = same.map(\.seconds).min() { ValueRow(icon: "timer", name: fastest(last), value: clock(fast)) }
            if mine.count > 1 {
                if let o = best.longest, o.metres > 0 { ValueRow(icon: "arrow.left.and.right", name: longest(kind), value: Say.distance(o.metres)) }
                if let o = best.highest, let climb = o.climb, climb > 0 { ValueRow(icon: "mountain.2", name: tr("Biggest climb"), value: Say.height(climb)) }
            }
        }
    }

    private func fastest(_ o: Outing) -> String {
        let place = o.placeName.bare
        return switch o.kind { case .run: tr("Fastest \(place) run"); case .walk: tr("Fastest \(place) walk"); case .hike: tr("Fastest \(place) hike"); case .ride: tr("Fastest \(place) ride") }
    }
    private func longest(_ kind: OutingKind) -> String {
        switch kind { case .run: tr("Longest run"); case .walk: tr("Longest walk"); case .hike: tr("Longest hike"); case .ride: tr("Longest ride") }
    }

    /// The latest place, how often it was reached, and the way to those visits side by side.
    @ViewBuilder private func been(_ last: Outing) -> some View {
        let times = all.count { $0.placeID == last.placeID && $0.reached }, pair = all.count { $0.placeID == last.placeID && $0.metres > 0 } > 1
        let words = times == 0 ? nil : times == 1 ? tr("You’ve been here once") : tr("You’ve been here \(times) times")
        // One visit has nothing beside it.
        if pair { NavigationLink { CompareView(place: last) } label: { SignRow(icon: "flag", text: last.placeName.bare, value: tr("Compare"), under: words) }.accessibilityIdentifier("compare") }
        else if words != nil { SignRow(icon: "flag", text: last.placeName.bare, under: words, leads: false).accessibilityElement(children: .combine).accessibilityIdentifier("been") }
    }

    /// Reads the recordings made at the latest place and keeps those on its route.
    private func find() async {
        guard let last = all.first(where: \.placed) else { same = []; return }
        let id = last.id, data = Outings(context).at(place: last.placeID).filter { $0.kindName == last.kindName && $0.metres > 0 }.compactMap { $0.track?.run }
        same = await Task.detached { SameWay.groups(data.compactMap { try? Packed.decode(Run.self, from: $0) }).first { $0.contains { $0.id == id } } ?? [] }.value
    }
}

/// Every outing there is, the latest first.
struct AllOutings: View {
    @Query(Outings.newestFirst) private var all: [Outing]
    var body: some View { YouPage(title: tr("All outings"), more: "\(all.count)") { OutingRows(outings: all) } }
}

/// Outings one under the other, with a thin line between two. Each opens.
struct OutingRows: View {
    var outings: [Outing]
    var dated = true
    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(outings) { o in NavigationLink { OutingView(outing: o) } label: { OutingRow(outing: o, dated: dated) }.overlay(alignment: .top) { if o.id != outings.first?.id { Hairline() } } }
        }
    }
}

/// One outing in a list: the way it went, its name and day, how far and how long.
struct OutingRow: View {
    var outing: Outing
    /// On the page of one day the hour says more than the day.
    var dated = true
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let o = outing, large = type.isAccessibilitySize, day = dated ? Say.day(o.start, weekday: false, zone: o.local) : Say.time(o.start, o.local)
        HStack(spacing: Spacing.x16) {
            if !large { WayMark(outing: o).frame(width: 60, height: 60) }
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Text(o.title).font(Self.strong).tracking(-0.55)
                Text(day).kitType(.secondary).foregroundStyle(Kit.muted)
                if large { Text(o.metres > 0 ? "\(Say.distance(o.metres)) · \(clock(o.moving))" : clock(o.moving)).kitType(.text) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !large {
                VStack(alignment: .trailing, spacing: Spacing.x4) {
                    Text(o.metres > 0 ? Say.distance(o.metres) : clock(o.moving)).font(Self.strong).tracking(-0.55)
                    if o.metres > 0 { Text(clock(o.moving)).kitType(.secondary).foregroundStyle(Kit.muted).monospacedDigit() }
                }
                .fixedSize()
            }
            Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
        }
        .foregroundStyle(Kit.ink).padding(.vertical, Spacing.x16).frame(maxWidth: .infinity, minHeight: 104, alignment: .leading).contentShape(.rect)
        .accessibilityElement(children: .combine).accessibilityIdentifier("outing")
    }
    private static let strong = Kit.font("Manrope", 17, 720, .body)
}

/// The way of an outing alone, with a small ring where it began. Without GPS, the sign of what it was.
private struct WayMark: View {
    var outing: Outing
    @State private var way: [Point] = []
    var body: some View {
        Group {
            if outing.metres <= 0 { Image(systemName: outing.kind.icon).font(.system(size: 26, weight: .regular)).foregroundStyle(Kit.deep) }
            else {
                Canvas { ctx, size in
                    let line = RouteShape(way: way).path(in: CGRect(origin: .zero, size: size).insetBy(dx: 6, dy: 6))
                    guard let start = line.cgPath.first else { return }
                    ctx.stroke(line, with: .color(Kit.deep), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    let ring = Path(ellipseIn: CGRect(x: start.x - 4.5, y: start.y - 4.5, width: 9, height: 9))
                    ctx.fill(ring, with: .color(Kit.paper)); ctx.stroke(ring, with: .color(Kit.deep), lineWidth: 2.5)
                }
            }
        }
        .accessibilityHidden(true)
        .task(id: outing.id) { if outing.metres > 0 { way = await outing.walked(160) } }
    }
}

private extension CGPath {
    /// Where it begins.
    var first: CGPoint? {
        var p: CGPoint?
        applyWithBlock { e in if p == nil, e.pointee.type == .moveToPoint { p = e.pointee.points[0] } }
        return p
    }
}

extension Outing {
    /// The way it went, read from its recording beside the main thread.
    @MainActor func trace(_ count: Int = 300) async -> Trace {
        let data = track?.run
        return await Task.detached { data.flatMap { try? Packed.decode(Run.self, from: $0) }.map { Trace($0, $0.way(count)) } ?? Trace(points: []) }.value
    }
    @MainActor func walked(_ count: Int = 300) async -> [Point] { await trace(count).points }
}
