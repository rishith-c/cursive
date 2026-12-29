import SwiftUI

/// Go: the start of an outing to a place, and the outing while it is recorded, on the land it goes over. The numbers are the
/// recording's own, and one that was not measured is left out.
struct TrackingView: View {
    var plan: Plan
    @Environment(Tracker.self) private var tracker
    @Environment(WatchLink.self) private var watch: WatchLink?
    @State private var finished: Run?
    /// The recording Finish ended, still shown under the summary. It cannot be resumed (audit 13).
    @State private var over: LiveRun?
    @State private var details = false
    @State private var eye = WorldEye()
    @AppStorage("outingKind") private var kind = OutingKind.hike
    @Environment(\.goHome) private var goHome
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.openURL) private var openURL

    /// The recording in progress, which outlives this screen.
    private var live: LiveRun? { over ?? tracker.live }
    private var denied: Bool { live == nil && tracker.location == .denied }

    var body: some View {
        // One outing at a time: while another is being recorded, this shows that one.
        let plan = live?.plan ?? plan, run = live?.run, way = run.map { r in r.way().compactMap { r.samples[$0].point } } ?? [], leg = live.map { Self.leg($0, plan) } ?? nil
        WorldPage(mood: live == nil ? .before : live?.paused == true ? .paused : .going) { foot in
            World(eye: eye, ahead: plan.walk.points, walked: way, place: Point(lat: plan.lat, lon: plan.lon), you: way.last, ring: live?.paused == true ? nil : leg?.ring,
                  follows: live != nil, kind: live?.kind ?? kind, room: CGRect(x: Tongue.rightToLeft ? 0.1 : 0.42, y: 0.37, width: 0.48, height: 0.4), foot: foot, colour: live == nil ? 0.85 : live?.paused == true ? 0.35 : 0.8, words: leg?.name ?? "")
        } signs: {
            if over == nil { BackSign() }
            Spacer(minLength: 0)
            if let live { LiveSign(live: live) }
            WorldSign(eye: eye, follows: live != nil)
        } content: {
            if let live { Glance(live, leg: leg, watch: watch) } else { before(plan) }
        } foot: {
            VStack(spacing: 0) { LiveProblems(tracker: tracker, led: denied, settings: settings); controls }
        }
        .kitSheet(isPresented: $details) { if let live { OutingDetails(run: live.run, elapsed: live.elapsed, moving: live.seconds, pace: live.pace) } }
        .navigationDestination(item: $finished) { SummaryView(run: $0, plan: plan) }
        .onAppear { tracker.watched = true }
        .onDisappear { tracker.watched = false; tracker.cancel() }
        .onChange(of: tracker.elsewhere?.run.id) {
            guard let done = tracker.elsewhere else { return }
            over = done.over; finished = done.run; tracker.elsewhere = nil
        }
    }
    private func settings() { openURL(URL(string: UIApplication.openSettingsURLString)!) }

    // MARK: Before Start

    private func before(_ plan: Plan) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(plan.placeName).font(Kit.font("Manrope", 54, 770, .largeTitle)).tracking(-2.8).lineLimit(2).minimumScaleFactor(0.5).dynamicTypeSize(...DynamicTypeSize.accessibility1).accessibilityAddTraits(.isHeader)
            // Side by side; the largest words below each other.
            (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x4)) : AnyLayout(HStackLayout(spacing: Spacing.x24))) {
                Text(plan.walk.count > 1 ? tr("\(Say.distance((plan.walkMetres ?? 0) * 2)) there and back") : tr("No path known. Your way is recorded."))
                if let sun = Self.sun(plan, Clock.now) { HStack(spacing: Spacing.x8) { Image(systemName: sun.icon).font(.system(size: 17, weight: .medium)).accessibilityHidden(true); Text(sun.short) }.accessibilityElement(children: .ignore).accessibilityLabel(sun.words) }
            }
            .kitType(.text, 580).lineLimit(2).minimumScaleFactor(0.7).padding(.top, Spacing.x4)
            VStack(alignment: .leading, spacing: Spacing.x16) { ForEach(OutingKind.allCases, id: \.self) { one($0) } }.padding(.top, type.isAccessibilitySize ? Spacing.x16 : Spacing.x48)
        }
        .padding(.top, Spacing.x24)
    }
    private func one(_ k: OutingKind) -> some View {
        let on = k == kind
        return Button { if !on { kind = k; Haptics.play(.tick) } } label: {
            HStack(spacing: Spacing.x12) {
                Image(systemName: k.icon).font(.system(size: 22, weight: .medium)).foregroundStyle(on ? Kit.ink : .white).frame(width: 54, height: 54)
                    .background(Circle().fill(on ? Kit.sea : Color(hex: "#102832").opacity(0.55))).overlay { if !on { Circle().strokeBorder(.white.opacity(0.32), lineWidth: 1) } }
                Text(k.name).kitType(.text, 640).foregroundStyle(.white)
            }
            .contentShape([.interaction, .accessibility], .rect)
        }
        .buttonStyle(Pressed()).dynamicTypeSize(...DynamicTypeSize.accessibility1).accessibilityLabel(k.name).accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Now

    /// The way to the place or back and how much of it is left, and when the sun is there or how long it takes.
    static func leg(_ live: LiveRun, _ plan: Plan) -> Leg? {
        let peak = plan.kind == .peak, name = plan.placeName, short = Say.units.short, sun = sun(plan, live.now)
        let ring = live.trip.map { Ring(part: $0.guide.length > 0 ? $0.guide.along / $0.guide.length : 0) }
        func next(_ metres: Double?) -> Leg.Next? {
            if let sun { return .init(icon: sun.icon, text: sun.words) }
            guard let metres, live.distance >= 200, let pace = live.averagePace else { return nil }
            return .init(icon: "clock", text: tr("About \(max(1, Int((metres * pace / 60).rounded()))) min"))
        }
        func far(_ name: String, _ m: Double, _ ring: Ring?, away: Bool = false) -> Leg { Leg(name: name, value: Say.units.distance(m), unit: away ? tr("\(short) away") : tr("\(short) left"), next: next(m), ring: ring) }
        return switch live.ahead {
        case .here: Leg(name: peak ? tr("At the top") : tr("At \(name)"), next: next(nil), ring: ring == nil ? nil : Ring(part: 1))
        case .place(let m): far(peak ? tr("To the top") : tr("To \(name)"), m, ring)
        case .back(let m): far(tr("Back to the start"), m, ring)
        case .away(let m): far(name, m, nil, away: true)
        case nil: next(nil).map { Leg(name: name, next: $0) }
        }
    }
    /// What the plan is for, while it is still ahead.
    private static func sun(_ plan: Plan, _ now: Date) -> (icon: String, words: String, short: String)? {
        let left = plan.moment.timeIntervalSince(now), sun = plan.momentName.lowercased(), time = Say.time(plan.moment, plan.clock)
        guard left > 0 else { return nil }
        let name = Tongue.known(plan.momentName), today = plan.calendar.isDate(plan.moment, inSameDayAs: now)
        let at = switch plan.momentName {
        case _ where !today: "\(name) \(plan.moment.formatted(Date.FormatStyle.dateTime.weekday(.wide).at(plan.clock)))\(Tongue.beforeTime)\(time)"
        case "Sunrise": tr("Sunrise at \(time)")
        case "Sunset": tr("Sunset at \(time)")
        case "Golden hour": tr("Golden hour at \(time)")
        case "Clouds below": tr("Clouds below at \(time)")
        case "Morning": tr("Morning at \(time)")
        case "Afternoon": tr("Afternoon at \(time)")
        case "Evening": tr("Evening at \(time)")
        default: name + Tongue.beforeTime + time
        }
        return (sun.contains("sunrise") ? "sunrise" : sun.contains("sunset") ? "sunset" : "clock",
                left < 3600 ? tr("\(name) in \(Int((left / 60).rounded(.up))) min") : at, time)
    }

    @ViewBuilder private var controls: some View {
        if over != nil { SeaButton(tr("Done")) { goHome(.you) } }
        else if let live { LiveControls(live: live) { details = true } finish: { over = tracker.live; finished = tracker.finish() } }
        // Without location nothing can start: the way to allow it takes the button's place.
        else if denied { SeaButton(tr("Open Settings"), action: settings) }
        else if tracker.location != .restricted, tracker.location != .unavailable { StartAlong(land: true) { SeaButton(tr("Start"), icon: "play.fill") { Haptics.play(.click); Task { await tracker.start(plan, kind: kind) } }.accessibilityIdentifier("actionMain") } }
    }
}

/// Turns the land once, to show that a hand can; where a hand has moved it, back to where it was.
struct WorldSign: View {
    var eye: WorldEye
    var follows = false
    var body: some View {
        if eye.held { RoundSign(follows ? "location.north.fill" : "arrow.counterclockwise", follows ? tr("Back to you") : tr("Back to the whole way")) { eye.back() } }
        else if !follows { RoundSign("rotate.3d", tr("Turn the land")) { eye.swing() } }
    }
}

/// Everything measured so far, and the splits.
struct OutingDetails: View {
    var run: Run
    var elapsed: Double, moving: Double, pace: Double?
    private static func title(_ kind: OutingKind) -> String { switch kind { case .run: tr("Run details"); case .walk: tr("Walk details"); case .hike: tr("Hike details"); case .ride: tr("Ride details") } }
    /// The clock is a little ahead of the last reading: those seconds belong to the split being walked.
    static func splits(_ run: Run, _ moving: Double) -> [Split] {
        var s = run.splits(Say.units.metres)
        if let i = s.indices.last { s[i].seconds += Int(moving.rounded()) - s.reduce(0) { $0 + $1.seconds } }
        return s
    }
    var body: some View {
        let kind = OutingKind(rawValue: run.mode) ?? .hike, last = run.spot(run.samples.count - 1), splits = Self.splits(run, moving)
        let all: [Measure?] = [.distance(run.metres), .time(moving), .init(icon: "clock", name: tr("Elapsed"), value: clock(elapsed)), pace.map { .rate($0, kind, now: true) },
                               run.metres >= 50 ? .rate(moving / run.metres, kind) : nil, run.climb.map { .climb($0) },
                               last.height.map { .init(icon: "arrow.up.to.line", name: tr("Elevation"), value: Say.units.height($0).formatted(), unit: Say.units.climb) }, last.heart.map { .heart($0) }]
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(Self.title(kind)).kitType(.heading, 750).foregroundStyle(Kit.ink).accessibilityAddTraits(.isHeader).padding(.bottom, Spacing.x12)
                ForEach(all.compactMap { $0 }) { ValueRow(icon: $0.icon, name: $0.name, value: $0.value, more: $0.unit) }
                if !splits.isEmpty {
                    PartHead(tr("Splits")).padding(.top, Spacing.x24).padding(.bottom, Spacing.x4)
                    SplitBars(splits: splits)
                }
            }
            .padding(Kit.margin).padding(.top, Spacing.x8)
        }
        .background(Kit.paper)
    }
}

extension Run: Hashable {
    static func == (a: Run, b: Run) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

/// The patch for a place, and a Story card to share it.
struct PatchView: View {
    @Environment(\.goHome) private var goHome
    var plan: Plan
    var run: Run
    var units: Units
    @State private var hideName = false
    @State private var story: Image?
    @State private var land: UIImage?

    var body: some View {
        PaperPage {
            VStack(spacing: Spacing.x4) {
                Patch(shot: plan.shot, land: land).framed().frame(width: 256, height: 256).padding(.bottom, Spacing.x24)
                PageTitle(hideName ? tr("A hidden gem") : plan.placeName).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                Text(Say.day(run.start, zone: run.local)).kitType(.text).foregroundStyle(Kit.muted)
            }
            .frame(maxWidth: .infinity).padding(.top, Spacing.x16).padding(.bottom, Spacing.x32)
            SwitchLine(icon: "eye.slash", text: tr("Hide place name"), on: $hideName)
        }
        .actionBar {} main: {
            HStack(spacing: Spacing.x12) {
                KitButton(text: tr("Done")) { goHome(.you) }
                if let story { ShareLink(item: story, preview: SharePreview(tr("My patch"), image: story)) { RoundFace(icon: "square.and.arrow.up") }.buttonStyle(Pressed()).accessibilityLabel(tr("Share")) }
            }
        }
        .task(id: hideName) {
            // Also where there is a photo that may not be shared: the card then shows the land.
            if land == nil { land = await LandStill.image(of: Point(lat: plan.lat, lon: plan.lon), on: run.start, side: 640) }   // also fills the Story card
            story = render()
        }
    }

    /// A 1080 x 1920 card for Stories, made on the phone.
    @MainActor private func render() -> Image? {
        let card = StoryCard(plan: plan, run: run, units: units, name: hideName ? nil : plan.placeName, land: land)
        let r = ImageRenderer(content: card.frame(width: 360, height: 640))
        r.scale = 3
        return r.uiImage.map { Image(uiImage: $0) }
    }
}

/// The place itself, cut round.
struct Patch: View {
    var shot: Shot?
    /// Shown where there is no photo: the place's own land (`LandStill`).
    var land: UIImage?
    var body: some View {
        Group {
            if shot != nil { Photo(shot: shot) }
            else if let land { Image(uiImage: land).resizable().scaledToFill() }
            // Neither is known: the flag that marks the place on every route.
            else { GeometryReader { g in ZStack { Kit.warm; Image(systemName: "flag").resizable().scaledToFit().foregroundStyle(Kit.ink).frame(width: g.size.width * 0.36) } } }
        }
        .clipShape(.circle).accessibilityHidden(true)
    }
    /// As something earned: in a thin ring of sea glass.
    func framed() -> some View { padding(Spacing.x8).background(Circle().fill(Kit.paper)).overlay { Circle().strokeBorder(Kit.sea, lineWidth: 2) } }
}

/// The patch on its morning sky, to share: where, how far, how long and how high.
struct StoryCard: View {
    var plan: Plan, run: Run, units: Units
    var name: String?
    var land: UIImage?
    var body: some View {
        // Look Around pictures may be shown only inside the app, so a shared card shows the place's land instead.
        let shareable = plan.shot?.source == .commons ? plan.shot : nil
        ZStack {
            Kit.paper
            SkyGround()
            VStack(spacing: 0) {
                Spacer()
                Patch(shot: shareable, land: land).framed().frame(width: 264, height: 264)
                Text(name ?? tr("A hidden gem")).kitTitle().multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6).padding(.top, Spacing.x32)
                Text(Say.day(run.start, zone: run.local)).kitType(.text).foregroundStyle(Kit.muted).padding(.top, Spacing.x4)
                Measures(all: [.distance(run.metres), .time(run.seconds), run.climb.map { .climb($0) }].compactMap { $0 }, tall: true).padding(.horizontal, Spacing.x32).padding(.top, Spacing.x32)
                Spacer()
                Text("Cursive").font(Kit.font("Manrope", 20, 750, .title3)).tracking(-0.8)
                if let credit = shareable == nil ? land.map({ _ in Relief.credit }) : shareable?.credit { Text(credit).font(.system(size: 8)).foregroundStyle(Kit.muted).lineLimit(1).padding(.top, Spacing.x4) }
            }
            .foregroundStyle(Kit.ink).padding(.horizontal, Kit.margin).padding(.vertical, Spacing.x32)
        }
        .environment(\.dynamicTypeSize, .large).clipped()
    }
}
