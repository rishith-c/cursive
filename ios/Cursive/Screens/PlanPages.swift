import MessageUI
import SwiftUI

/// A time of the day: when to leave, to be there, the light. `way` is what lies between it and the next one.
struct Stop: Identifiable {
    struct Way {
        var icon: String, name: String, length: String
        @MainActor static func drive(_ length: String) -> Way { Way(icon: "road.lanes", name: tr("Drive"), length: length) }
        @MainActor static func walk(_ length: String) -> Way { Way(icon: "figure.walk", name: tr("Walk##the way on foot"), length: length) }
    }
    var id: String { name }
    var icon: String, name: String, at: Date
    var zone = TimeZone.current, light = false
    var said: String?
    /// Being found out: a quiet bar stands in for the time.
    var waits = false
    var way: Way?
    @MainActor var time: String { said ?? Say.time(at, zone) }
}

/// Leave, arrive and the light side by side, joined by a line that runs from blue into sea glass; over it how long the drive
/// is, and how far the walk.
struct Stops: View {
    var all: [Stop]
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        if type.isAccessibilitySize {
            VStack(spacing: 0) {
                ForEach(all) { s in
                    ValueRow(icon: s.icon, name: s.name, value: s.waits ? "…" : s.time)
                    if let way = s.way { ValueRow(icon: way.icon, name: way.name, value: way.length) }
                }
            }
        } else {
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(all.enumerated()), id: \.element.id) { i, s in
                    if i > 0 { line(all[i - 1].way, last: i == all.count - 1) }
                    VStack(spacing: Spacing.x4) {
                        Image(systemName: s.icon).font(.system(size: 23, weight: .regular)).foregroundStyle(s.light ? Kit.deep : Kit.ink).frame(height: 32)
                        Text(s.name).kitType(.fine).foregroundStyle(Kit.muted)
                        Text(s.waits ? " " : s.time).font(Kit.font("Manrope", 18, 740, .body)).tracking(-0.7).monospacedDigit().contentTransition(.numericText())
                            .overlay { if s.waits { RoundedRectangle(cornerRadius: 4).fill(Kit.track).frame(width: 48, height: 8) } }
                    }
                    .lineLimit(1).minimumScaleFactor(0.7).frame(width: 88)
                    .accessibilityElement(children: .ignore).accessibilityLabel("\(s.name) \(s.waits ? tr("Checking") : s.time)").accessibilityAddTraits(.isStaticText)
                }
            }
            .animation(.easeOut(duration: 0.25), value: all.map(\.waits))
        }
    }
    private func line(_ way: Stop.Way?, last: Bool) -> some View {
        Capsule().fill(LinearGradient(colors: last ? [Color(hex: "#45708a"), Kit.sea] : [Color(hex: "#8aa6ae"), Color(hex: "#45708a")], startPoint: .leading, endPoint: .trailing)).frame(height: 2)
            .overlay(alignment: .bottom) {
                if let way {
                    Text(way.length).kitType(.fine, 550).foregroundStyle(Kit.soft).lineLimit(1).minimumScaleFactor(0.7).frame(width: 88, height: 32, alignment: .bottom).padding(.bottom, Spacing.x8)
                        .accessibilityLabel("\(way.name) \(way.length)")
                }
            }
            .frame(height: 32).padding(.horizontal, -Spacing.x12)
    }
}

/// The parts of a day under one another, their signs joined as they follow: a line for a drive, dots for a walk, going
/// over into the light.
struct DayLine: View {
    struct Part: Identifiable {
        var id: String { name + detail }
        var icon: String, name: String
        /// nil while it is being found out.
        var value: String?
        var detail = "", dots = false, light = false
    }
    var parts: [Part]
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(parts.enumerated()), id: \.element.id) { i, p in
                row(p).background(alignment: .topLeading) { if i < parts.count - 1 { join(p.dots, light: parts[i + 1].light) } }
            }
        }
        .animation(.easeOut(duration: 0.25), value: parts.map(\.value))
    }

    private func row(_ p: Part) -> some View {
        let large = type.isAccessibilitySize
        return HStack(alignment: .top, spacing: Spacing.x12) {
            Image(systemName: p.icon).font(.system(size: 20, weight: .regular)).foregroundStyle(p.light ? Kit.deep : Kit.ink).frame(width: 28, height: 24)
            (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.x8))) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(p.name).kitType(.text, 550)
                    if !p.detail.isEmpty { Text(p.detail).kitType(.secondary).foregroundStyle(Kit.muted) }
                }
                if !large { Spacer(minLength: 0) }
                Text(p.value ?? " ").kitType(.text, 700).monospacedDigit().contentTransition(.numericText())
                    .overlay(alignment: .trailing) { if p.value == nil { RoundedRectangle(cornerRadius: 4).fill(Kit.track).frame(width: 48, height: 8) } }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, Spacing.x24).frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel(p.detail.isEmpty ? p.name : "\(p.name), \(p.detail)").accessibilityValue(p.value ?? tr("Checking"))
    }

    /// From one sign down to the next, as far as the row is tall.
    private func join(_ dots: Bool, light: Bool) -> some View {
        Line().stroke(light ? Kit.deep : Color(hex: "#b4beba"), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: dots ? [0.1, 5] : []))
            .frame(width: 28).padding(.top, Spacing.x24).padding(.bottom, Spacing.x4).accessibilityHidden(true)
    }
    private struct Line: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.midX, y: r.minY)); $0.addLine(to: CGPoint(x: r.midX, y: r.maxY)) } } }
}

/// The way there on the land as it is, turned and brought nearer by hand, and the times of the day under it.
struct RoutePage: View {
    var plan: Plan
    /// The newest forecast for its hour; without one, the plan's own from when it was made.
    var weather: String?
    @State private var trace: Trace
    @State private var mover: LandMover
    @State private var eye = WorldEye()
    @State private var whole = false

    init(plan: Plan, weather: String?) {
        self.plan = plan; self.weather = weather
        let way = Self.way(plan)
        _trace = State(initialValue: Trace(points: way))
        // Gone at one pace: only how far each place is counts.
        var d = 0.0
        let samples = way.indices.map { i in if i > 0 { d += way[i - 1].distance(to: way[i]) }; return Sample(t: d, d: d, point: way[i]) }
        _mover = State(initialValue: LandMover(Replay(Run(start: plan.moment, name: "", samples: samples), way: Array(way.indices), unit: 1_000)))
    }
    /// The walk; where there is none, the end of the drive.
    private static func way(_ plan: Plan) -> [Point] {
        let place = Point(lat: plan.lat, lon: plan.lon), walk = plan.walk.points
        return walk.count > 1 ? walk : plan.drive.suffix(60).points.filter { let o = $0.offset(from: place); return hypot(o.x, o.y) < 3_000 }
    }

    var body: some View {
        if trace.points.count > 1 {
            ScenePage(tall: 470, words: 372) {
                Melt(from: 0.66, soft: false) { land(eye, CGRect(x: 0.14, y: 0.3, width: 0.72, height: 0.3), 140, rests: whole) }
            } signs: {
                BackSign()
                Spacer(minLength: 0)
                if eye.held { WorldSign(eye: eye) }
                PlaySign(mover: mover, eye: eye, name: tr("Follow the route"))
                WholeSign(open: $whole)
            } content: {
                VStack(alignment: .leading, spacing: 0) {
                    PageTitle(tr("Route")).accessibilityAddTraits(.isHeader).padding(.bottom, Spacing.x24)
                    page
                }
                .foregroundStyle(Kit.ink).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
            }
            .fullScreenCover(isPresented: $whole) {
                WholeWorld { land($0, World.wide, $1) } foot: { WholeWords(name: plan.placeName.bare, mover: mover, eye: $0, play: tr("Follow the route")) }
            }
            .onChange(of: mover.plays) { if !$1, mover.place == nil { Haptics.play(.thud) } }
            .onAppear { mover.shown = true }.onDisappear { if !whole { mover.shown = false } }
            // How high it goes, so that a summit stands in the picture and not above it.
            .task { if trace.heights.isEmpty, let land = await Hike.measure(trace.points.map { [$0.lat, $0.lon] }, metres: nil) { trace = trace.over(land) } }
        } else { PaperPage(title: tr("Route")) { page } }
    }
    private func land(_ eye: WorldEye, _ room: CGRect, _ foot: CGFloat, rests: Bool = false) -> some View {
        TraceWorld(eye: eye, mover: mover, trace: trace, place: Point(lat: plan.lat, lon: plan.lon), planned: true, room: room, foot: foot, rests: rests)
    }

    @ViewBuilder private var page: some View {
        if !plan.steps.isEmpty {
            DayLine(parts: plan.steps.map { s in
                let light = s.title == plan.momentName
                return .init(icon: Self.icon(s.title) ?? Sun.near(s.time, lat: plan.lat, lon: plan.lon)?.icon ?? "flag", name: Plan.shown(s.title), value: s.title == "Leave" ? PlanMath.leaving(s.time, for: plan.moment, there: plan.clock) : Say.time(s.time, plan.clock), detail: plan.said(s), dots: s.title == "Walk", light: light)
            })
            if let local = plan.localTime { Text(local).kitType(.fine).foregroundStyle(Kit.muted).padding(.bottom, Spacing.x8).accessibilityIdentifier("localTime") }
            Hairline().padding(.bottom, Spacing.x8)
        }
        if let w = weather ?? plan.weather { fact("thermometer.medium", tr("Weather"), w); WeatherMark() }
        if let parking = plan.park.map({ tr("Parking: \($0). Check signs for fees and hours.") }) ?? plan.parking { fact("parkingsign", tr("Parking"), parking) }
        if let meet = plan.meet { fact("person.2", tr("Meet first"), meet) }
        ForEach(plan.notes, id: \.self) { Text(Plan.shown($0)).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).padding(.vertical, Spacing.x8) }
    }
    private static func icon(_ step: String) -> String? {
        switch step { case "Leave": "house"; case "Arrive": "mappin.and.ellipse"; case "Walk": "figure.walk"; case "Set up": "binoculars"; case "Coffee": "cup.and.saucer"; default: nil }
    }
    private func fact(_ icon: String, _ name: String, _ words: String) -> some View {
        SignRow(icon: icon, text: words, leads: false).accessibilityElement(children: .ignore).accessibilityLabel("\(name), \(words)")
    }
}

extension Plan {
    /// The words of a step, from the plan's own numbers: a friend's plan was made in another language, and maybe in miles.
    @MainActor func said(_ s: Step) -> String {
        switch s.title {
        case "Leave": [driveMinutes.map { tr("\($0) min drive") }, driveMetres.map(Gem.distance)].compactMap { $0 }.joined(separator: Tongue.comma)
        case "Arrive": park.map { tr("Park at \($0)") } ?? (parking == nil ? tr("Look for parking near \(placeName)") : s.detail)
        case "Walk": walkMetres.flatMap { m in walkMinutes.map { tr("\(Say.distance(m)), about \($0) min") } } ?? s.detail
        case "Set up": [.peak, .view].contains(kind) ? tr("At \(placeName), facing the light") : tr("At \(placeName)")
        default: s.detail
        }
    }
}

/// What to bring, a sign and a word each.
struct BringPage: View {
    var plan: Plan
    var body: some View { PaperPage(title: tr("Bring")) { ForEach(plan.bring, id: \.self) { SignRow(icon: Self.icon($0), text: Plan.shown($0), leads: false) } } }
    /// For the things `PlanMath.bring` names.
    private static func icon(_ thing: String) -> String {
        let signs = [("water", "waterbottle"), ("layer", "jacket"), ("headlamp", "flashlight.on.fill"), ("rain", "umbrella"), ("sunscreen", "sun.max"), ("snow", "snowflake"), ("shoes", "shoe"), ("swim", "figure.pool.swim")]
        return signs.first { thing.localizedCaseInsensitiveContains($0.0) }?.1 ?? "backpack"
    }
}

/// Who is coming, with their answers. Whoever made the plan can write to all of them at once.
struct PeoplePage: View {
    @Environment(Social.self) private var social
    var plan: Plan
    @State private var everyone = false

    var body: some View {
        PaperPage(title: tr("Who’s in")) {
            if let shared = social.shared(plan) {
                let me = social.me?.id
                ForEach(shared.coming) { m in
                    member(m, m.user_id == shared.owner ? tr("Host") : m.rsvp == .maybe ? tr("Maybe") : tr("In"), me: m.user_id == me)
                }
                if social.hosts(shared) { ForEach(shared.plan_members.filter { $0.rsvp == .invited }) { m in member(m, tr("Asked")) } }
            } else { row(tr("You"), tr("Host")) { Initials(name: tr("You"), size: 48) } }
            ForEach(plan.crew) { p in row(p.name, nil) { Initials(name: p.name, size: 48) } }
            // Messages only where the device can send texts; elsewhere the share sheet (`WhosIn` does the same).
            if !plan.crew.isEmpty, social.mayMove(plan) {
                Hairline().padding(.vertical, Spacing.x8)
                let all = SignRow(icon: "message", text: tr("Message everyone"))
                if MFMessageComposeViewController.canSendText() { Button { everyone = true } label: { all } } else { ShareLink(item: plan.message) { all } }
            }
        }
        .sheet(isPresented: $everyone) { Composer(recipients: plan.crew.compactMap(\.phone), body: plan.message).ignoresSafeArea() }
    }
    /// Anyone but you opens, to report or block: a link can bring a stranger.
    @ViewBuilder private func member(_ m: Member, _ answer: String, me: Bool = false) -> some View {
        let line = row(me ? tr("You") : m.called(social.friends), answer) { Avatar(m, size: 48) }
        if !me, let p = m.profiles { NavigationLink { FriendPage(profile: p) } label: { line.contentShape(.rect) }.buttonStyle(Pressed()) } else { line }
    }
    private func row(_ name: String, _ answer: String?, @ViewBuilder face: () -> some View) -> some View {
        HStack(spacing: Spacing.x16) {
            face()
            Whole(name).kitType(.text, 600).frame(maxWidth: .infinity, alignment: .leading)
            if let answer { Text(answer).kitType(.secondary).foregroundStyle(Kit.muted).lineLimit(1).minimumScaleFactor(0.6).layoutPriority(1) }
        }
        .frame(minHeight: 72).accessibilityElement(children: .combine)
    }
}
