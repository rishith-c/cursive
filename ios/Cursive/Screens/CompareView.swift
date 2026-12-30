import SwiftUI

/// Visits to one place side by side (A22): where time was gained and lost between two on the same recorded route. Visits on
/// different routes are listed with their time and distance, and never ranked.
struct CompareView: View {
    var place: Outing
    @State private var visits: [Visit]?
    /// The visits on one route, newest first, and the rest.
    @State private var ranking: Ranking?
    @State private var chosen: UUID?
    @State private var before: Int?
    @State private var splits = false
    @State private var eye = WorldEye()
    @State private var whole = false
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var type

    struct Visit: Identifiable { var id: UUID, start: Date, kind: OutingKind, elapsed: Double, metres: Double, moving: Double, outing: Outing, run: Run? }

    var body: some View {
        let visit = visits?.first { $0.id == chosen }, run = visit?.run
        LandPage {
            ZStack {
                Kit.paper
                if let run { land(run).overlay { if !eye.failed { Evening() } } }
            }
        } signs: {
            BackSign()
            Spacer(minLength: 0)
            if eye.held { WorldSign(eye: eye) }
            if run != nil { WholeSign(open: $whole) }
            if let visit { RoundSign("list.bullet", tr("Splits of \(Say.day(visit.start, weekday: false, zone: visit.outing.local))")) { splits = true } }
        } content: {
            if let visits {
                top(visits)
                if let ranking {
                    let same = ranking.runs.map(\.id), rest = visits.filter { !same.contains($0.id) }
                    VStack(spacing: 0) {
                        ForEach(Array(ranking.runs.enumerated()), id: \.element.id) { i, r in
                            if let v = visits.first(where: { $0.id == r.id }) { row(v, ranking.note(i), best: i == ranking.best) }
                        }
                    }
                    .padding(.top, Spacing.x16)
                    difference(ranking).padding(.top, Spacing.x24)
                    if !rest.isEmpty {
                        PartHead(tr("Other visits")).padding(.top, Spacing.x32)
                        list(rest)
                    }
                } else { list(visits).padding(.top, Spacing.x16) }
            }
        }
        .onLand(eye)
        .fullScreenCover(isPresented: $whole) { if let visit, let run { WholeWorld { land(run).whole($0, foot: $1) } foot: { WholeWords(name: place.placeName.bare, there: Say.day(visit.start, weekday: false, zone: visit.outing.local), eye: $0) } } }
        .navigationDestination(isPresented: $splits) { if let run { SplitsView(run: run, place: Point(lat: place.latitude, lon: place.longitude), name: place.placeName.bare) } }
        .task { if visits == nil { await read() } }
    }

    private func land(_ run: Run) -> World {
        let trace = Trace(run, run.way())
        return World(eye: eye, walked: trace.points, place: Point(lat: place.latitude, lon: place.longitude), heights: trace.heights, room: World.room(large: type.isAccessibilitySize), foot: Shore.foot)
    }

    private func top(_ visits: [Visit]) -> some View {
        let words = ranking.map { Self.same($0) } ?? (visits.allSatisfy { $0.run != nil } ? tr("\(visits.count) visits on different routes") : tr("\(visits.count) visits, no two on the same recorded route"))
        return VStack(alignment: .leading, spacing: Spacing.x4) {
            Text(place.placeName.bare).kitTitle().lineLimit(2).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
            Text(words).kitType(.secondary).foregroundStyle(Kit.muted).accessibilityIdentifier("comparing")
        }
    }

    private static func same(_ r: Ranking) -> String {
        let n = r.runs.count, far = Say.distance(r.runs[r.best].metres)
        return switch OutingKind(rawValue: r.runs[0].mode) ?? .hike {
        case .run: tr("\(n) runs on the same \(far) route")
        case .walk: tr("\(n) walks on the same \(far) route")
        case .hike: tr("\(n) hikes on the same \(far) route")
        case .ride: tr("\(n) rides on the same \(far) route")
        }
    }

    private func list(_ all: [Visit]) -> some View {
        VStack(spacing: 0) {
            ForEach(all) { v in
                row(v, "\(v.kind.name) · \(v.run == nil ? tr("no GPS") : Say.distance(v.metres))")
            }
        }
    }
    /// A visit: its picture with a ring round the one on the land, its day, how it compares, and its time.
    @ViewBuilder private func row(_ v: Visit, _ note: String, best: Bool = false) -> some View {
        let on = v.id == chosen, large = type.isAccessibilitySize
        let words = (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x4)) : AnyLayout(HStackLayout(spacing: 0))) {
            if !large { VisitPicture(run: v.run, side: 56).overlay(alignment: .leading) { if on { RoundedRectangle(cornerRadius: Kit.radiusSmall).strokeBorder(Kit.accent, lineWidth: 2).frame(width: 64, height: 64).padding(.leading, -Spacing.x4) } } }
            VStack(alignment: .leading, spacing: 0) {
                Text(Say.day(v.start, weekday: false, zone: v.outing.local)).kitType(.text, on ? 700 : 550)
                HStack(spacing: Spacing.x4) {
                    if best { Image(systemName: "star.fill").font(.system(size: 11)).foregroundStyle(Kit.accent).accessibilityHidden(true) }
                    Text(note).kitType(.secondary).foregroundStyle(Kit.muted)
                }
            }
            if !large { Spacer(minLength: Spacing.x12) }
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x4) {
                Text(clock(v.run == nil ? v.elapsed : v.moving)).font(Kit.font("Manrope", 20, on ? 760 : 650, .title3)).tracking(-0.8).monospacedDigit()
                // What was not measured on the move says so.
                if v.run == nil { Text(tr("in all")).kitType(.secondary).foregroundStyle(Kit.muted) }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(v.run == nil ? tr("\(clock(v.elapsed)) elapsed") : tr("\(clock(v.moving)) moving"))
        }
        .foregroundStyle(Kit.ink).padding(.vertical, Spacing.x8).frame(maxWidth: .infinity, minHeight: 72, alignment: .leading).contentShape(.rect)
        .accessibilityElement(children: .combine).accessibilityIdentifier("visit")
        // Without a track there is nothing to look at or to set beside another.
        if v.run == nil { words } else { Button { choose(v) } label: { words }.buttonStyle(Pressed()).accessibilityAddTraits(on ? .isSelected : []) }
    }

    // MARK: The difference

    @ViewBuilder private func difference(_ r: Ranking) -> some View {
        let i = r.runs.firstIndex { $0.id == chosen } ?? r.best, other = r.runs[r.partner(i, before: before)], best = r.runs[r.best]
        let unit = Say.units.metres, parts = SameWay.stretches(best, other, unit: unit), most = parts.filter(\.recorded).map { abs($0.gained) }.max() ?? 0
        let lost = parts.contains { $0.recorded && $0.gained < 0 }
        VStack(alignment: .leading, spacing: Spacing.x4) {
            Hairline().padding(.bottom, Spacing.x16)
            Text(tr("\(Say.day(best.start, weekday: false, zone: best.local)) compared with \(Say.day(other.start, weekday: false, zone: other.local))")).kitType(.text, 650).padding(.bottom, Spacing.x8).accessibilityIdentifier("versus")
            ForEach(Array(parts.enumerated()), id: \.offset) { k, s in
                let time = Ranking.words(abs(s.gained)), words = !s.recorded ? tr("Not recorded on both") : s.gained == 0 ? tr("No difference") : !lost ? time : s.gained < 0 ? tr("\(time) lost") : tr("\(time) gained")
                GainRow(name: Say.split(k, Split(metres: s.metres, seconds: 0)), words: words, share: s.recorded && most > 0 ? Double(s.gained) / Double(most) : 0)
            }
        }
    }

    private func choose(_ v: Visit) {
        guard v.id != chosen else { return }
        if let r = ranking, let i = r.runs.firstIndex(where: { $0.id == chosen }) { before = r.partner(i, before: before) }
        chosen = v.id; Haptics.play(.tick)
    }

    private func read() async {
        let all = Outings(context).at(place: place.placeID), data = all.map { ($0.metres > 0 ? $0.track?.run : nil, $0.zone) }, mine = place.id
        let (runs, groups) = await Task.detached {
            let runs = data.map { data, zone in
                var run = data.flatMap { try? Packed.decode(Run.self, from: $0) }.flatMap { $0.route.count > 1 ? $0 : nil }
                run?.zone = zone
                return run
            }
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

/// The small picture of a visit in a list: a photo the person took on it, if they let Cursive read those, otherwise the
/// shape of its way. Nothing where there is neither.
private struct VisitPicture: View {
    var run: Run?, side: CGFloat
    @State private var image: UIImage?
    var body: some View {
        if let run {
            Group {
                if let image { Image(uiImage: image).resizable().scaledToFill() } else { RouteMark(way: run.way(160).compactMap { run.samples[$0].point }).padding(Spacing.x4) }
            }
            .frame(width: side, height: side).clipShape(.rect(cornerRadius: Spacing.x16)).padding(.trailing, Spacing.x12).accessibilityHidden(true)
            .task(id: run.id) { image = await OutingPhotos.first(run) }
        }
    }
}

/// One outing's splits (A22): each with its moving time, pace and climb; the one looked at marked on the land.
struct SplitsView: View {
    /// Without a place it was a workout from anywhere.
    let run: Run, place: Point?, name: String
    private let way: [Int], profile: [(index: Int, x: Double, y: Double)], splits: [Split], climbs: [Int]?, kind: OutingKind
    private let trace: Trace
    @State private var picked: Int?
    @State private var eye = WorldEye()
    @State private var whole = false
    @Environment(\.dynamicTypeSize) private var type

    init(run: Run, place: Point?, name: String) {
        self.run = run; self.place = place; self.name = name
        way = run.way(); profile = run.profile(); splits = run.splits(Say.units.metres); climbs = run.climbs(Say.units.metres, Say.heights)
        kind = OutingKind(rawValue: run.mode) ?? .hike; trace = Trace(run, way)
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
        let there = ["\(Say.distance(spot.metres))", tr("\(clock(spot.moving)) moving"), spot.height.map { tr("\(Say.height($0)) high") }].compactMap { $0 }.joined(separator: " · ")
        let land = land(part.map { near($0.lowerBound)...near($0.upperBound) }, there)
        LandPage {
            land.overlay { if !eye.failed { Evening() } }
        } signs: {
            BackSign()
            Spacer(minLength: 0)
            if eye.held { WorldSign(eye: eye) }
            WholeSign(open: $whole)
        } content: {
            PageTitle(tr("Splits")).accessibilityAddTraits(.isHeader)
            Text("\(name) · \(Say.day(run.start, weekday: false, zone: run.local))").kitType(.secondary).foregroundStyle(Kit.muted).padding(.top, Spacing.x4)
            if profile.count > 2 { HeightLine(points: profile, at: Binding { at } set: { i in picked = i.map(near) }, part: part, words: there).padding(.top, Spacing.x24) }
            Text(there).kitType(.secondary, 550).monospacedDigit().foregroundStyle(Kit.muted).padding(.top, Spacing.x8).padding(.bottom, Spacing.x16).accessibilityIdentifier("spot")
            if !type.isAccessibilitySize { SplitLine.signs(heads) }
            ForEach(Array(splits.enumerated()), id: \.offset) { i, s in
                Button { picked = Self.middle(of: i, run, way); Haptics.play(.tick) } label: {
                    SplitLine(heads: heads, cells: [Say.split(i, s), clock(Double(s.seconds)), rate(Double(s.seconds) / s.metres), climbs.map { climb($0[i]) }], on: i == active)
                }
                .buttonStyle(Pressed()).accessibilityAddTraits(i == active ? .isSelected : []).accessibilityIdentifier("split")
            }
            Hairline().padding(.top, Spacing.x8)
            SplitLine(heads: heads, cells: [tr("Total"), clock(run.seconds), run.pace.map(rate) ?? "", climbs.map { climb($0.reduce(0, +)) }]).accessibilityIdentifier("total")
        }
        .onLand(eye)
        .fullScreenCover(isPresented: $whole) { WholeWorld { land.whole($0, foot: $1) } foot: { WholeWords(name: name, there: there, eye: $0) } }
    }
    /// All of the way, the split looked at drawn whole on it, and the place in it. A finger on the way takes that along.
    private func land(_ part: ClosedRange<Int>?, _ there: String) -> World {
        let i = min(picked ?? way.count - 1, way.count - 1), some = part.map { Array(trace.points[$0]) } ?? [], tall = part.map { trace.heights.isEmpty ? [] : Array(trace.heights[$0]) } ?? []
        return World(eye: eye, ahead: trace.points, walked: some, place: place, you: trace.at(Double(i)), going: trace.heading(Double(i)), heights: trace.heights + tall,
                     pull: .init(at: { Double(i) }, to: { picked = Int($0.rounded()) }, done: {}), room: World.room(large: type.isAccessibilitySize), foot: Shore.foot, words: there)
    }
    private var heads: [String?] { [tr("Distance"), tr("Moving"), kind == .ride ? Say.speedUnit : tr("Pace /\(Say.units.short)"), climbs == nil ? nil : tr("Climb")] }
    private func near(_ sample: Int) -> Int { way.indices.min { abs(way[$0] - sample) < abs(way[$1] - sample) } ?? 0 }
    private func rate(_ p: Double) -> String { kind == .ride ? Say.speed(p) : Say.units.pace(p) }
    private func climb(_ n: Int) -> String { "\(n.formatted()) \(Say.heights.climb)" }
}
