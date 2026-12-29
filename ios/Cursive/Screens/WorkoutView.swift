import SwiftUI

/// A workout with no place chosen: three, two, one, then the workout while it is recorded. One large number, a few signs
/// under it and what is under way, on the land it goes over.
struct WorkoutView: View {
    /// What to start. Nil: the one that is being recorded already.
    var workout: Workout? = nil
    @Environment(Tracker.self) private var tracker
    @Environment(WatchLink.self) private var watch: WatchLink?
    /// Where the phone is until the recording has its own first reading.
    @State private var around = Around()
    @State private var finished: Run?
    /// The recording Finish ended, still shown under the summary. It cannot be resumed.
    @State private var over: LiveRun?
    @State private var details = false
    @State private var eye = WorldEye()
    @Environment(\.goHome) private var goHome
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @Environment(\.setUpAgain) private var setUpAgain

    private var live: LiveRun? { over ?? tracker.live }
    private var denied: Bool { live == nil && tracker.location == .denied }

    var body: some View {
        let run = live?.run, way = run.map { r in r.way().compactMap { r.samples[$0].point } } ?? []
        let leg = live.map(Self.leg) ?? workout.flatMap(Self.first), here = way.last ?? around.here
        WorldPage(mood: live?.paused == true ? .paused : .going) { foot in
            World(eye: eye, ahead: live?.planned ?? workout?.loop?.points ?? [], walked: way, you: here, ring: live?.paused == true ? nil : leg?.ring,
                  follows: true, kind: live?.kind ?? workout?.kind ?? .run, foot: foot, colour: live?.paused == true ? 0.35 : 0.8, words: leg?.name ?? "")
        } signs: {
            // While it counts, going back is Cancel.
            if over == nil { if live == nil, setUpAgain != nil { RoundSign("chevron.backward", tr("Back")) { leave() } } else { BackSign() } }
            Spacer(minLength: 0)
            if let live { LiveSign(live: live) }
            WorldSign(eye: eye, follows: true)
        } content: {
            if let live { Glance(live, leg: leg, watch: watch) } else if !denied { ahead }
        } foot: {
            VStack(spacing: 0) { LiveProblems(tracker: tracker, led: denied, settings: settings); controls }
        }
        .kitSheet(isPresented: $details) { if let live { OutingDetails(run: live.run, elapsed: live.elapsed, moving: live.seconds, pace: live.pace) } }
        .navigationDestination(item: $finished) { SummaryView(run: $0, plan: nil) }
        .onAppear {
            tracker.watched = true
            if live == nil { around.follow() }
            // Once: coming back to this screen starts nothing.
            if let workout, live == nil, finished == nil { Task { await tracker.start(workout) } }
        }
        .onDisappear { tracker.watched = false; tracker.cancel(); around.stop() }
        .onChange(of: tracker.counting) { was, n in
            if n != nil { Haptics.play(.tick) } else if was != nil, tracker.live != nil { Haptics.play(.thud); around.stop() }
        }
        // Finished from the Lock Screen while this was open.
        .onChange(of: tracker.elsewhere?.run.id) {
            guard let done = tracker.elsewhere else { return }
            over = done.over; finished = done.run; tracker.elsewhere = nil
        }
    }

    /// Paper rising over an edge of a map or a land: the clock is not read on a street's name, and no edge is seen.
    static func paper(_ edge: UnitPoint) -> some View {
        let stops: [(whole: Double, at: Double)] = edge == .top ? [(1, 0), (0.7, 0.5), (0, 1)] : [(1, 0), (1, 0.14), (0.73, 0.46), (0.08, 0.74), (0, 1)]
        return LinearGradient(stops: stops.map { .init(color: Kit.paper.opacity($0.whole), location: $0.at) }, startPoint: edge, endPoint: edge == .top ? .bottom : .top).allowsHitTesting(false).accessibilityHidden(true)
    }

    /// Three, two, one, where the pace is going to be, over what begins then: nothing moves at Go.
    @ViewBuilder private var ahead: some View {
        let n = tracker.counting
        Glance(big: .init(value: n.map(String.init) ?? " "), leg: workout.flatMap(Self.first))
            .animation(.easeOut(duration: 0.12), value: n)
            .accessibilityElement(children: .ignore).accessibilityLabel(n.map { tr("Starting in \($0)") } ?? tr("Getting ready")).accessibilityAddTraits([.isStaticText, .updatesFrequently])
            .accessibilityIdentifier(n == nil ? "" : "countdown")
    }

    // MARK: What is under way

    /// The step, the turn, or all of what someone set out for. Nothing for a workout with neither.
    static func leg(_ live: LiveRun) -> Leg? {
        if live.complete { return Leg(name: tr("Workout complete"), ring: Ring(part: 1)) }
        guard let workout = live.workout, let coach = live.coach else { return nil }
        return coach.now == nil && live.trip != nil ? live.trip.map { way($0, live) } : aim(workout, coach, left: live.left, seconds: live.timeLeft)
    }
    /// The same before anything is recorded.
    private static func first(_ workout: Workout) -> Leg? { aim(workout, Coach(workout, units: Say.units), left: workout.metres, seconds: workout.seconds) }

    private static func aim(_ workout: Workout, _ coach: Coach, left: Double?, seconds: Double?) -> Leg? {
        let kind = workout.kind
        if let now = coach.now {
            let all = now.step.length, round = coach.round, next = coach.next.map { "\($0.word(kind)) \($0.size(Say.units))" }
            return Leg(name: [now.step.word(kind), round.map { tr("\($0.0) of \($0.1)") }].compactMap { $0 }.joined(separator: Tongue.comma),
                       value: all.timed ? clock(now.left.rounded(.up)) : Say.units.distance(now.left), unit: all.timed ? tr("left") : tr("\(Say.units.short) left"),
                       next: next.map { .init(text: tr("Next \($0)")) }, ring: Ring(part: 1 - now.left / all.value, round: round?.0 ?? 1, rounds: round?.1 ?? 1))
        }
        guard let part = coach.part else { return nil }
        return Leg(name: Tongue.known(workout.title(Say.units)), value: seconds.map { clock($0.rounded(.up)) } ?? left.map { Say.units.distance($0) }, unit: seconds != nil ? tr("left") : left == nil ? nil : tr("\(Say.units.short) left"), ring: Ring(part: part))
    }
    /// On a loop: the next turn and its street, and how much of the way is behind.
    private static func way(_ trip: RoundTrip, _ live: LiveRun) -> Leg {
        let ring = Ring(part: trip.guide.length > 0 ? trip.guide.along / trip.guide.length : 0), left = Say.distance(trip.left)
        if trip.guide.off { return Leg(name: tr("Off the route"), next: .init(icon: "arrow.uturn.backward", text: tr("Go back to the line")), ring: ring) }
        guard let next = live.next else { return Leg(name: tr("Back to the start"), value: Say.units.distance(trip.left), unit: tr("\(Say.units.short) left"), ring: ring) }
        let near = Say.near(next.metres), road = next.turn.words, icon = switch next.turn.way { case .left: "arrow.turn.up.left"; case .right: "arrow.turn.up.right"; case .straight: "arrow.up" }
        return Leg(name: road, icon: icon, value: near, next: .init(text: tr("\(left) left")), ring: ring, said: tr("\(road) in \(near), \(left) left"))
    }

    private func settings() { openURL(URL(string: UIApplication.openSettingsURLString)!) }

    @ViewBuilder private var controls: some View {
        if over != nil { SeaButton(tr("Done")) { goHome(.you) } }
        else if let live { LiveControls(live: live) { details = true } finish: { over = tracker.live; finished = tracker.finish() } }
        else if denied { SeaButton(tr("Open Settings"), action: settings) }
        else { CancelSign { leave() } }
    }
    private func leave() { if let setUpAgain { setUpAgain() } else { dismiss() } }
}

extension Turn {
    /// "Left on Baker Street", or only "Left" where the road has no name.
    var words: String {
        switch way {
        case .left: road.isEmpty ? tr("Left") : tr("Left on \(road)")
        case .right: road.isEmpty ? tr("Right") : tr("Right on \(road)")
        case .straight: road.isEmpty ? tr("Straight on") : tr("Straight on on \(road)")
        }
    }
}
