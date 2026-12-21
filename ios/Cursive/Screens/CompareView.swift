import SwiftUI

/// Visits to one place side by side (A22): where time was gained and lost between two on the same recorded route. Visits on
/// different routes are listed with their time and distance and never ranked.
struct CompareView: View {
    var place: Outing
    @State private var visits: [Visit]?
    /// The visits on one route, newest first, and the rest.
    @State private var ranking: Ranking?
    @State private var chosen: UUID?
    @State private var before: Int?
    @State private var splits = false
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var type

    struct Visit: Identifiable { var id: UUID, start: Date, kind: OutingKind, elapsed: Double, metres: Double, moving: Double, outing: Outing, run: Run? }

    var body: some View {
        let visit = visits?.first { $0.id == chosen }, run = visit?.run
        LandPage {
            ZStack {
                Kit.paper
                if let run {
                    LandView(place: Point(lat: place.latitude, lon: place.longitude), light: LandLight(at: run.start + run.elapsed, lat: place.latitude, lon: place.longitude),
                             walked: run.way().compactMap { run.samples[$0].point }, picked: .constant(nil), room: .init(y: type.isAccessibilitySize ? 0.5...0.8 : 0.34...0.74), slides: false)
                }
            }
        } content: {
            if let visits {
                top(visits)
                if let ranking {
                    let same = ranking.runs.map(\.id), rest = visits.filter { !same.contains($0.id) }
                    VStack(spacing: 0) {
                        ForEach(Array(ranking.runs.enumerated()), id: \.element.id) { i, r in
                            if i > 0 { Divider().overlay(Kit.line) }
                            if let v = visits.first(where: { $0.id == r.id }) { row(v, ranking.note(i)) }
                        }
                    }
                    .padding(.vertical, Spacing.x12)
                    difference(ranking)
                    if !rest.isEmpty {
                        Text("Other visits").kitType(.heading).padding(.top, Spacing.x32).accessibilityAddTraits(.isHeader)
                        list(rest)
                    }
                } else { list(visits).padding(.top, Spacing.x12) }
            }
        }
        .navigationDestination(isPresented: $splits) { if let run { SplitsView(run: run, place: Point(lat: place.latitude, lon: place.longitude), name: place.placeName) } }
        .task { if visits == nil { await read() } }
    }

    private func top(_ visits: [Visit]) -> some View {
        let kind = ranking.flatMap { OutingKind(rawValue: $0.runs[0].mode) }?.rawValue ?? ""
        let words = ranking.map { "\($0.runs.count) \(kind)s on the same \(Say.distance($0.runs[$0.best].metres)) route" } ?? "\(visits.count) visits\(visits.allSatisfy { $0.run != nil } ? " on different routes" : ", no two on the same recorded route")"
        let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.x12))
        return VStack(alignment: .leading, spacing: Spacing.x4) {
            row {
                Text(place.placeName).kitType(.title).lineLimit(2).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                if !type.isAccessibilitySize { Spacer(minLength: 0) }
                if let v = visits.first(where: { $0.id == chosen }) {
                    Button { splits = true } label: { HStack(spacing: Spacing.x8) { Text("Splits"); Image(systemName: "chevron.right") }.kitType(.text, 550).frame(minHeight: 44).contentShape(.rect) }
                        .buttonStyle(.plain).accessibilityLabel("Splits of \(Say.day(v.start, weekday: false))")
                }
            }
            Text(words).kitType(.text).accessibilityIdentifier("comparing")
        }
    }

    private func list(_ all: [Visit]) -> some View {
        VStack(spacing: 0) {
            ForEach(all) { v in
                if v.id != all.first?.id { Divider().overlay(Kit.line) }
                row(v, v.run == nil ? "\(v.kind.rawValue.capitalized) · no GPS" : "\(v.kind.rawValue.capitalized) · \(Say.distance(v.metres))")
            }
        }
    }
    @ViewBuilder private func row(_ v: Visit, _ note: String) -> some View {
        let on = v.id == chosen
        let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x4)) : AnyLayout(HStackLayout(spacing: 0))
        let words = row {
            if !type.isAccessibilitySize { OutingPicture(outing: v.outing, side: 48) }
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Text(Say.day(v.start, weekday: false)).kitType(.text, on ? 700 : 550)
                Text(note).kitType(.secondary)
            }
            if !type.isAccessibilitySize { Spacer(minLength: Spacing.x12) }
            VStack(alignment: type.isAccessibilitySize ? .leading : .trailing, spacing: Spacing.x4) {
                Text(clock(v.run == nil ? v.elapsed : v.moving)).kitType(.text, on ? 700 : 550).monospacedDigit()
                Text(v.run == nil ? "elapsed" : "moving").kitType(.secondary)
            }
        }
        .foregroundStyle(Kit.ink).padding(.vertical, Spacing.x8).frame(maxWidth: .infinity, minHeight: 72, alignment: .leading).contentShape(.rect)
        .inkBar(on).accessibilityElement(children: .combine).accessibilityIdentifier("visit")
        // Without a track there is nothing to look at or to set beside another.
        if v.run == nil { words } else { Button { choose(v) } label: { words }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []) }
    }

    // MARK: The difference

    @ViewBuilder private func difference(_ r: Ranking) -> some View {
        let i = r.runs.firstIndex { $0.id == chosen } ?? r.best, other = r.runs[r.partner(i, before: before)], best = r.runs[r.best]
        let unit = Say.units.metres, parts = SameWay.stretches(best, other, unit: unit), most = parts.filter(\.recorded).map { abs($0.gained) }.max() ?? 0
        let lost = parts.contains { $0.recorded && $0.gained < 0 }, days = "\(Say.day(best.start, weekday: false)) vs \(Say.day(other.start, weekday: false))"
        VStack(alignment: .leading, spacing: Spacing.x8) {
            Text(lost ? "Time gained and lost on \(days)" : most == 0 ? days : "Time gained on \(days)").kitType(.text, 650).accessibilityIdentifier("versus")
            ForEach(Array(parts.enumerated()), id: \.offset) { k, s in
                let words = !s.recorded ? "Not recorded on both" : s.gained == 0 ? "No difference" : Ranking.words(abs(s.gained)) + (lost ? s.gained < 0 ? " lost" : " gained" : "")
                GainRow(name: Say.split(k, Split(metres: s.metres, seconds: 0)), words: words, share: s.recorded && most > 0 ? Double(s.gained) / Double(most) : 0)
            }
            if let words = Ranking.sentence(parts, unit: unit, called: Say.units == .miles ? "mile" : "kilometre") { Text(words).kitType(.text).padding(.top, Spacing.x4).accessibilityIdentifier("change") }
        }
    }

    private func choose(_ v: Visit) {
        guard v.id != chosen else { return }
        if let r = ranking, let i = r.runs.firstIndex(where: { $0.id == chosen }) { before = r.partner(i, before: before) }
        chosen = v.id; Haptics.play(.tick)
    }

    private func read() async {
        let all = Outings(context).at(place: place.placeID), data = all.map { $0.metres > 0 ? $0.track?.run : nil }, mine = place.id
        let (runs, groups) = await Task.detached {
            let runs = data.map { $0.flatMap { try? Packed.decode(Run.self, from: $0) }.flatMap { $0.route.count > 1 ? $0 : nil } }
            return (runs, SameWay.groups(runs.compactMap { $0 }))
        }.value
        let found = zip(all, runs).map { Visit(id: $0.id, start: $0.start, kind: $0.kind, elapsed: $0.elapsed, metres: $0.metres, moving: $0.moving, outing: $0, run: $1) }
        // The route this was opened from, if it was gone more than once; otherwise the one gone most.
        let r = (groups.first { $0.count > 1 && $0.contains { $0.id == mine } } ?? groups.first).flatMap { Ranking($0) }
        ranking = r
        // Something to look at first: this visit set against the best, or the best against the latest other.
        chosen = r.map { r in (r.runs[0].id == r.runs[r.best].id ? r.runs[1] : r.runs[0]).id } ?? found.first { $0.run != nil }?.id
        visits = found
    }
}

/// One outing's splits (A22): each with its moving time, pace and climb; the one looked at in orange on the land.
struct SplitsView: View {
    let run: Run, place: Point, name: String
    private let way: [Int], profile: [(index: Int, x: Double, y: Double)], splits: [Split], climbs: [Int]?, kind: OutingKind
    @State private var picked: Int?
    @Environment(\.dynamicTypeSize) private var type

    init(run: Run, place: Point, name: String) {
        self.run = run; self.place = place; self.name = name
        way = run.way(); profile = run.profile(); splits = run.splits(Say.units.metres); climbs = run.climbs(Say.units.metres, Say.units)
        kind = OutingKind(rawValue: run.mode) ?? .hike
        _picked = State(initialValue: Self.middle(of: splits.count - 1, run, way))
    }
    /// The place on `way` halfway along a split.
    private static func middle(of i: Int, _ run: Run, _ way: [Int]) -> Int? {
        guard i >= 0 else { return nil }
        let r = run.range(ofSplit: i, Say.units.metres), d = (run.samples[r.lowerBound].d + run.samples[r.upperBound].d) / 2
        return way.indices.min { abs(run.samples[way[$0]].d - d) < abs(run.samples[way[$1]].d - d) }
    }

    var body: some View {
        let at = way[min(picked ?? way.count - 1, way.count - 1)], spot = run.spot(at)
        let active = max(0, min(Int(spot.metres / Say.units.metres), splits.count - 1))
        let part = splits.isEmpty ? nil : run.range(ofSplit: active, Say.units.metres)
        let there = ["\(Say.distance(spot.metres))", "\(clock(spot.moving)) moving", spot.height.map { "\(Say.height($0)) high" }].compactMap { $0 }.joined(separator: " · ")
        LandPage {
            LandView(place: place, light: LandLight(at: run.start + run.elapsed, lat: place.lat, lon: place.lon), walked: way.compactMap { run.samples[$0].point }, picked: $picked,
                     part: part.map { near($0.lowerBound)...near($0.upperBound) }, room: .init(y: type.isAccessibilitySize ? 0.5...0.8 : 0.34...0.74), words: there)
        } content: {
            Text("Splits").kitType(.title).accessibilityAddTraits(.isHeader)
            Text("\(name) · \(Say.day(run.start, weekday: false)) · \(Say.distance(run.metres)) \(run.mode)").kitType(.text).padding(.top, Spacing.x4)
            if profile.count > 2 { HeightLine(points: profile, at: Binding { at } set: { i in picked = i.map(near) }, part: part, words: there).padding(.top, Spacing.x24) }
            Text(there).kitType(.secondary, 550).monospacedDigit().padding(.top, Spacing.x8).padding(.bottom, Spacing.x16).accessibilityIdentifier("spot")
            SplitLine(cells: heads, head: true)
            ForEach(Array(splits.enumerated()), id: \.offset) { i, s in
                Divider().overlay(Kit.line)
                Button { picked = Self.middle(of: i, run, way); Haptics.play(.tick) } label: {
                    SplitLine(heads: heads, cells: [Say.split(i, s), clock(Double(s.seconds)), rate(Double(s.seconds) / s.metres), climbs.map { climb($0[i]) }], on: i == active).inkBar(i == active)
                }
                .buttonStyle(.plain).accessibilityAddTraits(i == active ? .isSelected : []).accessibilityIdentifier("split")
            }
            Rectangle().fill(Kit.ink).frame(height: 1).padding(.top, Spacing.x12)
            SplitLine(heads: heads, cells: ["Total", clock(run.seconds), run.pace.map(rate) ?? "", climbs.map { climb($0.reduce(0, +)) }]).accessibilityIdentifier("total")
        }
    }
    private var heads: [String?] { ["Distance", "Moving", kind == .ride ? Say.speedUnit : "Pace /\(Say.units.short)", climbs == nil ? nil : "Climb"] }
    private func near(_ sample: Int) -> Int { way.indices.min { abs(way[$0] - sample) < abs(way[$1] - sample) } ?? 0 }
    private func rate(_ p: Double) -> String { kind == .ride ? Say.speed(p) : Say.units.pace(p) }
    private func climb(_ n: Int) -> String { "\(n.formatted()) \(Say.units.climb)" }
}
