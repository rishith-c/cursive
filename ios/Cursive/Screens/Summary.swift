import CoreTransferable
import SwiftUI
import UniformTypeIdentifiers

/// A finished outing (A19 memory, option 1): the route on its land with the photos where they were taken, and the height
/// line under it. Sliding either moves the same place. Every number is the recording's; what was not measured is left out.
struct SummaryView: View {
    let run: Run, plan: Plan
    /// Right after Finish there is no way back to the recording (audit 13): Done goes home. From History there is Back.
    var after = true
    private let way: [Int], profile: [(index: Int, x: Double, y: Double)], splits: [Split]
    private let kind: OutingKind
    @State private var mover: LandMover
    /// A place on `way` looked at. Nil is the end.
    private var picked: Int? { mover.place }
    /// Where a split ends or a photo was taken is felt, and not twice in the same moment.
    @State private var last = Date.distantPast
    @State private var photos = OutingPhotos()
    @State private var land: UIImage?
    @State private var patch = false
    @State private var medal: UIImage?
    @State private var medalOpen = false
    @State private var history = false
    @State private var deleting = false
    @State private var failed = false
    @State private var films = false
    @Environment(Store.self) private var store
    @Environment(\.goHome) private var goHome
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var phase

    init(run: Run, plan: Plan, after: Bool = true) {
        self.run = run; self.plan = plan; self.after = after
        way = run.way(); profile = run.profile(); splits = run.splits(Say.units.metres); kind = OutingKind(rawValue: run.mode) ?? .hike
        _mover = State(initialValue: LandMover(Replay(run, way: way, unit: Say.units.metres)))
    }

    var body: some View {
        Group {
            if way.count > 1 { page } else { barred(timeOnly) }
        }
        .navigationBarBackButtonHidden(after)
        .task { await photos.load(run) }
        .onChange(of: photos.all.map(\.id)) { let pinned = photos.all.filter(\.pinned).map { near($0.index) }; mover.change { $0.replay.photos = pinned } }
        .task { if plan.shot == nil { land = await LandStill.image(of: Point(lat: plan.lat, lon: plan.lon), on: run.start, side: 220) } }
        .navigationDestination(isPresented: $patch) { PatchView(plan: plan, run: run, units: Say.units) }
        .task {
            guard Medal.earned(run), let made = await Medal.make(run, plan, why) else { return }
            medal = await Medal.image(made, side: 104, pose: MedalPose(spin: -0.28, tip: 0.08))
        }
        .navigationDestination(isPresented: $medalOpen) { MedalPage(run: run, plan: plan, why: why, struck: !after) }
        .navigationDestination(isPresented: $history) { HistoryView() }
        .alert("Delete this outing?", isPresented: $deleting) {
            Button("Delete", role: .destructive, action: delete)
            Button("Keep it", role: .cancel) {}
        } message: { Text(Self.deletes(inHealth: Outings(context).one(run.id)?.inHealth == true, visit: reached)) }
        .sheet(isPresented: $films) { FilmPage(run: run, plan: plan, way: way, photos: photos.all, mark: !store.pro) }
        .alert("The outing could not be deleted.", isPresented: $failed) {}
    }

    @ViewBuilder private func barred(_ view: some View) -> some View {
        if after { view.actionBar { KitButton(text: "Done", style: .quiet) { goHome(.you) } } main: { KitButton(text: "View history") { history = true } } } else { view }
    }
    private var page: some View {
        let at = way[min(picked ?? way.count - 1, way.count - 1)], there = Say.spot(run.spot(at), kind)
        return ReplayPage(mover: mover, name: plan.placeName, there: there, back: after ? nil : { dismiss() }) { window, foot in
            ReplayLand(place: Point(lat: plan.lat, lon: plan.lon), mover: mover,
                       pins: photos.all.filter(\.pinned).map { .init(index: near($0.index), image: $0.image) },
                       window: window, room: .init(y: type.isAccessibilitySize ? 0.5...0.8 : 0.34...0.74), clear: EdgeInsets(top: 54, leading: 0, bottom: still ? 0 : 58, trailing: 0), foot: foot, words: there) { felt($0, $1) } step: { go(to: (picked ?? way.count - 1) + $0 * max(1, way.count / 20)) }
        } page: { told in
            barred(ReplayPaper(told: told) { words(at, there) })
        }
        .onChange(of: phase) { if phase != .active, mover.plays { mover.change { $0.pause() } } }
    }
    @ViewBuilder private func words(_ at: Int, _ there: String) -> some View {
        title
        Text(Self.line(run)).kitType(.text).padding(.top, Spacing.x8).accessibilityIdentifier("summary")
        if !reached { notReached }
        earned
        if profile.count > 2 {
            HeightLine(points: profile, at: Binding { at } set: { i in if let i { felt(at, near(i)); go(to: near(i)) } }, words: there).padding(.top, Spacing.x16)
        }
        Text(there).kitType(.secondary, 550).monospacedDigit().padding(.top, Spacing.x4).accessibilityIdentifier("spot")
        gallery(at).padding(.top, Spacing.x12)
        if !splits.isEmpty { SplitRows(splits: splits).padding(.top, Spacing.x8) }
        more
    }

    // MARK: Without a track

    private var timeOnly: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !after { Button { dismiss() } label: { Image(systemName: "chevron.left").font(Kit.headline).frame(width: 44, height: 44, alignment: .leading).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel("Back") }
                Text(plan.placeName).kitType(.title).accessibilityAddTraits(.isHeader)
                Text("\(Say.day(run.start)) · \(run.mode.capitalized)").kitType(.secondary).padding(.top, Spacing.x4)
                gallery(nil).padding(.top, Spacing.x24)
                FactRow(name: "Elapsed time", value: clock(run.elapsed)).padding(.top, Spacing.x24)
                // One position is a signal, and no route.
                Text(way.isEmpty ? "No GPS signal" : "Too short for a route").kitType(.heading).padding(.top, Spacing.x24)
                Text(way.isEmpty ? "Your time is saved. Route, distance and pace need a GPS track." : "Your time is saved. The outing ended before there was a route to draw.").kitType(.text).lineHeight(.text).padding(.top, Spacing.x12).padding(.bottom, Spacing.x24).accessibilityIdentifier("noGPS")
                if !reached { notReached }
                FactRow(name: "Started", value: Say.time(run.start))
                Divider().overlay(Kit.line)
                FactRow(name: "Finished", value: Say.time(run.start + run.elapsed))
                if let heart = run.heart { Divider().overlay(Kit.line); FactRow(name: "Average heart rate", value: "\(Int(heart.rounded())) bpm") }
                KitButton(text: "Delete outing", style: .quiet) { deleting = true }.padding(.top, Spacing.x16)
            }
            .foregroundStyle(Kit.ink).padding(Kit.margin).frame(maxWidth: .infinity, alignment: .leading)
        }
        .fadesUnderClock()
        .background(Kit.paper)
        .toolbarVisibility(.hidden, for: .navigationBar)
    }

    // MARK: Pieces

    private var reached: Bool { run.reached(Point(lat: plan.lat, lon: plan.lon)) }
    private var notReached: some View {
        Text(way.isEmpty ? "Without GPS it cannot count as a visit to \(plan.placeName)." : "You did not reach \(plan.placeName), so this outing does not count as a visit.").kitType(.text).lineHeight(.text).padding(.vertical, Spacing.x8).accessibilityIdentifier("notReached")
    }
    private var title: some View {
        let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x12)) : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.x12))
        return row {
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Text(plan.placeName).kitType(.title).lineLimit(2).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                Text("\(Say.day(run.start)) · \(run.mode.capitalized)").kitType(.secondary).accessibilityIdentifier("dayAndKind")
            }
            if !type.isAccessibilitySize { Spacer(minLength: 0) }
        }
    }
    /// What the outing earned, as things: its medal, and the patch of a place that was reached.
    @ViewBuilder private var earned: some View {
        if medal != nil || reached {
            HStack(spacing: Spacing.x24) {
                if let medal {
                    Button { medalOpen = true } label: { Image(uiImage: medal).shadow(color: Kit.ink.opacity(0.22), radius: 8, y: 6) }
                        .buttonStyle(Pressed()).accessibilityLabel(after ? "Collect your medal" : "Your medal")
                }
                if reached {
                    Button { patch = true } label: { Patch(shot: plan.shot, land: land, date: run.start).frame(width: 220, height: 220).scaleEffect(96.0 / 220).frame(width: 96, height: 104) }
                        .buttonStyle(Pressed()).accessibilityLabel("Collect your patch")
                }
            }
            .padding(.vertical, Spacing.x12)
        }
    }
    private var why: MedalReason {
        MedalReason(.init(id: run.id, kind: kind, start: run.start, metres: run.metres, climb: run.climb, moving: run.seconds),
                    among: Outings(context).all().map { .init(id: $0.id, kind: $0.kind, start: $0.start, metres: $0.metres, climb: $0.climb, moving: $0.moving) })
    }
    /// "1.94 mi · 48:30 moving · 932 ft climbed".
    static func line(_ run: Run) -> String {
        [Say.distance(run.metres), "\(clock(run.seconds)) moving", run.climb.map { "\(Say.height($0)) climbed" }].compactMap { $0 }.joined(separator: " · ")
    }
    static func deletes(inHealth: Bool, visit: Bool) -> String {
        "Its route and numbers\(visit ? ", and the visit it earned," : "") are removed from this iPhone for good."
            + (inHealth ? " Its workout stays in Apple Health. You can delete it there." : "")
    }
    /// Goes to a place on `way`; the far end is the whole outing again.
    private func go(to i: Int) {
        mover.change { $0.go(to: Double(min(max(i, 0), way.count - 1))) }
    }
    /// A finger went from one place on `way` to another, on the land or on the height line.
    private func felt(_ from: Int, _ i: Int) {
        if mover.flight.replay.passes(from: from, to: i), Date.now.timeIntervalSince(last) > 0.06 { Haptics.play(.tick); last = .now }
    }
    /// The place on `way` nearest to a sample.
    private func near(_ sample: Int) -> Int { way.indices.min { abs(way[$0] - sample) < abs(way[$1] - sample) } ?? 0 }

    @ViewBuilder private func gallery(_ at: Int?) -> some View {
        if photos.asks {
            Button { Task { await photos.ask(run) } } label: {
                HStack(spacing: Spacing.x8) { Image(systemName: "photo"); Text("Show photos you took on this outing") }.kitType(.text, 550).frame(minHeight: 48).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityHint("They are read on this iPhone only")
        } else if !photos.all.isEmpty {
            PhotoStrip(photos: photos.all, chosen: at.flatMap { at in photos.all.min { abs($0.index - at) < abs($1.index - at) }?.id }) { if at != nil { go(to: near($0.index)) } }
        }
    }

    @ViewBuilder private var more: some View {
        let line = Divider().overlay(Kit.line)
        if let pace = run.pace, run.metres >= 50 { line; FactRow(name: kind == .ride ? "Average speed" : "Average pace", value: Say.rate(pace, kind)) }
        if run.elapsed - run.seconds >= 1 { line; FactRow(name: "Elapsed with pauses", value: clock(run.elapsed)) }
        if let heart = run.heart { line; FactRow(name: "Average heart rate", value: "\(Int(heart.rounded())) bpm") }
        if !splits.isEmpty { line; link("Splits with pace and climb") { SplitsView(run: run, place: Point(lat: plan.lat, lon: plan.lon), name: plan.placeName) } }
        if let mine = Outings(context).one(run.id), Outings(context).at(place: plan.placeID).count(where: { $0.metres > 0 }) > 1 { line; link("Compare visits") { CompareView(place: mine) } }
        VStack(alignment: .leading, spacing: 0) {
            if way.count > 1 { KitButton(text: "Save film", style: .quiet) { films = true } }
            ShareLink(item: RouteFile(run: run, place: plan.placeName), preview: SharePreview("\(plan.placeName) route")) { Text("Share route as GPX").modifier(PillLook(main: false)) }
            KitButton(text: "Delete outing", style: .quiet) { deleting = true }
        }
        .padding(.top, Spacing.x16)
    }

    private func link<To: View>(_ words: String, @ViewBuilder to: () -> To) -> some View {
        NavigationLink(destination: to) { HStack { Text(words); Spacer(minLength: Spacing.x8); Image(systemName: "chevron.right") }.kitType(.text, 550).frame(minHeight: 48).contentShape(.rect) }.buttonStyle(.plain)
    }

    private func delete() {
        do { try Outings(context).delete(run.id); if after { goHome(.you) } else { dismiss() } } catch { failed = true }
    }
}

/// The GPX file of a route, written when the share sheet asks for it.
struct RouteFile: Transferable {
    var run: Run, place: String
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: UTType(filenameExtension: "gpx") ?? .xml) { f in
            guard let url = try f.run.gpxFile(f.place) else { throw CocoaError(.fileNoSuchFile) }
            return SentTransferredFile(url)
        }
    }
}

/// An outing opened from History: its recording is read from disk first.
struct OutingView: View {
    var outing: Outing
    @State private var read: (run: Run, plan: Plan)?
    @State private var broken = false
    var body: some View {
        ZStack {
            Kit.paper.ignoresSafeArea()
            if let read { SummaryView(run: read.run, plan: read.plan, after: false) }
            else if broken { Text("This recording cannot be read.").kitType(.text).foregroundStyle(Kit.ink) }
        }
        .task {
            guard read == nil else { return }
            if let run = outing.run, let plan = outing.plan { read = (run, plan) } else { broken = true }
        }
    }
}
