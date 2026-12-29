import SwiftUI

/// The way to the demo, wherever there is something to pay for: its play sign and a few words.
struct SeeDemo: View {
    /// One word on a frosted pill, over a picture.
    var pill = false
    var action: () -> Void
    var body: some View { if pill { button.buttonStyle(FrostPill()) } else { button.buttonStyle(Pressed()) } }
    private var button: some View {
        Button(action: action) {
            HStack(spacing: Spacing.x8) {
                Image(systemName: "play.circle").font(.system(size: pill ? 18 : 20, weight: .regular)).accessibilityHidden(true)
                Text(pill ? tr("Demo") : tr("See how it works")).kitType(pill ? .secondary : .text, 650)
            }
            .foregroundStyle(Kit.ink).frame(minHeight: pill ? 44 : 48)
        }
        .accessibilityIdentifier("seeDemo")
    }
}

/// One made-up morning in twenty seconds, for whoever wants to know what they would pay for (Astra's design, 2026-12-28):
/// the message the night before, a friend, the hour to leave, the walk, the sunrise. One clock stays where it is while the
/// day passes over the land behind it. The walk's line can be drawn along by hand. It opens nothing, saves nothing and
/// asks for nothing, and "Demo" is on the screen all the time: the friend and the forecast are invented.
struct Demo: View {
    /// Where it was opened from, and what it leads to.
    struct Opening: Identifiable {
        /// How its mountain stands there already, as in `FirstLand`; nil over another land, or none.
        var lift: Double?
        /// What its last button says.
        var next: String
        /// It ends on the person's own morning, which waits under it: no button then.
        var own = false
        let id = UUID()
    }
    var from: Opening
    /// On from its end, while it still covers everything.
    var then: () -> Void
    /// Gone from the screen.
    var gone: () -> Void

    @State private var player = DemoPlayer()
    @State private var mountain = Mountain(Mountain.first, sunrise: DemoDay.sunrise)
    @State private var shown = false
    /// Where the words begin, and the screen, in points.
    @State private var top = 560.0
    @State private var screen = CGSize(width: 402, height: 874)
    @State private var scrolled = false
    @AccessibilityFocusState private var reading: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityVoiceOverEnabled) private var voice
    @Environment(\.scenePhase) private var phase

    private func ease(_ seconds: Double) -> Animation { .timingCurve(0.22, 0.65, 0.30, 1, duration: still ? min(0.12, seconds) : seconds) }
    /// Read aloud, it goes on only when it is told to.
    private var spoken: Bool {
        #if DEBUG
        voice || Dump.args.contains("-voiceover")
        #else
        voice
        #endif
    }

    var body: some View {
        ZStack(alignment: .top) {
            DemoLand(player: player, mountain: mountain, raise: max(0, FirstLand.cloud(under: top / screen.height) - FirstLand.cloud(under: DemoDay.top)))
                .onGeometryChange(for: CGSize.self) { $0.size } action: { if $0.height > 0 { screen = $0 } }.ignoresSafeArea()
            veil
            words
            bar
        }
        .foregroundStyle(Kit.ink)
        .contentShape(.rect)
        // The left third goes back, the rest goes on.
        .onTapGesture { at in if !spoken { if at.x < screen.width / 3 { player.previous() } else { player.next() } } }
        .opacity(shown ? 1 : 0)
        .accessibilityElement(children: .contain).accessibilityIdentifier("demo")
        .onChange(of: still, initial: true) { player.still = still }
        .onChange(of: phase) { if phase != .active { player.pause() } }
        .onChange(of: player.over) { if player.over { leave(then) } }
        .onDisappear { player.stop() }
        .task {
            player.own = from.own; player.open(lift: from.lift)
            // Over another land it comes in as cloud, and opens once its own mountain is there.
            if from.lift == nil { withAnimation(ease(0.24)) { shown = true } }
            await mountain.load()
            if from.lift != nil { withAnimation(ease(0.24)) { shown = true } }
            player.begin(paused: spoken)
            if spoken { try? await Task.sleep(for: .milliseconds(500)); reading = true }
        }
    }

    // MARK: Parts

    private var bar: some View {
        HStack {
            RoundSign("xmark", tr("Close")) { leave() }
            Spacer()
            RoundSign(control.icon, control.name, action: control.action)
        }
        .overlay { Text(tr("Demo")).kitType(.text, 650).accessibilityAddTraits(.isHeader) }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, Kit.margin).padding(.top, Spacing.x8)
        .opacity(player.covering ? 0 : 1).animation(ease(0.16), value: player.covering)
    }
    /// The one button for its time: stop, go on, once more; read aloud, a step further.
    private var control: (icon: String, name: String, action: () -> Void) {
        if player.ended { return ("arrow.counterclockwise", tr("Replay"), { player.replay() }) }
        if spoken { return ("chevron.forward", tr("Next"), { player.next(); reading = true }) }
        if player.playing { return ("pause", tr("Pause"), { player.pause() }) }
        return ("play", tr("Resume"), { player.resume() })
    }

    /// The clock at 64 % of the screen, a sentence, and room for the walk and the button, so that nothing ever moves the
    /// clock. Larger text grows upward from the foot, and scrolls once it meets the bar.
    private var words: some View {
        GeometryReader { g in
            let whole = g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    said.accessibilityElement(children: .ignore).accessibilityLabel(tr("Demo, step \(player.moment + 1) of \(DemoDay.moments.count). \(player.clock). \(player.sentence)"))
                        .accessibilityActions { if spoken { Button(tr("Next")) { tell { player.next() } }; Button(tr("Previous")) { tell { player.previous() } } } }
                        .accessibilityFocused($reading).accessibilityIdentifier("demoWords")
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top = max(0, $0) }
                    DemoWalk(player: player).padding(.top, Spacing.x16)
                    Spacer(minLength: Spacing.x16)
                    if !from.own {
                        KitButton(text: from.next) { leave(then) }
                            .opacity(player.ended ? 1 : 0).disabled(!player.ended).accessibilityHidden(!player.ended).animation(ease(0.24), value: player.ended)
                    }
                }
                .frame(minHeight: max(0, g.size.height + g.safeAreaInsets.top - whole * DemoDay.top - Spacing.x12), alignment: .top)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Kit.margin).padding(.top, Spacing.x64).padding(.bottom, Spacing.x12)
                .frame(maxWidth: .infinity, minHeight: g.size.height, alignment: .bottomLeading)
            }
            .scrollBounceBehavior(.basedOnSize).scrollEdgeEffectHidden(true, for: .top)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 1 } action: { scrolled = $1 }
            .clearOfTopBar(scrolled)
        }
        .opacity(player.covering ? 0 : 1).animation(ease(0.16), value: player.covering)
    }
    private var said: some View {
        VStack(alignment: .leading, spacing: Spacing.x8) {
            Text(player.clock).kitType(.hero).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).contentTransition(still ? .opacity : .numericText()).animation(ease(0.24), value: player.clock)
            HStack(spacing: Spacing.x12) {
                SkySign(icon: Self.signs[player.moment].icon, fill: Self.signs[player.moment].look.gradient).id(player.moment).transition(.opacity)
                ZStack(alignment: .leading) {
                    // As tall as the longest of them.
                    ForEach(DemoDay.sentences, id: \.self) { sentence($0).hidden() }
                    if player.begun {
                        sentence(player.sentence).id(player.line)
                            .transition(player.line == 0 && !still ? .asymmetric(insertion: .offset(y: -Spacing.x12).combined(with: .opacity), removal: .opacity) : .opacity)
                    }
                }
            }
            .animation(ease(player.line == 0 ? 0.32 : 0.16), value: player.line).animation(ease(0.32), value: player.begun)
        }
    }
    /// What each moment is about, on the sky of its hour: the message, the friend, the drive, the walk, the sunrise.
    private static let signs: [(icon: String, look: SkyLook)] = [("bell", .colour), ("person.2", .colour), ("car", .night), ("figure.walk", .fog), ("sun.horizon", .colour)]
    private func sentence(_ s: String) -> some View {
        Text(s).kitType(.text, 500).lineHeight(.text).monospacedDigit().fixedSize(horizontal: false, vertical: true)
    }

    /// Paper under the bar and the words, whatever the hour: ink on it is never under 6.8:1.
    private var veil: some View {
        let paper = Kit.paper.opacity(opaque ? 1 : 0.6), none = Kit.paper.opacity(0)
        return GeometryReader { g in
            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    paper.frame(height: g.safeAreaInsets.top + 44)
                    LinearGradient(colors: [paper, none], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x64)
                }
                VStack(spacing: 0) {
                    none.frame(height: max(0, top - Spacing.x64))
                    LinearGradient(colors: [none, paper], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x64)
                    paper
                }
            }
            .ignoresSafeArea()
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    // MARK: Doing

    /// A step taken from the words themselves is read at once.
    private func tell(_ step: () -> Void) {
        step(); AccessibilityNotification.Announcement(tr("Step \(player.moment + 1) of \(DemoDay.moments.count). \(player.clock). \(player.sentence)")).post()
    }

    /// Dissolves into what is under it; what that shows is changed first.
    private func leave(_ change: () -> Void = {}) {
        guard shown else { return }
        change(); player.stop()
        withAnimation(ease(0.24)) { shown = false } completion: { gone() }
    }
}

/// The land and its cloud: drawn again for every picture, and nothing else with them.
private struct DemoLand: View {
    var player: DemoPlayer
    var mountain: Mountain
    /// How much further up the cloud comes, for larger words.
    var raise: Double
    var body: some View {
        let p = player.pose
        FirstLand(mountain: mountain, minute: p.minute, cloud: min(1.3, p.cloud + raise), turn: p.turn, lift: p.lift, drift: player.drift)
    }
}

/// The walk to the lookout. The point goes by itself, and wherever a finger takes it.
private struct DemoWalk: View {
    var player: DemoPlayer
    private static let points = (0...360).map { i in let x = Double(i) / 360; return (index: i, x: x, y: DemoDay.height(x)) }
    var body: some View {
        ZStack {
            if let part = player.part {
                HeightLine(points: Self.points, at: Binding { Int((player.walked * 360).rounded()) } set: { if let i = $0 { player.walk(to: Double(i) / 360) } }, dropped: player.drop)
                    // Eight points more on either side, so the point is whole at both ends of the walk.
                    .mask { GeometryReader { g in Rectangle().frame(width: g.size.width * (part.upperBound - part.lowerBound) + Spacing.x16).offset(x: g.size.width * part.lowerBound - Spacing.x8) } }
                    // A tap here is not a tap on the story.
                    .onTapGesture {}
                    .accessibilityElement(children: .ignore).accessibilityLabel(tr("The walk")).accessibilityValue(player.sentence)
                    .accessibilityAdjustableAction { player.walk(to: min(1, max(0, player.walked + ($0 == .increment ? 0.25 : -0.25)))); player.drop() }
                    .accessibilityIdentifier("demoWalk")
                    .transition(.opacity.animation(.easeOut(duration: 0.16)))
            }
        }
        // A drawing of the way there: from left to right in every language, and its mask with it.
        .frame(height: 64).environment(\.layoutDirection, .leftToRight)
    }
}

/// The demo's morning as numbers: what is said, and how the land stands, at every second of it.
enum DemoDay {
    struct Pose: Equatable {
        /// As in `FirstLand`: minutes from sunrise, the cloud's level, the camera's turn and the land's height on the screen.
        var minute, cloud, turn: Double, lift = 0.0
        func mixed(_ to: Pose, _ k: Double) -> Pose {
            Pose(minute: minute + (to.minute - minute) * k, cloud: cloud + (to.cloud - cloud) * k, turn: turn + (to.turn - turn) * k, lift: lift + (to.lift - lift) * k)
        }
    }
    struct Moment { var starts: Double, moves: Double, pose: Pose }

    static let zone = TimeZone(identifier: "America/Edmonton")!
    /// September 17, 2027 at Mount Assiniboine, where the sun does come up at 7:21.
    static let sunrise = DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: zone, year: 2027, month: 9, day: 17, hour: 7, minute: 21).date!
    /// Where the clock stands, as a part of the screen.
    static let top = 0.64
    static let ends = 20.0
    static let moments = [Moment(starts: 0, moves: 0, pose: Pose(minute: -741, cloud: 0.60, turn: 0.22)),
                          Moment(starts: 3.5, moves: 0.24, pose: Pose(minute: -735, cloud: 0.60, turn: 0.22)),
                          Moment(starts: 6.5, moves: 0.9, pose: Pose(minute: -131, cloud: 0.64, turn: 0.32)),
                          Moment(starts: 10, moves: 0.9, pose: Pose(minute: -22, cloud: 0.60, turn: 0.32)),
                          Moment(starts: 16, moves: 1.6, pose: Pose(minute: 0, cloud: 0.44, turn: 0.44))]
    /// The moment with the walk, and when in it the point goes along.
    static let walking = 3, walk = 11.0...15.0

    static let curve = UnitCurve.bezier(startControlPoint: .init(x: 0.22, y: 0.65), endControlPoint: .init(x: 0.30, y: 1))
    static func eased(_ part: Double) -> Double { part >= 1 ? 1 : part <= 0 ? 0 : curve.value(at: part) }

    static func moment(at t: Double) -> Int { moments.lastIndex { $0.starts <= t } ?? 0 }
    static func walked(at t: Double) -> Double { min(1, max(0, (t - walk.lowerBound) / (walk.upperBound - walk.lowerBound))) }

    static func pose(at t: Double) -> Pose {
        let i = moment(at: t), m = moments[i]
        guard i > 0 else { return m.pose }
        let from = i - 1 == walking ? along(moments[walking].pose, 1) : moments[i - 1].pose
        let there = from.mixed(m.pose, m.moves > 0 ? eased((t - m.starts) / m.moves) : 1)
        return i == walking ? along(there, walked(at: t)) : there
    }
    /// Twelve minutes nearer the sunrise at the lookout, and the cloud a little lower.
    static func along(_ p: Pose, _ walked: Double) -> Pose { var p = p; p.minute += 12 * walked; p.cloud -= 0.06 * walked; return p }

    /// The part of the height line there is: drawn from the road, drawn in again at the lookout.
    static func part(at t: Double) -> ClosedRange<Double>? {
        let i = moment(at: t), since = t - moments[i].starts
        if i == walking { return 0...max(0.001, eased(since / 0.45)) }
        if i == walking + 1, since < 0.32 { return eased(since / 0.32)...1 }
        return nil
    }
    /// The walk's heights, from the road to the lookout.
    static func height(_ x: Double) -> Double { 0.1 + 0.82 * x * x * (3 - 2 * x) + (1 - x) * (0.045 * sin(9 * x) + 0.018 * sin(23 * x)) }

    // MARK: Words

    @MainActor static func time(_ minute: Double) -> String { (sunrise + minute * 60).formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: zone)) }
    @MainActor static func clock(_ moment: Int, walked: Double) -> String { time(moment == walking ? -22 + (12 * walked).rounded(.down) : moments[moment].pose.minute) }
    @MainActor static func sentence(_ moment: Int, walked: Double) -> String {
        switch moment {
        case 0: return tr("Sunrise looks good. Leave by \(time(-131)).")
        case 1: return tr("Maya’s in. “I’ll bring coffee.”")
        case 2: return tr("Time to leave. Feels like \(Trail.degrees(7.8)).")
        case 3:
            let whole = Say.units == .miles ? 0.4 : 0.6, left = ((whole * (1 - walked)) * 10 - 0.001).rounded(.up) / 10
            return left > 0 ? tr("\(String(format: "%.1f", locale: Tongue.locale, left)) \(Say.units.short) to the lookout.") : tr("At the lookout.")
        default: return tr("You beat sunrise by 10 minutes.")
        }
    }
    @MainActor static var sentences: [String] { moments.indices.map { sentence($0, walked: 0) } }
}

/// Keeps the demo's time. What the page shows is told only when it changes; the land is told of every picture.
@MainActor @Observable final class DemoPlayer: Moved {
    private(set) var pose = DemoDay.moments[0].pose
    /// Seconds the cloud has drifted, on from where it was on the page before.
    private(set) var drift = Date.now.timeIntervalSinceReferenceDate
    private(set) var moment = 0
    private(set) var walked = 0.0
    private(set) var part: ClosedRange<Double>?
    private(set) var clock = DemoDay.clock(0, walked: 0)
    private(set) var sentence = DemoDay.sentence(0, walked: 0)
    private(set) var begun = false
    private(set) var playing = false
    private(set) var ended = false
    /// The cloud is closing over it, to open on their own morning; and it has closed.
    private(set) var covering = false
    private(set) var over = false
    /// Which sentence stands there: arriving at the lookout has one of its own.
    private(set) var line = 0
    /// Reduce Motion: five still pictures. Nothing travels, turns or drifts; only the light changes.
    @ObservationIgnored var still = false
    @ObservationIgnored var own = false
    @ObservationIgnored private(set) var t = 0.0
    @ObservationIgnored private var held = false
    @ObservationIgnored private var risen = false
    /// Under Reduce Motion the point goes only where a finger takes it.
    @ObservationIgnored private var hand = 0.0
    /// On the way from where the land stood to where it belongs.
    @ObservationIgnored private var turning: (from: DemoDay.Pose, done: Double, takes: Double)?
    @ObservationIgnored private var link: CADisplayLink?

    /// As the page under it left the land, or all cloud over another one.
    func open(lift: Double?) {
        if still { drift = 0; pose = goal; return }
        pose = goal; if let lift { pose.lift = lift } else { pose.cloud = 1.3 }
    }
    func begin(paused: Bool) {
        begun = true; playing = !paused
        if pose != goal { turn(0.9) }
        run()
    }
    func pause() { playing = false }
    func resume() { playing = true; run() }
    func replay() { go(to: 0); playing = true; run() }
    func next() {
        guard begun, !ended else { return }
        if moment < DemoDay.moments.count - 1 { go(to: moment + 1) } else { t = DemoDay.ends; show(); run() }
    }
    func previous() { if begun, !covering { go(to: max(0, moment - 1)) } }
    /// Taken along the walk by hand: the hour, the distance and the light go with it. Time waits meanwhile.
    func walk(to x: Double) {
        guard moment == DemoDay.walking else { return }
        if !held { held = true; turn(0.2) }
        if still { hand = x } else { t = DemoDay.walk.lowerBound + x * (DemoDay.walk.upperBound - DemoDay.walk.lowerBound) }
        show(); run()
    }
    func drop() { held = false }
    func stop() { link?.invalidate(); link = nil }

    /// Straight to a moment, from however the land stands now. Paused, it is seen as it comes to rest.
    private func go(to i: Int) {
        let m = DemoDay.moments[i], last = i == DemoDay.moments.count - 1
        ended = false; held = false; hand = 0; if i < DemoDay.moments.count - 1 { risen = false }
        turn(0.4)
        t = playing ? m.starts : last && !own ? DemoDay.ends : m.starts + m.moves
        show(); run()
    }
    private func turn(_ seconds: Double) { turning = (pose, 0, still ? 0.12 : seconds) }

    private var goal: DemoDay.Pose {
        if covering { var p = pose; p.cloud = 1.3; return p }
        guard still else { return DemoDay.pose(at: t) }
        let i = DemoDay.moment(at: t), p = DemoDay.moments[i].pose
        return DemoDay.Pose(minute: p.minute + (i == DemoDay.walking ? 12 * hand : 0), cloud: 0.54, turn: 0.32)
    }

    func tick(_ dt: Double) {
        let dt = min(dt, 0.05)
        if playing, !still { drift += dt }
        if playing, !held, !ended { t = min(DemoDay.ends, t + dt) }
        if turning != nil { turning!.done += dt }
        show()
        // At its end the cloud goes on drifting, as on every other screen.
        if turning == nil, !playing || (ended && still) { stop() }
    }

    /// Everything the page shows, as it is at this second.
    private func show() {
        let i = DemoDay.moment(at: t)
        if i != moment { if still { turn(0.12) }; hand = 0; moment = i }
        let walked = still ? hand : DemoDay.walked(at: t), part = still ? (i == DemoDay.walking ? 0...1 : nil) : DemoDay.part(at: t)
        if self.walked != walked { self.walked = walked }
        if self.part != part { self.part = part }
        let clock = DemoDay.clock(i, walked: walked), sentence = DemoDay.sentence(i, walked: walked)
        if self.clock != clock { self.clock = clock }
        if self.sentence != sentence { self.sentence = sentence }
        let line = i * 2 + (i == DemoDay.walking && walked >= 1 ? 1 : 0)
        if self.line != line { self.line = line }

        var new = goal
        if let on = turning {
            if on.done >= on.takes { turning = nil; if covering { over = true } } else { new = on.from.mixed(new, DemoDay.eased(on.done / on.takes)) }
        }
        if pose != new { pose = new }
        // The sun is up.
        if i == DemoDay.moments.count - 1, !risen, Int(new.minute.rounded()) == 0 { risen = true; Haptics.play(.rise) }
        if t >= DemoDay.ends, !ended {
            ended = true
            if own { covering = true; if still { over = true } else { turning = (pose, 0, 0.35) } }
        }
    }
    private func run() {
        guard link == nil else { return }
        let link = CADisplayLink(target: Beat(self), selector: #selector(Beat.tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }
}

extension View {
    /// The demo over this screen, which waits under it as it is. It comes and goes by itself: its cover does not slide.
    func demo(_ from: Binding<Demo.Opening?>, then: @escaping () -> Void = {}) -> some View {
        fullScreenCover(item: from) { opening in
            Demo(from: opening, then: then) { atOnce { from.wrappedValue = nil } }.presentationBackground(.clear)
        }
    }
}

/// Changed at once, with no movement of the system's own.
@MainActor func atOnce(_ change: () -> Void) { var t = Transaction(); t.disablesAnimations = true; withTransaction(t, change) }
