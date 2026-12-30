import SwiftUI

/// A finished outing: its way on its land with the photos where they were taken, what it came to, the badge it earned, its
/// splits and its heights. Sliding along the land or the heights moves the same place. Every number is the recording's; what
/// was not measured is left out.
struct SummaryView: View {
    /// Without a plan it is a workout started with no place chosen: no visit, no patch, nothing to compare.
    let run: Run, plan: Plan?
    /// Right after Finish there is no way back to the recording (audit 13): Done goes home. From History there is Back.
    var after = true
    private let way: [Int], profile: [(index: Int, x: Double, y: Double)], splits: [Split]
    private let kind: OutingKind
    /// What it is called, and the planned place, or where a workout began.
    private let name: String, place: Point
    private let trace: Trace
    @State private var mover: LandMover
    @State private var eye = WorldEye()
    @State private var whole = false
    /// A place on `way` looked at. Nil is the end.
    private var picked: Int? { mover.place }
    /// Where a split ends or a photo was taken is felt, and not twice in the same moment.
    @State private var last = Date.distantPast
    @State private var photos = OutingPhotos()
    @State private var land: UIImage?
    /// This visit, once there is another one to set beside it.
    @State private var visit: Outing?
    @State private var patch = false
    @State private var medal: UIImage?
    @State private var medalOpen = false
    @State private var parts = false
    @State private var deleting = false
    @State private var failed = false
    @State private var films = false
    /// How much of the route goes out is asked first. Then its file.
    @State private var asks = false
    @State private var file: RouteFile?
    @State private var noFile = false
    /// Seconds in each zone of this person's heart rate. Nil without a heart rate, or where Health does not know the age.
    @State private var zones: [Double]?
    @Environment(Store.self) private var store
    @Environment(\.goHome) private var goHome
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.scenePhase) private var phase

    init(run: Run, plan: Plan?, after: Bool = true) {
        self.run = run; self.plan = plan; self.after = after
        name = (plan?.placeName ?? Tongue.known(run.name)).bare; place = plan.map { Point(lat: $0.lat, lon: $0.lon) } ?? run.route.first ?? Point(lat: 0, lon: 0)
        way = run.way(); profile = run.profile(); splits = run.splits(Say.units.metres); kind = OutingKind(rawValue: run.mode) ?? .hike; trace = Trace(run, way)
        _mover = State(initialValue: LandMover(Replay(run, way: way, unit: Say.units.metres)))
    }

    var body: some View {
        Group {
            if way.count > 1 { page } else { barred(timeOnly) }
        }
        .navigationBarBackButtonHidden(after)
        .task { await photos.load(run) }
        .onChange(of: photos.all.map(\.id)) { let pinned = photos.all.filter(\.pinned).map { near($0.index) }; mover.change { $0.replay.photos = pinned } }
        .task { if run.heart != nil, let mine = await Health().zones() { zones = run.zones(mine.starts) } }
        .task { if let plan, plan.shot == nil { land = await LandStill.image(of: place, on: run.start, side: 220) } }
        .task {
            let all = Outings(context)
            if plan != nil, let mine = all.one(run.id), all.at(place: mine.placeID).count(where: { $0.metres > 0 }) > 1 { visit = mine }
        }
        .task {
            guard let plan, Medal.earned(run), let made = await Medal.make(run, plan, why) else { return }
            medal = await Medal.image(made, side: 104, pose: MedalPose(spin: -0.28, tip: 0.08))
        }
        .navigationDestination(isPresented: $medalOpen) { if let plan { MedalPage(run: run, plan: plan, why: why, struck: !after) } }
        .navigationDestination(isPresented: $patch) { if let plan { PatchView(plan: plan, run: run, units: Say.units) } }
        .navigationDestination(isPresented: $parts) { SplitsView(run: run, place: plan == nil ? nil : place, name: name) }
        .alert(tr("Delete this outing?"), isPresented: $deleting) {
            Button(tr("Delete"), role: .destructive, action: delete)
            Button(tr("Keep it"), role: .cancel) {}
        } message: { Text(Self.deletes(inHealth: Outings(context).one(run.id)?.inHealth == true, visit: reached)) }
        .sheet(isPresented: $films) { FilmPage(run: run, place: place, name: name, way: way, photos: photos.all, mark: !store.pro) }
        .alert(tr("The outing could not be deleted."), isPresented: $failed) {}
        .sheet(item: $file) { ShareSheet(items: [$0.url]).presentationDetents([.medium, .large]) }
        .alert(tr("That did not work. Try again in a moment."), isPresented: $noFile) {}
    }

    /// Right after Finish: Done, and the way to share it beside it.
    @ViewBuilder private func barred(_ view: some View) -> some View {
        if after {
            view.actionBar {} main: {
                HStack(spacing: Spacing.x12) {
                    KitButton(text: tr("Done")) { goHome(.you) }
                    if way.count > 1 { share { RoundFace(icon: "square.and.arrow.up") }.buttonStyle(Pressed()) }
                }
            }
        } else { view }
    }
    /// The route as a file. It begins and ends at a door, most often the runner's own: without those ends it is the first choice.
    private func share<Face: View>(@ViewBuilder _ face: () -> Face) -> some View {
        let part = ReplayFilm.part(run, way, ends: false)
        return Button { asks = true } label: { face() }.accessibilityLabel(tr("Share route as GPX"))
            .confirmationDialog(tr("Share route as GPX"), isPresented: $asks, titleVisibility: .visible) {
                if part.count > 1 { Button(tr("Hide start and end")) { send(run.only(part)) } }
                Button(tr("Whole route")) { send(run) }
            }
    }
    private func send(_ run: Run) { file = (try? run.gpxFile(name)).map(RouteFile.init); noFile = file == nil }
    /// Of an old one, at the top beside the way back.
    @ViewBuilder private var sharing: some View { if !after { share { Image(systemName: "square.and.arrow.up") }.buttonStyle(Circled()) } }

    private var page: some View {
        let at = way[min(picked ?? way.count - 1, way.count - 1)], there = Say.spot(run.spot(at), kind)
        return barred(LandPage {
            land(eye, World.room(large: type.isAccessibilitySize), Shore.foot, there, rests: whole).overlay { if !eye.failed { Evening() } }
        } signs: {
            if !after { BackSign() }
            Spacer(minLength: 0)
            if eye.held { WorldSign(eye: eye) }
            // It is played where there is room for it.
            if !still { RoundSign("play.fill", tr("Play the outing")) { Haptics.play(.click); whole = true; mover.change { $0.play() } }.accessibilityIdentifier("play") }
            WholeSign(open: $whole)
            sharing
        } content: { words(at, there) })
        .onLand(eye)
        .fullScreenCover(isPresented: $whole, onDismiss: { mover.change { $0.pause() } }) {
            WholeWorld { land($0, World.wide, $1, there) } foot: { WholeWords(name: name, there: there, mover: mover, eye: $0, play: tr("Play the outing")) }
        }
        .onAppear { mover.shown = true }.onDisappear { if !whole { mover.shown = false } }
        .onChange(of: phase) { if phase != .active, mover.plays { mover.change { $0.pause() } } }
    }
    /// Apple's own map, for a workout from anywhere too: our land would tell a public store where it began, at someone's door.
    private func land(_ eye: WorldEye, _ room: CGRect, _ foot: CGFloat, _ there: String, rests: Bool = false) -> some View {
        let pins = photos.all.filter(\.pinned).compactMap { p in trace.at(Double(near(p.index))).map { World.Photo(id: p.id, point: $0, image: p.image) } }
        return TraceWorld(eye: eye, mover: mover, trace: trace, place: plan == nil ? nil : place, photos: pins, room: room, foot: foot, rests: rests, words: there) { felt($0, $1) }
    }

    // MARK: The words

    @ViewBuilder private func words(_ at: Int, _ there: String) -> some View {
        heading
        measured
        if !reached, plan != nil { notReached }
        earned
        if after { NewBadges(outing: run.id).padding(.top, Spacing.x24) }
        if !splits.isEmpty {
            PartHead(tr("Splits")) { parts = true }.padding(.top, Spacing.x24).padding(.bottom, Spacing.x4)
            SplitBars(splits: splits)
        }
        if let zones, zones.reduce(0, +) >= 60 {
            PartHead(tr("Heart rate zones")).padding(.top, Spacing.x24).padding(.bottom, Spacing.x4)
            ZoneBars(seconds: zones)
        }
        VStack(alignment: .leading, spacing: Spacing.x8) {
            if profile.count > 2 { HeightLine(points: profile, at: Binding { at } set: { i in if let i { felt(at, near(i)); go(to: near(i)) } }, words: there) }
            Text(there).kitType(.secondary, 550).monospacedDigit().foregroundStyle(Kit.muted).accessibilityIdentifier("spot")
            gallery(at)
        }
        .padding(.top, Spacing.x24)
        more.padding(.top, Spacing.x16)
    }

    private var heading: some View {
        let large = type.isAccessibilitySize
        return (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x12)) : AnyLayout(HStackLayout(spacing: Spacing.x12))) {
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Text(name).kitTitle().lineLimit(2).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                // A workout from anywhere is called by its hour: right after Finish that says it all.
                if !after || plan != nil { Text(plan == nil ? Say.day(run.start, zone: run.local) : "\(Say.day(run.start, zone: run.local)) · \(kind.name)").kitType(.secondary).foregroundStyle(Kit.muted).accessibilityIdentifier("dayAndKind") }
            }
        }
    }
    /// Heard as one sentence that begins with how far it was.
    private var measured: some View {
        let far = Measure.distance(run.metres), rest = [.time(run.seconds), run.metres >= 50 ? run.pace.map { Measure.rate($0, kind) } : nil, run.climb.map { .climb($0) }].compactMap { $0 }
        return Measures(all: [far] + rest, tall: true).padding(.top, Spacing.x24)
            .accessibilityElement(children: .ignore).accessibilityLabel((["\(far.value) \(far.unit ?? "")"] + rest.map(\.said)).joined(separator: ", ")).accessibilityAddTraits(.isStaticText).accessibilityIdentifier("summary")
    }
    /// What the outing earned, as things: its medal, and the stamp of a place that was reached.
    @ViewBuilder private var earned: some View {
        if medal != nil || reached {
            HStack(spacing: Spacing.x32) {
                if let medal {
                    Button { medalOpen = true } label: { Image(uiImage: medal).shadow(color: Kit.ink.opacity(0.22), radius: 8, y: 6) }
                        .buttonStyle(Pressed()).accessibilityLabel(after ? tr("Collect your medal") : tr("Your medal"))
                }
                if reached {
                    Button { patch = true } label: { Stamp(shot: plan?.shot, land: land, date: run.start).frame(width: 96) }
                        .buttonStyle(Pressed()).accessibilityLabel(tr("Collect your stamp"))
                }
            }
            .frame(maxWidth: .infinity).padding(.top, Spacing.x24)
        }
    }
    private var why: MedalReason { .of(run, in: Outings(context)) }
    private var reached: Bool { plan != nil && run.reached(place) }
    private var notReached: some View {
        Text(way.isEmpty ? tr("Without GPS it cannot count as a visit to \(name).") : tr("You did not reach \(name), so this outing does not count as a visit.")).kitType(.text).lineHeight(.text).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x24).accessibilityIdentifier("notReached")
    }

    @ViewBuilder private func gallery(_ at: Int?) -> some View {
        if !photos.asks, !photos.all.isEmpty {
            PhotoStrip(photos: photos.all, chosen: at.flatMap { at in photos.all.min { abs($0.index - at) < abs($1.index - at) }?.id }) { if at != nil { go(to: near($0.index)) } }
        }
    }
    /// What else was measured, and what else can be done with it.
    private var more: some View {
        VStack(alignment: .leading, spacing: 0) {
            if run.elapsed - run.seconds >= 1 { ValueRow(icon: "pause.circle", name: tr("With pauses"), value: clock(run.elapsed)) }
            if let heart = run.heart { ValueRow(icon: "heart", name: tr("Average heart rate"), value: "\(Int(heart.rounded()))", more: tr("bpm")) }
            if photos.asks { row("photo.on.rectangle", tr("Show your photos")) { Task { await photos.ask(run) } }.accessibilityHint(tr("The ones you took on the way. They are read on this iPhone only")) }
            if let visit { NavigationLink { CompareView(place: visit) } label: { SignRow(icon: "arrow.left.arrow.right", text: tr("Compare visits")) } }
            if way.count > 1, plan != nil { row("film", tr("Save film")) { films = true } }
            row("trash", tr("Delete outing")) { deleting = true }
        }
        .buttonStyle(Pressed())
    }
    private func row(_ icon: String, _ words: String, action: @escaping () -> Void) -> some View { Button(action: action) { SignRow(icon: icon, text: words, leads: false) } }

    // MARK: Without a track

    private var timeOnly: some View {
        ScenePage(tall: 400) { SkyGround() } signs: { if !after { BackSign() }; Spacer(minLength: 0) } content: {
            VStack(alignment: .leading, spacing: 0) {
                heading
                Measures(all: [.time(run.elapsed, tr("Elapsed time")), run.heart.map { .heart($0, tr("Average heart rate")) }].compactMap { $0 }, tall: true).padding(.top, Spacing.x24)
                // One position is a signal, and no route.
                SignWord(icon: "location.slash", text: way.isEmpty ? tr("No GPS signal") : tr("Too short for a route"), weight: 650).padding(.top, Spacing.x32)
                Text(way.isEmpty ? tr("Your time is saved. Route, distance and pace need a GPS track.") : tr("Your time is saved. The outing ended before there was a route to draw.")).kitType(.text).lineHeight(.text).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x8).accessibilityIdentifier("noGPS")
                if !reached, plan != nil { notReached }
                gallery(nil).padding(.top, Spacing.x24)
                ValueRow(icon: "play.circle", name: tr("Started"), value: Say.time(run.start, run.local)).padding(.top, Spacing.x24)
                ValueRow(icon: "flag", name: tr("Finished"), value: Say.time(run.start + run.elapsed, run.local))
                if photos.asks { row("photo.on.rectangle", tr("Show your photos")) { Task { await photos.ask(run) } } }
                row("trash", tr("Delete outing")) { deleting = true }
            }
            .buttonStyle(Pressed()).foregroundStyle(Kit.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
        }
    }

    // MARK: Doing

    static func deletes(inHealth: Bool, visit: Bool) -> String {
        (visit ? tr("Its route and numbers, and any badge or visit it earned, are removed from this iPhone for good.") : tr("Its route and numbers, and any badge it earned, are removed from this iPhone for good."))
            + (inHealth ? " " + tr("Its workout stays in Apple Health. You can delete it there.") : "")
    }
    /// Goes to a place on `way`; the far end is the whole outing again.
    private func go(to i: Int) {
        let i = min(max(i, 0), way.count - 1)
        mover.change { $0.go(to: Double(i)) }
    }
    /// A finger went from one place on `way` to another, on the land or on the height line.
    private func felt(_ from: Int, _ i: Int) {
        if mover.flight.replay.passes(from: from, to: i), Date.now.timeIntervalSince(last) > 0.06 { Haptics.play(.tick); last = .now }
    }
    /// The place on `way` nearest to a sample.
    private func near(_ sample: Int) -> Int { way.indices.min { abs(way[$0] - sample) < abs(way[$1] - sample) } ?? 0 }

    private func delete() {
        do { try Outings(context).delete(run.id); if after { goHome(.you) } else { dismiss() } } catch { failed = true }
    }
}

extension Run {
    /// These samples and those between them, as a recording of their own.
    func only(_ part: [Int]) -> Run {
        guard let a = part.first, let b = part.last else { return self }
        var r = self; r.samples = Array(samples[a...b]); return r
    }
}

/// The GPX file of a route, for the phone's share sheet.
private struct RouteFile: Identifiable {
    let url: URL
    var id: URL { url }
}

/// An outing opened from History: its recording is read from disk first.
struct OutingView: View {
    var outing: Outing
    @State private var read: (run: Run, plan: Plan?)?
    @State private var broken = false
    var body: some View {
        ZStack {
            Kit.paper.ignoresSafeArea()
            if let read { SummaryView(run: read.run, plan: read.plan, after: false) }
            else if broken { PaperPage { SignWord(icon: "exclamationmark.circle", text: tr("This recording cannot be read.")) } }
        }
        .task {
            guard read == nil else { return }
            let plan = outing.plan
            if let run = outing.run, plan != nil || !outing.placed { read = (run, plan) } else { broken = true }
        }
    }
}
