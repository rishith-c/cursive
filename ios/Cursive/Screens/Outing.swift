import SwiftData
import SwiftUI

/// Go: the outing is recorded with the tracking built for runs, with the place's photo and tint behind it.
struct TrackingView: View {
    var plan: Plan
    @State private var live: LiveRun
    @State private var health = Health()
    @State private var finished: Run?
    @State private var started = false
    /// Set by Finish: a finished outing cannot be resumed (audit 13).
    @State private var over = false
    @Environment(\.goHome) private var goHome
    private let units: Units = Locale.current.measurementSystem == .metric ? .kilometres : .miles

    init(plan: Plan) {
        self.plan = plan
        let route = plan.walk.count > 1
            ? Route(name: plan.placeName, metres: plan.walkMetres ?? 0, points: plan.walk.map { Point(lat: $0[0], lon: $0[1]) }, turns: []) : nil
        _live = State(initialValue: LiveRun(name: plan.placeName, target: plan.walkMetres ?? 0, route: route,
                                            units: Locale.current.measurementSystem == .metric ? .kilometres : .miles, demo: nil))
    }

    var body: some View {
        let toMoment = max(0, plan.moment.timeIntervalSince(live.now))
        HeroPage(shot: plan.shot, title: plan.placeName, subtitle: plan.momentName, bar: "Tracking", height: 320) {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Ticking(value: live.current.climb.map { "\(units.height($0))" } ?? "–", unit: units.climb)
                        Text("Climbed").kitType(.secondary).foregroundStyle(Kit.muted)
                    }
                    Spacer()
                    Rectangle().fill(Kit.line).frame(width: 1, height: 70)
                    Spacer()
                    VStack(alignment: .leading, spacing: 4) {
                        Ticking(value: toMoment > 3600 ? clock(toMoment) : "\(Int((toMoment / 60).rounded(.up)))", unit: toMoment > 3600 ? nil : "min")
                        Text("To \(plan.momentName.lowercased())").kitType(.secondary).foregroundStyle(Kit.muted)
                    }
                    Spacer()
                }
                route
                HStack(spacing: 8) {
                    Text("\(units.distance(live.distance)) \(units.short) walked").font(Kit.headline.monospacedDigit())
                    Text("·").foregroundStyle(Kit.muted)
                    Text("\(clock(live.seconds)) elapsed").font(Kit.headline.monospacedDigit())
                }
                .foregroundStyle(Kit.ink).frame(maxWidth: .infinity)
                if let a = live.accuracy, a > 30 { Text("GPS is weak here, so distance may be off.").kitType(.secondary).foregroundStyle(Kit.muted) }
            }
        }
        .actionBar {
            if started && !over { KitButton(text: live.paused ? "Resume" : "Pause", icon: live.paused ? "play.fill" : "pause.fill", style: .quiet) { live.toggle() } }
        } main: {
            if over { KitButton(text: "Done") { goHome(.you) } }
            else if started { KitButton(text: "Finish", icon: "flag") { Haptics.play(.thud); over = true; finished = live.finish() } }
            else { HoldButton(text: "Start trip") { started = true; live.begin(health: health) } }
        }
        .navigationDestination(item: $finished) { SummaryView(run: $0, plan: plan, units: units) }
    }

    /// The way up, dotted, with what you have walked drawn over it in the one bright colour.
    private var route: some View {
        let shape = RouteLine.fit(plan.walk)
        let done = plan.walkMetres.map { $0 > 0 ? min(1, live.distance / $0) : 0 } ?? 0
        return ZStack {
            RouteLine(points: shape, progress: 1).stroke(Kit.ink.opacity(0.5), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 7]))
            RouteLine(points: shape, progress: done).stroke(Kit.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                .animation(.easeInOut(duration: 0.8), value: done)
        }
        .frame(height: shape.isEmpty ? 0 : 220)
        .overlay { if shape.isEmpty { Text("No walking route from the road; the walk is recorded as you go.").kitType(.secondary).foregroundStyle(Kit.muted) } }
    }
}

extension Run: Hashable {
    static func == (a: Run, b: Run) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// Finish: what was done, drawn in, and the patch it earned. Done leaves for the You tab; there is no way back
/// to the finished recording (audit 13).
struct SummaryView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.goHome) private var goHome
    var run: Run
    var plan: Plan
    var units: Units
    @State private var shown = false
    @State private var patch = false

    var body: some View {
        HeroPage(shot: plan.shot, title: plan.placeName, subtitle: run.start.formatted(.dateTime.weekday(.wide).month().day().hour().minute()), bar: "Outing summary", height: 360, back: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading) {
                        Ticking(value: shown ? units.distance(run.metres) : "0.00", unit: units.short)
                        Text("Distance").kitType(.secondary).foregroundStyle(Kit.muted)
                    }
                    Spacer()
                    VStack(alignment: .leading) {
                        Ticking(value: shown ? clock(run.seconds) : "0:00", unit: nil)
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
        .onAppear {
            withAnimation(.snappy(duration: 0.9)) { shown = true }
            // Been there: only an outing that reached the place goes into the history on the phone (audit 8).
            if reached { context.place(for: plan.gem).visit(run.start) }
        }
        .navigationDestination(isPresented: $patch) { PatchView(plan: plan, run: run, units: units) }
    }

    /// The recording came within `SummaryView.near` of the place.
    private var reached: Bool { Self.reached(run, plan) }
    static let near = 200.0
    static func reached(_ run: Run, _ plan: Plan) -> Bool {
        let place = Point(lat: plan.lat, lon: plan.lon)
        return run.samples.contains { $0.point.map { $0.distance(to: place) <= near } ?? false }
    }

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

