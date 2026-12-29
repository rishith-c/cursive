import SwiftUI

/// Where a workout is set up: the streets around, the sport, how far or how long, and the ones that are ready to go, all in
/// the open. Start begins exactly what is chosen.
struct WorkoutsHome: View {
    @AppStorage("sport") private var sport = OutingKind.run
    /// What was changed on this page. Every other sport stands as it was kept.
    @State private var changed: [OutingKind: WorkoutSetup] = [:]
    @State private var around = Around()
    /// The amount being typed.
    @State private var typed = ""
    @FocusState private var typing: Bool
    @Environment(\.begin) private var begin
    @Environment(Tracker.self) private var tracker: Tracker?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still

    fileprivate enum Page: Hashable { case loops, steps(OutingKind, Int) }

    private var setup: WorkoutSetup { changed[sport] ?? .kept(sport, Say.units) }
    private func set(_ new: WorkoutSetup) { changed[sport] = new; new.keep(sport) }
    /// What was typed counts, however the typing ended.
    private func take() {
        if let amount = WorkoutSetup.typed(typed) { set(setup.with(amount, Say.units)) }
        typed = ""; typing = false
    }

    var body: some View {
        NavigationStack {
            page.navigationDestination(for: Page.self) {
                switch $0 {
                case .loops: LoopsPage(kind: sport, setup: setup, around: around)
                case .steps(let kind, let i): StepsPage(workout: ReadyMade.all(kind, Say.units)[i])
                }
            }
        }
        // On the stack: the page itself goes away under the loops, and they need it too.
        .onAppear { around.follow() }.onDisappear { around.stop() }
        // A workout on the screen has the GPS of its own.
        .onChange(of: tracker?.watched) { if $1 == true { around.stop() } else { around.follow() } }
    }

    private var page: some View {
        ScenePage(tall: 344, words: 212) {
            // Until the phone may say where it is there is no map to show: then a morning's sky. Apple's mark stands over the
            // clear part of the map, not under the paper; under 100 clear points the map leaves it out, so on a small phone,
            // where the picture is lower, 104 are kept.
            if around.here != nil {
                Melt(from: 0.4, soft: false) {
                    GeometryReader { g in
                        let foot = g.size.height * 180 / 344
                        WayMap(here: around.here, follows: true, foot: foot, top: max(0, min(56, g.size.height - foot - 104)), touch: false)
                    }
                }
            } else { SkyGround() }
        } signs: {
            BackSign(closes: true)
            Spacer(minLength: 0)
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                PageTitle(tr("Workout")).accessibilityAddTraits(.isHeader)
                sports.padding(.top, Spacing.x16)
                Words(all: WorkoutSetup.Aim.allCases, chosen: Binding { setup.aim } set: { take(); var new = setup; new.aim = $0; set(new) }, icon: \.icon) { $0.name }.padding(.top, Spacing.x24)
                if setup.aim != .open { Amount(setup: setup, typed: $typed, typing: $typing, set: set, done: take).padding(.top, Spacing.x16).transition(.opacity) }
                if setup.aim == .distance, sport != .ride {
                    NavigationLink(value: Page.loops) { SignRow(icon: "point.topleft.down.to.point.bottomright.curvepath", text: tr("Find a loop")) }.buttonStyle(Pressed()).padding(.top, Spacing.x8).transition(.opacity)
                }
                PartHead(tr("Ready to go")).padding(.top, Spacing.x16)
                ready
                Hairline()
                Cues()
            }
            .foregroundStyle(Kit.ink).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
        }
        .scrollDismissesKeyboard(.immediately)
        .animation(ease, value: sport).animation(ease, value: setup.aim)
        .actionBar {} main: {
            if tracker?.live == nil, !typing { StartAlong { KitButton(text: tr("Start"), icon: "play.fill") { take(); Haptics.play(.click); begin(setup.workout(sport)) }.accessibilityIdentifier("start") } }
        }
        .onChange(of: typing) { if !$1 { take() } }
    }
    private var ease: Animation? { still ? nil : .settle(0.26) }

    /// The four sports, as signs to touch.
    private var sports: some View {
        (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x8)) : AnyLayout(HStackLayout(spacing: 0))) {
            ForEach(OutingKind.allCases, id: \.self) { k in
                let on = k == sport
                Button { take(); if !on { sport = k; Haptics.play(.tick) } } label: {
                    (type.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: Spacing.x16)) : AnyLayout(VStackLayout(spacing: Spacing.x8))) {
                        Image(systemName: k.icon).font(.system(size: 26, weight: .regular)).foregroundStyle(on ? Kit.paper : Kit.ink).frame(width: 64, height: 64)
                            .background(Circle().fill(on ? Kit.ink : Kit.track.opacity(0.92)))
                        Text(k.name).kitType(.secondary, on ? 700 : 500).foregroundStyle(on ? Kit.ink : Kit.soft)
                    }
                    .frame(maxWidth: type.isAccessibilitySize ? nil : .infinity).contentShape(.rect)
                }
                .buttonStyle(Pressed()).accessibilityElement(children: .ignore).accessibilityLabel(k.name).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("sport")
            }
        }
        .padding(.horizontal, type.isAccessibilitySize ? 0 : -Spacing.x8)
    }

    /// The workouts that are ready for the chosen sport.
    private var ready: some View {
        VStack(spacing: 0) {
            ForEach(Array(ReadyMade.all(sport, Say.units).enumerated()), id: \.offset) { i, w in
                if i > 0 { Hairline().padding(.leading, Spacing.x64) }
                NavigationLink(value: Page.steps(sport, i)) {
                    HStack(spacing: Spacing.x16) {
                        WorkoutBars(workout: w).frame(width: 48, height: 28)
                        NameAndLength(name: Tongue.known(w.name ?? ""), length: w.whole, type: .secondary)
                        Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(Pressed()).accessibilityElement(children: .combine).accessibilityIdentifier("readyMade")
            }
        }
    }
}

extension OutingKind {
    /// Its sign, everywhere.
    var icon: String { switch self { case .run: "figure.run"; case .walk: "figure.walk"; case .hike: "figure.hiking"; case .ride: "figure.outdoor.cycle" } }
}
private extension WorkoutSetup.Aim {
    var name: String { switch self { case .open: tr("Open##no goal"); case .distance: tr("Distance"); case .time: tr("Time") } }
    var icon: String { switch self { case .open: "infinity"; case .distance: "flag"; case .time: "timer" } }
}

/// A workout as it feels: one bar for each step, as high as it is hard, the fast ones darkest.
struct WorkoutBars: View {
    var workout: Workout
    /// Each as wide as it is long; else all alike, for a small sign.
    var measured = false
    var body: some View {
        let steps = workout.steps, all = steps.map { Self.length($0) }, sum = max(1, all.reduce(0, +))
        GeometryReader { g in
            let gap: CGFloat = measured ? 3 : 2, room = max(1, g.size.width - gap * CGFloat(max(0, steps.count - 1)))
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                    RoundedRectangle(cornerRadius: measured ? 6 : 2, style: .continuous).fill(Self.colour(s.effort))
                        .frame(width: max(2, measured ? room * all[i] / sum : room / CGFloat(max(1, steps.count))), height: g.size.height * Self.tall(s.effort))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
    /// Seconds; a distance at an easy ten kilometres an hour, only to draw it.
    private static func length(_ s: Step) -> CGFloat { switch s.length { case .time(let t): CGFloat(t); case .distance(let m): CGFloat(m / 2.8); default: 60 } }
    private static func tall(_ e: Step.Effort) -> CGFloat { switch e { case .hard: 1; case .steady: 0.74; default: 0.42 } }
    static func colour(_ e: Step.Effort) -> Color { switch e { case .hard: Kit.deep; case .steady: Color(hex: "#58ab9e"); default: Color(hex: "#b7d8d1") } }
}

private extension Animation {
    /// Off at once, and softly to a stop.
    static func settle(_ seconds: Double) -> Animation { .timingCurve(0.22, 0.65, 0.3, 1, duration: seconds) }
}

/// What it is called and how long it is: side by side, and at the largest text under each other, where each needs the whole width.
private struct NameAndLength: View {
    let name: String, length: Step.Length?, type: TextStyle
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let large = size.isAccessibilitySize
        (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Spacing.x8))) {
            Whole(name).kitType(.text, 600)
            if !large { Spacer(minLength: 0) }
            if let length { Text(length.written(Say.units)).kitType(type).monospacedDigit().foregroundStyle(Kit.muted).accessibilityLabel(length.spoken(Say.units)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, large ? Spacing.x8 : 0)
    }
}

/// Whether the steps, the miles and the turns are said aloud.
private struct Cues: View {
    @AppStorage(Voice.key) private var on = true
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        Toggle(isOn: $on) { SignWord(icon: "speaker.wave.2", text: tr("Spoken cues")) }.toggleStyle(KitSwitch(alignment: type.isAccessibilitySize ? .top : .center)).frame(minHeight: Spacing.rowHeight)
    }
}

/// The distance or the time, in large. A finger drawn sideways changes it a step at a time; a tap takes what is typed.
private struct Amount: View {
    var setup: WorkoutSetup
    @Binding var typed: String
    var typing: FocusState<Bool>.Binding
    var set: (WorkoutSetup) -> Void
    var done: () -> Void
    /// Where the finger set out and from what, and how many steps it has gone.
    @State private var drag: (x: CGFloat, from: Double, steps: Int)?
    @Environment(\.dynamicTypeSize) private var type
    /// How far the finger goes for a step.
    private static let step: CGFloat = 12

    private var units: Units { Say.units }
    private var amount: Double { setup.amount(units) ?? 0 }
    private func moved(_ from: Double, _ n: Int) -> WorkoutSetup { setup.with(setup.scale(units).moved(from, n), units) }

    var body: some View {
        let on = typing.wrappedValue, words = setup.words(units), large = type.isAccessibilitySize
        let row = large && on ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Spacing.x12))
        row {
            ZStack(alignment: .leading) {
                Reading(value: words?.value ?? "", unit: words?.unit).opacity(on ? 0 : 1)
                    .accessibilityElement(children: .ignore).accessibilityLabel(setup.aim == .time ? tr("Time") : tr("Distance")).accessibilityValue(setup.spoken(units) ?? "")
                    .accessibilityAdjustableAction { set(moved(amount, $0 == .increment ? 1 : -1)) }
                    .accessibilityAction { typing.wrappedValue = true }.accessibilityAction(named: tr("Type##with the keyboard")) { typing.wrappedValue = true }
                    .accessibilityHidden(on).accessibilityIdentifier("amount")
                // Always there, so a tap brings up the keyboard at once.
                field.opacity(on ? 1 : 0).accessibilityHidden(!on)
            }
            if !(large && on) { Spacer(minLength: 0) }
            if !on { by(-1, "minus", tr("Less")); by(1, "plus", tr("More")) }
            if on {
                Button(action: done) { Text(tr("Done")).kitType(.text, 550).frame(minWidth: 44, minHeight: 44) }.buttonStyle(Pressed()).accessibilityIdentifier("typed")
            }
        }
        .frame(minHeight: 72).frame(height: large ? nil : 72)
        .contentShape(.rect).onTapGesture { typing.wrappedValue = true }
        .gesture(Sideways(on: pull, off: { drag = nil }))
    }

    private func by(_ n: Int, _ icon: String, _ name: String) -> some View {
        Button { let new = moved(amount, n); if new != setup { set(new); Haptics.play(.tick) } } label: {
            Image(systemName: icon).font(.system(size: 18, weight: .medium)).foregroundStyle(Kit.ink).frame(width: 48, height: 48).background(Circle().fill(Kit.track)).contentShape(.rect)
        }
        .buttonStyle(Pressed()).buttonRepeatBehavior(.enabled).accessibilityHidden(true).accessibilityLabel(name)
    }

    /// The old amount stands there until something is typed. A time is typed in minutes.
    private var field: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.x8) {
            TextField("", text: $typed, prompt: Text(String(format: "%g", locale: Tongue.locale, (amount * 100).rounded() / 100)).foregroundStyle(Kit.muted))
                .font(Kit.font("Manrope", 56, 700, .largeTitle)).monospacedDigit().tint(Kit.ink).fixedSize()
                .keyboardType(setup.aim == .time ? .numberPad : .decimalPad).focused(typing)
                .onChange(of: typed) { if typed.count > 6 { typed = String(typed.prefix(6)) } }
                .accessibilityLabel(setup.aim == .time ? tr("Time in minutes") : units == .miles ? tr("Distance in miles") : tr("Distance in kilometres"))
            Text(setup.aim == .time ? tr("min") : units.short).kitType(.heading)
        }
        .lineLimit(1).dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private func pull(_ p: CGPoint) {
        guard !typing.wrappedValue else { return }
        guard let start = drag else { drag = (p.x, amount, 0); return }
        let n = Int((p.x - start.x) / Self.step)
        guard n != start.steps else { return }
        drag?.steps = n
        let new = moved(start.from, n)
        if new != setup { set(new); Haptics.play(.tick) }
    }
}

// MARK: Loops

/// Looks for loops one after another, and stops when nobody waits for them. What was found is kept while the app is open,
/// so the same distance from the same place is asked for once.
@MainActor @Observable private final class LoopSearch {
    var loops: Loops?
    private(set) var searching = false
    /// Why there is none, when it is not that there is none.
    private(set) var problem: String?
    private static var kept: [Loops] = []
    @ObservationIgnored private var run = 0

    func look(from home: Point, _ asked: Double, by kind: OutingKind) async {
        // A page can come, go and come again before Apple answers once: only the last search counts.
        run += 1
        let mine = run
        problem = nil; searching = true
        defer { if run == mine { searching = false } }
        var l = Self.kept.first { $0.fits(home, asked) } ?? Loops(home: home, asked: asked)
        l.restart(); loops = l
        for bearing in Routes.bearings.dropFirst(l.tried) {
            do {
                let found = try await Routes.loop(from: l.home, metres: asked, bearing: bearing, by: kind)
                guard run == mine else { return }
                loops?.add(found)
                if let now = loops { Self.kept = Self.kept.filter { !$0.fits(home, asked) }.suffix(7) + [now] }
            } catch {
                // With one on the screen nothing has to be said: the others are looked for another time.
                guard run == mine, !Task.isCancelled, loops?.all.isEmpty != false else { return }
                let online = await Here.online()
                if run == mine { problem = online ? tr("Apple Maps did not answer") : tr("You are offline") }
                return
            }
            if Task.isCancelled { return }
        }
    }
}

/// Up to three ways round from here, about as long as was asked for. A swipe or an arrow goes to the next.
private struct LoopsPage: View {
    let kind: OutingKind, setup: WorkoutSetup
    let around: Around
    @State private var search = LoopSearch()
    /// Where the loops begin: at the first good reading. It stays there when the person walks about.
    @State private var start: Point?
    @State private var tries = 0
    @State private var turns = false
    /// The finger on the page: where it set out, and how far it has gone.
    @State private var pull: (from: CGFloat, by: CGFloat)?
    @Environment(\.begin) private var begin
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(Tracker.self) private var tracker: Tracker?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still

    private struct Ask: Equatable { var start: Point?, metres: Double, tries: Int }
    private var loop: Route? { search.loops?.one }
    private var asked: String { setup.words(Say.units).map { "\($0.value) \($0.unit)" } ?? "" }

    var body: some View {
        GeometryReader { g in
            let clock = g.safeAreaInsets.top, large = type.isAccessibilitySize
            VStack(spacing: 0) {
                WayMap(here: start ?? around.here, planned: loop?.points ?? [], foot: Spacing.x32, top: large ? clock : clock + 76, touch: false, draws: true)
                    .overlay(alignment: .top) { WorkoutView.paper(.top).frame(height: clock + Spacing.x64) }
                    .overlay(alignment: .bottom) { WorkoutView.paper(.bottom).frame(height: Spacing.x64) }
                    .overlay(alignment: .topLeading) { BackSign().padding(.leading, Kit.margin).padding(.top, Spacing.x8).padding(.top, clock) }
                    .frame(height: large ? clock + 140 : min(458, max(240, g.size.height + clock - 224)))
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { if let loops = search.loops, loops.one != nil { found(loops, g.size.width) } else { none } }
                        .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Kit.margin).padding(.top, Spacing.x12)
                        .animation(still ? nil : .easeOut(duration: 0.2), value: loop == nil)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .ignoresSafeArea(edges: .top)
            .contentShape(.rect).gesture(Sideways(on: { pulled($0.x) }, off: dropped, flung: { pull?.by += $0 }))
        }
        .background(Kit.paper)
        .actionBar {} main: {
            // While something is recorded there is nothing to start: the way back to it stands at the top.
            if tracker?.live == nil, loop != nil || waits { StartAlong { KitButton(text: tr("Start"), icon: "play.fill", enabled: loop != nil) { go(loop) } } }
        }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .kitSheet(isPresented: $turns) { if let loop { TurnList(route: loop) } }
        .onChange(of: around.start, initial: true) { if start == nil { start = $1 } }
        .task(id: Ask(start: start, metres: setup.metres, tries: tries)) { if let start { await search.look(from: start, setup.metres, by: kind) } }
    }

    private func go(_ loop: Route?) { Haptics.play(.click); begin(Workout(kind: kind, aim: .distance(setup.metres), loop: loop)) }
    // MARK: Found

    @ViewBuilder private func found(_ loops: Loops, _ width: CGFloat) -> some View {
        Text(tr("\(asked) requested")).kitType(.secondary).accessibilityLabel(tr("\(setup.spoken(Say.units) ?? asked) requested"))
        ZStack(alignment: .leading) {
            ForEach(loops.all.indices, id: \.self) { i in
                Reading(value: Say.units.distance(loops.all[i].metres), unit: Say.units.short).accessibilityLabel(Step.Length.distance(loops.all[i].metres).spoken(Say.units))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .offset(x: CGFloat(i - loops.at) * width + along).accessibilityHidden(i != loops.at)
            }
        }
        .frame(minHeight: 72).frame(height: type.isAccessibilitySize ? nil : 72)
        HStack(spacing: 0) {
            // Looking for more, one is not all there is.
            Text(loops.all.count == 1 && search.searching ? tr("Finding more") : tr("\(loops.at + 1) of \(loops.all.count)")).kitType(.text).monospacedDigit().accessibilityIdentifier("which")
            Spacer(minLength: Spacing.x8)
            if loops.all.count > 1 { arrow("arrow.backward", tr("Previous loop"), -1); arrow("arrow.forward", tr("Next loop"), 1) }
        }
        .frame(minHeight: 44)
        (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Spacing.x24))) {
            if loop?.turns.isEmpty == false { KitButton(text: tr("Turns"), style: .quiet) { turns = true } }
            KitButton(text: tr("No route"), style: .quiet) { dismiss() }
        }
        .padding(.top, Spacing.x12)
    }
    private func arrow(_ icon: String, _ name: String, _ by: Int) -> some View {
        let there = has(by)
        return Button { turn(by) } label: { Image(systemName: icon).font(Kit.inter(17, 400)).foregroundStyle(Kit.ink).opacity(there ? 1 : 0.3).frame(width: 44, height: 44, alignment: by > 0 ? .trailing : .center) }
            .buttonStyle(Pressed()).disabled(!there).accessibilityLabel(name)
    }

    private func has(_ by: Int) -> Bool { search.loops.map { $0.all.indices.contains($0.at + by) } ?? false }
    private func turn(_ by: Int) {
        guard has(by) else { return }
        Haptics.play(.tick)
        withAnimation(still ? nil : .settle(0.22)) { search.loops?.at += by; pull = nil }
    }
    /// How far the loops go along with the finger. Past the first and the last they hold back.
    private var along: CGFloat { still ? 0 : pull.map { has($0.by > 0 ? -1 : 1) ? $0.by : $0.by / 4 } ?? 0 }
    private func pulled(_ x: CGFloat) { let from = pull?.from ?? x; pull = (from, x - from) }
    private func dropped() {
        let by = pull?.by ?? 0, to = by > 40 ? -1 : by < -40 ? 1 : 0
        if to != 0, has(to) { turn(to) } else { withAnimation(still ? nil : .settle(0.18)) { pull = nil } }
    }

    // MARK: Not found, or not yet

    /// Something is on its way, so Start stands there and waits.
    private var waits: Bool { start == nil ? around.permission == .allowed : search.problem == nil && search.loops?.finished != true }
    private var free: String { switch kind { case .run: tr("Run without a route"); case .walk: tr("Walk without a route"); case .hike: tr("Hike without a route"); case .ride: tr("Ride without a route") } }
    @ViewBuilder private var none: some View {
        if start == nil {
            switch around.permission {
            case .allowed: Text(tr("Finding GPS")).kitType(.secondary)
            case .notAsked, .approximate: KitButton(text: tr("Use my location"), style: .quiet) { around.ask() }
            case .denied:
                Text(tr("Location is off")).kitType(.text)
                KitButton(text: tr("Open Settings"), style: .quiet) { openURL(URL(string: UIApplication.openSettingsURLString)!) }
            case .restricted, .unavailable: Text(tr("Location is off")).kitType(.text)
            }
        } else if waits {
            Text(tr("Finding a loop")).kitType(.secondary)
        } else {
            Text(search.problem ?? tr("No loop found")).kitType(.text)
            if search.problem != nil { KitButton(text: tr("Try again"), style: .quiet) { tries += 1 } }
            if tracker?.live == nil { KitButton(text: free, style: .quiet) { go(nil) } }
        }
    }
}

/// Every turn of a loop, and how far along it is.
private struct TurnList: View {
    let route: Route
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(tr("Turns")).kitType(.heading).accessibilityAddTraits(.isHeader).padding(.bottom, Spacing.heading)
                ForEach(Array(route.turns.enumerated()), id: \.offset) { FactRow(name: $1.words, value: Say.distance($1.along)) }
            }
            .foregroundStyle(Kit.ink).padding(Kit.margin).padding(.top, Spacing.x8)
        }
        .scrollBounceBehavior(.basedOnSize).presentationDetents([.medium, .large])
    }
}

// MARK: Ready-made

/// A ready-made workout before it starts: its shape, its steps, and Start.
private struct StepsPage: View {
    let workout: Workout
    @Environment(\.begin) private var begin
    @Environment(Tracker.self) private var tracker: Tracker?
    var body: some View {
        ScenePage(tall: 360, words: 120) { SkyGround() } signs: { BackSign(); Spacer(minLength: 0) } content: {
            VStack(alignment: .leading, spacing: 0) {
                PageTitle(Tongue.known(workout.name ?? "")).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                if let all = workout.whole {
                    Label { Text(all.written(Say.units)).kitType(.text, 600).accessibilityLabel(all.spoken(Say.units)) } icon: { Image(systemName: workout.kind.icon).font(.system(size: 17, weight: .medium)) }
                        .labelStyle(Tight()).padding(.top, Spacing.x4)
                }
                WorkoutBars(workout: workout, measured: true).frame(height: 112).padding(.top, Spacing.x32)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(workout.parts.enumerated()), id: \.offset) { i, part in
                        if i > 0 { Hairline() }
                        switch part {
                        case .step(let s): line(s)
                        case .rounds(let n, let pair):
                            HStack(spacing: Spacing.x16) {
                                VStack(alignment: .leading, spacing: 0) { ForEach(Array(pair.enumerated()), id: \.offset) { line($1) } }
                                Text("\(n)×").font(Kit.font("Manrope", 28, 720, .title)).tracking(-1).accessibilityLabel(tr("\(n) rounds"))
                            }
                        }
                    }
                }
                .padding(.top, Spacing.x24)
                Hairline()
                Cues().padding(.top, Spacing.x4)
            }
            .foregroundStyle(Kit.ink).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
        }
        .actionBar {} main: {
            if tracker?.live == nil { StartAlong { KitButton(text: tr("Start"), icon: "play.fill") { Haptics.play(.click); begin(workout) } } }
        }
    }
    /// "Fast 1 min". The first and the last part are easy ones: that they warm up and cool down is said on the way.
    private func line(_ s: Step) -> some View {
        let word = Step(effort: s.effort == .warmUp || s.effort == .coolDown ? .easy : s.effort, length: s.length, kind: s.kind).word(workout.kind)
        return HStack(spacing: Spacing.x16) {
            RoundedRectangle(cornerRadius: 3, style: .continuous).fill(WorkoutBars.colour(s.effort)).frame(width: 6, height: 24)
            NameAndLength(name: word, length: s.length, type: .text)
        }
        .frame(minHeight: 52).accessibilityElement(children: .ignore).accessibilityLabel("\(word), \(s.length.spoken(Say.units))").accessibilityAddTraits(.isStaticText)
    }
}
