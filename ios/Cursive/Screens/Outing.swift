import SwiftUI

/// Go: the start of an outing, and the outing while it is recorded (A19 live, option 1). The land fills the top; the
/// numbers are the recording's own, and one that was not measured is left out.
struct TrackingView: View {
    var plan: Plan
    @Environment(Tracker.self) private var tracker
    @State private var finished: Run?
    /// The recording Finish ended, still shown under the summary. It cannot be resumed (audit 13).
    @State private var over: LiveRun?
    /// The recording as it was when the person began to look back, so the line does not move under the finger.
    @State private var past: Run?
    @State private var picked: Int?
    @State private var details = false
    /// How tall the words under the land are.
    @State private var words: CGFloat = 260
    @AppStorage("outingKind") private var kind = OutingKind.hike
    @Environment(\.goHome) private var goHome
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type

    /// The recording in progress, which outlives this screen.
    private var live: LiveRun? { over ?? tracker.live }

    var body: some View {
        // One outing at a time: while another is being recorded, this shows that one.
        let plan = live?.plan ?? plan, run = past ?? live?.run, way = run?.way() ?? []
        let spot = past.flatMap { p in picked.map { p.spot(way[min($0, way.count - 1)]) } }
        // The light of this quarter of an hour.
        let moment = Date(timeIntervalSinceReferenceDate: ((live?.now ?? Clock.now).timeIntervalSinceReferenceDate / 900).rounded() * 900)
        GeometryReader { g in
            let large = type.isAccessibilitySize
            // The land takes whatever the words leave, and never less than two fifths.
            let full = g.size.height + g.safeAreaInsets.top
            VStack(spacing: 0) {
                LandView(place: Point(lat: plan.lat, lon: plan.lon), light: LandLight(at: moment, lat: plan.lat, lon: plan.lon),
                         planned: plan.walk.map { Point(lat: $0[0], lon: $0[1]) }, walked: way.compactMap { run?.samples[$0].point },
                         picked: Binding { picked } set: { look(at: $0) }, quiet: live?.paused == true && spot == nil,
                         room: .init(y: large ? 0.55...0.85 : 0.36...0.74), words: spot.map { Say.spot($0, live?.kind ?? kind) + ", " + Say.distance($0.metres) } ?? "", veil: large ? 88 : 176)
                    .overlay(alignment: .bottom) { LinearGradient(colors: [Kit.paper.opacity(0), Kit.paper], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x64).allowsHitTesting(false) }
                    .overlay(alignment: .top) { header(plan, spot, back: g.safeAreaInsets.top) }
                    .frame(height: large ? full * 0.28 : max(full * 0.4, full - words))
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if large, spot != nil || live == nil { Text(title(plan, spot)).kitType(.title).foregroundStyle(Kit.ink).padding(.bottom, Spacing.x8) }
                        if let spot { looking(spot) } else if let live { now(live, plan) } else { before(plan) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x8)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if spot == nil { words = $0 } }   // the line stays under the finger
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .ignoresSafeArea(edges: .top)
        }
        .background(Kit.paper)
        .safeAreaInset(edge: .bottom, spacing: 0) { controls.padding(.horizontal, Kit.margin).padding(.top, Spacing.x8).padding(.bottom, Spacing.x8).background(Kit.paper) }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .kitSheet(isPresented: $details) { if let live { OutingDetails(run: live.run, elapsed: live.elapsed, moving: live.seconds, pace: live.pace) } }
        .navigationDestination(item: $finished) { SummaryView(run: $0, plan: plan, units: Tracker.units) }
        .onAppear { tracker.watched = true }
        .onDisappear { tracker.watched = false; tracker.cancel() }
    }

    private func look(at i: Int?) {
        if i != nil, past == nil { past = live?.run }
        picked = i
        if i == nil { past = nil }
    }

    // MARK: The top

    private func title(_ plan: Plan, _ spot: Spot?) -> String {
        spot.map { "Earlier · \(Say.time($0.date))" } ?? (live.map { "\(plan.placeName) \($0.kind.rawValue)" } ?? plan.placeName)
    }
    private func header(_ plan: Plan, _ spot: Spot?, back top: CGFloat) -> some View {
        HStack(spacing: Spacing.x4) {
            if over == nil {
                Button { dismiss() } label: { Image(systemName: "chevron.left").font(Kit.headline).frame(width: 32, height: 44, alignment: .leading).contentShape(.rect) }
                    .buttonStyle(.plain).accessibilityLabel("Back")
            }
            if !type.isAccessibilitySize { Text(title(plan, spot)).kitType(.heading, 700).lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader) }
            Spacer(minLength: Spacing.x8)
            if spot != nil {
                Button { look(at: nil) } label: { Text("Back to live").kitType(.secondary, 500).underline().frame(minHeight: 44).contentShape(.rect) }.buttonStyle(.plain)
            } else if let live, !type.isAccessibilitySize {
                let words = live.resting ? ("pause", "Resting") : live.paused ? ("pause", "Paused") : ("location", Self.signal(live.accuracy))
                Label { Text(words.1).lineLimit(1) } icon: { Image(systemName: words.0) }.labelStyle(Tight()).kitType(.secondary, 500).accessibilityIdentifier("signal")
            }
        }
        .foregroundStyle(Kit.ink).padding(.horizontal, Kit.margin).padding(.top, top)
    }
    static func signal(_ accuracy: Double?) -> String {
        switch accuracy { case nil: "Finding GPS"; case .some(..<0): "Finding GPS"; case .some(...10): "GPS strong"; case .some(...Recorder.worstAccuracy): "GPS fair"; default: "GPS weak" }
    }
    private struct Tight: LabelStyle { func makeBody(configuration c: Configuration) -> some View { HStack(spacing: Spacing.x4) { c.icon; c.title } } }

    // MARK: Before Start

    @ViewBuilder private func before(_ plan: Plan) -> some View {
        Words(all: OutingKind.allCases, chosen: $kind) { $0.rawValue.capitalized }
        Text(plan.walk.count > 1 ? "\(Say.distance((plan.walkMetres ?? 0) * 2)) there and back" : "No walking route from the road. Your way is recorded as you go.")
            .kitType(.text).foregroundStyle(Kit.ink).padding(.top, Spacing.x12)
        moment(plan, Clock.now)
        problems
    }
    @ViewBuilder private var problems: some View {
        if let problem = tracker.location.locationProblem {
            Text(problem).kitType(.text).foregroundStyle(Kit.ink).padding(.top, Spacing.x16).accessibilityIdentifier("locationProblem")
            if tracker.location.fixedInSettings { KitButton(text: "Open Settings", style: .quiet) { openURL(URL(string: UIApplication.openSettingsURLString)!) } }
        }
        if let failure = tracker.failure { Text(failure).kitType(.text).foregroundStyle(Kit.ink).padding(.top, Spacing.x16) }
    }

    // MARK: Now

    @ViewBuilder private func now(_ live: LiveRun, _ plan: Plan) -> some View {
        // At the largest text sizes only the first lines are seen without scrolling: the numbers come first.
        if type.isAccessibilitySize { numbers(live); state(live, plan); Text(Self.signal(live.accuracy)).kitType(.text).foregroundStyle(Kit.ink).padding(.top, Spacing.x8) }
        else { state(live, plan); numbers(live) }
        problems
        if over == nil {
            Button { details = true } label: {
                HStack { Text("Splits and details"); Spacer(); Image(systemName: "chevron.right") }.kitType(.text, 550).foregroundStyle(Kit.ink).frame(minHeight: 48).contentShape(.rect)
            }
            .buttonStyle(.plain).padding(.top, Spacing.x8)
        }
    }
    @ViewBuilder private func state(_ live: LiveRun, _ plan: Plan) -> some View {
        if let words = Self.ahead(live, plan) { Text(words).kitType(.heading, 700).foregroundStyle(Kit.ink) }
        if live.resting { row("pause", "Paused while you stand still") }
        else if live.paused, let since = live.pausedAt { row("pause", "Paused at \(Say.time(since))") }
        else { moment(plan, live.now) }
    }
    @ViewBuilder private func numbers(_ live: LiveRun) -> some View {
        let kind = live.kind, pace = live.pace
        Group {
            if live.paused { Reading(value: clock(live.seconds), unit: "moving") }
            else if kind == .run, let pace { Reading(value: Say.units.pace(pace), unit: "/\(Say.units.short) now", size: type.isAccessibilitySize ? 56 : 108) }
            else if kind == .ride, let pace { Reading(value: Say.speed(pace), unit: "\(Say.speedUnit) now") }
            else { Reading(value: Say.units.distance(live.distance), unit: "\(Say.units.short) \(kind.done)") }
        }
        .padding(.vertical, Spacing.x4)
        // The number already leading is not said twice.
        let leads = !live.paused && kind != .hike && pace != nil
        facts([
            live.paused || leads ? ("Distance", Say.distance(live.distance)) : nil,
            live.paused ? ("Elapsed", clock(live.elapsed)) : kind == .run && live.recorder.heart != nil ? nil : ("Moving time", clock(live.seconds)),
            live.paused ? nil : live.recorder.heart.map { ("Heart rate", "\(Int($0.rounded())) bpm") },
            live.paused || kind != .hike ? nil : live.recorder.climb.map { ("Climb", Say.height($0)) },
        ])
    }
    static func ahead(_ live: LiveRun, _ plan: Plan) -> String? {
        let top = plan.kind == .peak ? "the top" : plan.placeName
        func minutes(_ m: Double) -> String { live.distance >= 200 ? live.averagePace.map { " · \(max(1, Int((m * $0 / 60).rounded()))) min" } ?? "" : "" }
        switch live.ahead {
        case .here: return "At \(top)"
        case .place(let m): return "\(Say.distance(m)) to \(top)\(minutes(m))"
        case .back(let m): return "\(Say.distance(m)) back to the start\(minutes(m))"
        case .away(let m): return "\(plan.placeName) is \(Say.distance(m)) away"
        case nil: return nil
        }
    }

    /// A place looked back at.
    @ViewBuilder private func looking(_ s: Spot) -> some View {
        Text("At this point").kitType(.heading, 700).foregroundStyle(Kit.ink)
        let words = Say.spot(s, live?.kind ?? kind, when: false)
        if !words.isEmpty { Text(words).kitType(.text).foregroundStyle(Kit.ink).padding(.top, Spacing.x4).accessibilityIdentifier("spot") }
        Reading(value: Say.units.distance(s.metres), unit: "\(Say.units.short) \((live?.kind ?? kind).done)").padding(.vertical, Spacing.x4)
        facts([("Moving time", clock(s.moving)), s.climb.map { ("Climb", Say.height($0)) }])
    }

    private func facts(_ all: [(String, String)?]) -> some View {
        let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x8)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.x24))
        return row {
            ForEach(all.compactMap { $0 }, id: \.0) { name, value in
                HStack(alignment: .firstTextBaseline, spacing: Spacing.x8) {
                    Text(name).kitType(.secondary)
                    Text(value).kitType(.text, 650).monospacedDigit()
                }
                .lineLimit(1).minimumScaleFactor(0.6).accessibilityElement(children: .combine)
            }
        }
        .foregroundStyle(Kit.ink)
    }
    @ViewBuilder private func moment(_ plan: Plan, _ now: Date) -> some View {
        let left = plan.moment.timeIntervalSince(now), sun = plan.momentName.lowercased()
        if left > 0 {
            let day = Calendar.current.isDate(plan.moment, inSameDayAs: now) ? "" : plan.moment.formatted(.dateTime.weekday(.wide)) + ", "
            row(sun.contains("sunrise") ? "sunrise" : sun.contains("sunset") ? "sunset" : "clock",
                left < 3600 ? "\(plan.momentName) in \(Int((left / 60).rounded(.up))) min" : "\(plan.momentName) \(day.isEmpty ? "at " : day)\(Say.time(plan.moment))")
        }
    }
    private func row(_ icon: String, _ words: String) -> some View {
        HStack(spacing: Spacing.x8) { Image(systemName: icon); Text(words) }.kitType(.text).foregroundStyle(Kit.ink).padding(.top, Spacing.x4).accessibilityElement(children: .combine)
    }

    // MARK: The buttons

    @ViewBuilder private var controls: some View {
        if over != nil { KitButton(text: "Done") { goHome(.you) } }
        else if let live {
            let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Spacing.x8)) : AnyLayout(HStackLayout(spacing: Spacing.x12))
            row {
                Button { look(at: nil); live.toggle(); Haptics.play(.click) } label: {
                    HStack(spacing: Spacing.x8) { Image(systemName: live.paused ? "play.fill" : "pause.fill"); Text(live.paused ? "Resume" : "Pause").lineLimit(1).minimumScaleFactor(0.5) }
                        .font(Kit.inter(17, 550)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 64)
                        .background { RoundedRectangle(cornerRadius: Kit.radiusSmall).fill(Kit.ink) }
                        .contentShape(.rect)
                }
                .buttonStyle(Pressed())
                HoldToFinish(kind: live.kind) { look(at: nil); over = tracker.live; finished = tracker.finish() }
            }
        } else { HoldButton(text: "Start trip") { Task { await tracker.start(plan, kind: kind) } } }
    }
}

/// Everything measured so far, and the splits.
struct OutingDetails: View {
    var run: Run
    var elapsed: Double, moving: Double, pace: Double?
    /// The clock is a little ahead of the last reading: those seconds belong to the split being walked.
    static func splits(_ run: Run, _ moving: Double) -> [Split] {
        var s = run.splits(Say.units.metres)
        if let i = s.indices.last { s[i].seconds += Int(moving.rounded()) - s.reduce(0) { $0 + $1.seconds } }
        return s
    }
    var body: some View {
        let kind = OutingKind(rawValue: run.mode) ?? .hike, last = run.spot(run.samples.count - 1), splits = Self.splits(run, moving)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(run.mode.capitalized) details").kitType(.heading).foregroundStyle(Kit.ink).padding(.bottom, Spacing.heading)
                FactRow(name: "Moving", value: clock(moving))
                FactRow(name: "Elapsed", value: clock(elapsed))
                FactRow(name: "Distance", value: Say.distance(run.metres))
                if let pace { FactRow(name: kind == .ride ? "Speed now" : "Pace now", value: Say.rate(pace, kind)) }
                if run.metres >= 50 { FactRow(name: kind == .ride ? "Average speed" : "Average pace", value: Say.rate(moving / run.metres, kind)) }
                if let climb = run.climb { FactRow(name: "Climb", value: Say.height(climb)) }
                if let height = last.height { FactRow(name: "Elevation", value: "\(Say.height(height)) high") }
                if let heart = last.heart { FactRow(name: "Heart rate", value: "\(Int(heart.rounded())) bpm") }
                if !splits.isEmpty {
                    Text("Splits").kitType(.heading).foregroundStyle(Kit.ink).padding(.top, Spacing.section).padding(.bottom, Spacing.heading)
                    ForEach(Array(splits.enumerated()), id: \.offset) { i, s in
                        FactRow(name: s.metres >= Say.units.metres - 0.01 ? "\(Say.units == .miles ? "Mile" : "Kilometre") \(i + 1)" : "Last \(Say.distance(s.metres))", value: clock(Double(s.seconds)))
                    }
                }
            }
            .padding(Kit.margin)
        }
        .background(Kit.paper)
    }
}

extension Run: Hashable {
    static func == (a: Run, b: Run) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// Finish: what was done, drawn in, and the patch it earned. Done leaves for the You tab; there is no way back
/// to the finished recording (audit 13).
struct SummaryView: View {
    @Environment(\.goHome) private var goHome
    var run: Run
    var plan: Plan
    var units: Units
    @State private var shown = false
    @State private var patch = false

    var body: some View {
        HeroPage(shot: plan.shot, title: plan.placeName, subtitle: run.start.formatted(.dateTime.weekday(.wide).month().day().hour().minute()), height: 360, back: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading) {
                        Ticking(value: shown ? units.distance(run.metres) : "0.00", unit: units.short)
                        Text("Distance").kitType(.secondary).foregroundStyle(Kit.muted)
                    }
                    Spacer()
                    VStack(alignment: .leading) {
                        Ticking(value: shown ? clock(run.elapsed) : "0:00", unit: nil)
                        Text("Time out").kitType(.secondary).foregroundStyle(Kit.muted)
                    }
                    Spacer()
                }
                HStack {
                    Label(run.climb.map { "\(units.height($0)) \(units.climb) climbed" } ?? "Climb not measured", systemImage: "mountain.2").font(Kit.headline)
                    Spacer()
                    if let ele = plan.ele { Text("\(units.height(ele)) \(units.climb) at the top").kitType(.secondary).foregroundStyle(Kit.muted) }
                }
                .foregroundStyle(Kit.ink)
                profile
                if !reached {
                    Text("You did not reach \(plan.placeName), so this outing does not count as a visit.")
                        .kitType(.text).foregroundStyle(Kit.ink).accessibilityIdentifier("notReached")
                }
            }
        }
        .actionBar {
            if reached { KitButton(text: "Done", style: .quiet) { goHome(.you) } }
        } main: {
            if reached { KitButton(text: "Collect your patch", icon: "seal") { patch = true } }
            else { KitButton(text: "Done") { goHome(.you) } }
        }
        .navigationBarBackButtonHidden(true)
        .onAppear { withAnimation(.snappy(duration: 0.9)) { shown = true } }
        .navigationDestination(isPresented: $patch) { PatchView(plan: plan, run: run, units: units) }
    }

    /// The outing counts as a visit. `Outings.save` keeps the visit by the same rule at Finish (audit 8).
    private var reached: Bool { Self.reached(run, plan) }
    static func reached(_ run: Run, _ plan: Plan) -> Bool { run.reached(Point(lat: plan.lat, lon: plan.lon)) }

    /// Height along the way, drawn in when the page opens.
    private var profile: some View {
        let heights = run.trace(60).compactMap(\.height)
        let low = heights.min() ?? 0, span = max(1, (heights.max() ?? 1) - low)
        let points = heights.enumerated().map { CGPoint(x: Double($0.offset) / Double(max(1, heights.count - 1)), y: 1 - ($0.element - low) / span * 0.9) }
        return Group {
            if points.count > 2 {
                RouteLine(points: points, progress: shown ? 1 : 0).stroke(Kit.accent, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                    .animation(.easeOut(duration: 1.2), value: shown).frame(height: 90)
            } else {
                Text("No height was measured on this outing.").kitType(.secondary).foregroundStyle(Kit.muted)
            }
        }
    }
}

/// The patch for a place, and a Story card to share it.
struct PatchView: View {
    @Environment(\.goHome) private var goHome
    var plan: Plan
    var run: Run
    var units: Units
    @State private var hideName = false
    @State private var story: Image?

    var body: some View {
        HeroPage(shot: plan.shot, title: "Patch earned", subtitle: "\(plan.placeName) · \(run.start.formatted(date: .abbreviated, time: .omitted))", height: 300) {
            VStack(spacing: 24) {
                Patch(shot: plan.shot, name: hideName ? "A hidden gem" : plan.placeName, date: run.start).frame(width: 220, height: 220)
                HStack {
                    Text("Hide place name").kitType(.text).foregroundStyle(Kit.ink)
                    Spacer()
                    Toggle("Hide the name", isOn: $hideName).labelsHidden().toggleStyle(KitSwitch())
                }
                if let story {
                    ShareLink(item: story, preview: SharePreview("My patch", image: story)) {
                        Label("Share to Stories", systemImage: "square.and.arrow.up").modifier(PillLook(main: false))
                    }
                }
            }
        }
        .actionBar {} main: { KitButton(text: "Done") { goHome(.you) } }
        .task(id: hideName) { story = render() }
    }

    /// A 1080 x 1920 card for Stories, made on the phone.
    @MainActor private func render() -> Image? {
        let card = StoryCard(plan: plan, run: run, units: units, name: hideName ? nil : plan.placeName)
        let r = ImageRenderer(content: card.frame(width: 360, height: 640))
        r.scale = 3
        return r.uiImage.map { Image(uiImage: $0) }
    }
}

struct Patch: View {
    var shot: Shot?
    var name: String
    var date: Date
    var body: some View {
        ZStack {
            Circle().fill(Tint(shot).deep)
            Photo(shot: shot).clipShape(Circle()).padding(12)
            Circle().strokeBorder(Kit.paper, lineWidth: 4).padding(12)
            VStack {
                Spacer()
                Text(name.uppercased()).font(.system(size: 13, weight: .heavy)).tracking(1).foregroundStyle(Kit.onPhoto)
                    .padding(.horizontal, 12).padding(.vertical, 4).background(Tint(shot).deep, in: .capsule).lineLimit(1).minimumScaleFactor(0.6)
                Text(date.formatted(.dateTime.year())).font(Kit.inter(13, 700)).foregroundStyle(Kit.onPhoto).padding(.bottom, 16)
            }
        }
        .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
    }
}

struct StoryCard: View {
    var plan: Plan, run: Run, units: Units
    var name: String?
    var body: some View {
        // Look Around pictures may be shown only inside the app, so a shared card uses the place's colours instead.
        let shareable = plan.shot?.source == .commons ? plan.shot : nil
        ZStack {
            if shareable != nil { Photo(shot: shareable) } else { LinearGradient(colors: Tint(plan.shot).colours.isEmpty ? [Kit.muted, Kit.ink] : Tint(plan.shot).colours, startPoint: .top, endPoint: .bottom) }
            LinearGradient(colors: [.clear, Tint(plan.shot).deep.opacity(0.9)], startPoint: .center, endPoint: .bottom)
            VStack(spacing: 16) {
                Spacer()
                Patch(shot: shareable, name: name ?? "A hidden gem", date: run.start).frame(width: 150, height: 150)
                if let name { Text(name).kitTitle(30).foregroundStyle(.white) }
                Text("\(units.distance(run.metres)) \(units.short)" + (run.climb.map { " · \(units.height($0)) \(units.climb) climbed" } ?? ""))
                    .font(Kit.headline).foregroundStyle(.white.opacity(0.9))
                Text("Found with Cursive").font(Kit.inter(14, 600)).foregroundStyle(.white.opacity(0.8))
                if let credit = shareable?.credit { Text(credit).font(.system(size: 8)).foregroundStyle(.white.opacity(0.75)) }
                Spacer().frame(height: 28)
            }
        }
        .clipped()
    }
}

