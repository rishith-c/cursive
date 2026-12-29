import SwiftUI

// What is on the page while an outing is recorded: the same for a workout from anywhere and on the way to a place.

/// What is under way now: a step, the way to a turn or to the place, or all of the workout. It stands beside the person on
/// the land, and `ring` is how much of it is behind, round them on the ground.
struct Leg {
    /// "Fast, 3 of 6".
    var name: String
    /// A sign before the number: a turn.
    var icon: String?
    /// What is left of it, and the words behind it.
    var value: String?
    var unit: String?
    /// What comes next: a sign, and the words.
    var next: Next?
    struct Next { var icon: String? = nil; var text: String }
    /// Nil: there is no end to measure it by.
    var ring: Ring?
    /// As it is heard, where a sign says a part of it.
    var said: String?
}

/// The step or the way beside the person: what it is, one number, and one quiet line.
private struct LegSign: View {
    var leg: Leg
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(leg.name).kitType(.text, 640).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            if let value = leg.value {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.x8) {
                    if let icon = leg.icon { Image(systemName: icon).font(.system(size: 28, weight: .bold)).accessibilityHidden(true) }
                    Text(value).font(Kit.font("Manrope", 40, 770, .largeTitle)).tracking(-2).monospacedDigit().contentTransition(.numericText())
                    if let unit = leg.unit { Text(unit).kitType(.text, 560) }
                }
                .lineLimit(1).minimumScaleFactor(0.5)
            }
            if let next = leg.next {
                HStack(spacing: Spacing.x8) {
                    if let icon = next.icon { Image(systemName: icon).font(.system(size: 15, weight: .medium)).accessibilityHidden(true) }
                    Text(next.text).kitType(.secondary, 560).monospacedDigit()
                }
                .lineLimit(2).padding(.top, leg.value == nil ? Spacing.x4 : 0)
            }
        }
        .frame(maxWidth: 176, alignment: .leading).dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .ignore).accessibilityLabel(leg.said ?? [leg.name, [leg.value, leg.unit].compactMap { $0 }.joined(separator: " "), leg.next?.text ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(.isStaticText).accessibilityIdentifier("cue")
    }
}

/// What is read while moving: one very large number, a second under it, one quiet line, and beside the person what is under
/// way. Paused, or counting down, they stand in the middle of the sky.
struct Glance: View {
    struct Number { var value: String; var unit: String? = nil; var said: String? = nil }
    var big: Number
    var second: Number?
    var all: [Measure] = []
    /// The heart rate, larger than the rest of the line.
    var heart: Measure?
    /// The watch records along.
    var wrist = false
    var leg: Leg?
    /// Over the number, in the middle.
    var state: (icon: String, words: String)?
    var middle = false

    var body: some View {
        VStack(alignment: middle ? .center : .leading, spacing: 0) {
            if let state { HStack(spacing: Spacing.x8) { Image(systemName: state.icon).font(.system(size: 14, weight: .bold)).accessibilityHidden(true); Text(state.words).kitType(.text, 650).lineLimit(1).minimumScaleFactor(0.7) }.dynamicTypeSize(...DynamicTypeSize.accessibility1).accessibilityElement(children: .combine).accessibilityIdentifier("signal").padding(.bottom, Spacing.x8) }
            number(big, middle ? 96 : 124).accessibilityIdentifier("reading")
            if let second { number(second, 70).padding(.top, Spacing.x12) }
            if !all.isEmpty || heart != nil || wrist { line.padding(.top, Spacing.x16).zIndex(-1) }
            if let leg {
                Spacer(minLength: Spacing.x16)
                LegSign(leg: leg)
                Spacer(minLength: Spacing.x16); Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: middle ? .center : .leading).padding(.top, middle ? 0 : Spacing.x8)
    }
    /// The line of so large a type is much taller than its digits: only they take room.
    private func number(_ n: Number, _ size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: size > 80 ? Spacing.x12 : Spacing.x8) {
            Text(n.value).font(Kit.font("Manrope", size, 770, .largeTitle)).tracking(size * -0.062).monospacedDigit().contentTransition(.numericText())
            if let unit = n.unit { Text(unit).font(Kit.font("Inter", size > 80 ? 26 : 22, 630, .title2)).tracking(-1) }
        }
        .lineLimit(1).minimumScaleFactor(0.35)
        .padding(.top, size > 80 ? -Spacing.x32 : -Spacing.x16).padding(.bottom, size > 80 ? -Spacing.x24 : -Spacing.x16)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        // For VoiceOver too: else the empty top of the line lies over Back.
        .contentShape(.accessibility, .rect)
        .accessibilityElement(children: .ignore).accessibilityLabel(n.said ?? [n.value, n.unit].compactMap { $0 }.joined(separator: " ")).accessibilityAddTraits(.isStaticText)
    }
    private var line: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.x24) {
            ForEach(all) { m in
                HStack(alignment: .firstTextBaseline, spacing: Spacing.x8) {
                    Image(systemName: m.icon).font(.system(size: 17, weight: .medium)).accessibilityHidden(true)
                    Text([m.value, m.unit].compactMap { $0 }.joined(separator: " ")).font(Kit.inter(17, 600)).tracking(-0.4).monospacedDigit()
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(m.said).accessibilityAddTraits(.isStaticText)
            }
            if heart != nil || wrist {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.x8) {
                    if let heart {
                        Image(systemName: "heart.fill").font(.system(size: 24, weight: .medium)).accessibilityHidden(true)
                        Text(heart.value).font(Kit.font("Manrope", 36, 770, .largeTitle)).tracking(-1.8).monospacedDigit().contentTransition(.numericText())
                    }
                    if wrist { Image(systemName: "applewatch").font(.system(size: 17, weight: .medium)).accessibilityHidden(true) }
                }
                .accessibilityElement(children: .ignore).accessibilityLabel([heart?.said, wrist ? "Apple Watch" : nil].compactMap { $0 }.joined(separator: ", ")).accessibilityAddTraits(.isStaticText).accessibilityIdentifier("heart")
            }
        }
        .lineLimit(1).minimumScaleFactor(0.7).dynamicTypeSize(...DynamicTypeSize.accessibility1)
        // With the heart rate the line reaches past the dusk of the page: it brings its own, as long as it is, with no edge.
        .background { if heart != nil || wrist { Capsule().fill(Color(hex: "#061d29").opacity(0.8)).padding(.horizontal, -Spacing.x24).padding(.vertical, -Spacing.x8).blur(radius: 12).allowsHitTesting(false).accessibilityHidden(true) } }
    }
}
extension Glance {
    /// The recording as it stands. The pace leads a run and the speed a ride, the distance a walk or a hike and whatever has
    /// no pace yet. What leads is not said twice.
    init(_ live: LiveRun, leg: Leg?, watch: WatchLink? = nil) {
        let far = Measure.distance(live.distance), way = Number(value: far.value, unit: far.unit), wrist = watch?.state == .joined
        // While a watch was asked to measure, only what it says now counts.
        let felt = watch?.heart ?? (wrist || watch?.state == .lost ? nil : live.recorder.heart), heart = felt.map { Measure.heart($0) }
        let time = Measure.time(live.shownSeconds, unit: live.lost ? tr("at last GPS") : nil)
        let climb = live.recorder.climb.flatMap { $0 >= 3 ? Measure.climb($0) : nil }
        if live.paused {
            // What is left is said by the flag of the way: one line less to read.
            self.init(big: way, all: [.time(live.seconds), climb].compactMap { $0 }, state: LiveSign.state(live), middle: true)
        } else if live.kind.paced, let pace = live.pace {
            let now = Measure.rate(pace, live.kind), rate = [now.value, now.unit].compactMap { $0 }.joined(separator: " ")
            self.init(big: Number(value: now.value, unit: now.unit, said: tr("\(rate) now")), second: way, all: [time], heart: heart, wrist: wrist, leg: leg)
        } else { self.init(big: way, second: Number(value: time.value, unit: time.unit, said: time.said), all: [climb].compactMap { $0 }, heart: heart, wrist: wrist, leg: leg) }
    }
}

/// A GPS that is not heard well, on a frosted pill, and for a moment a watch that fell silent. Nothing while all is well; a
/// pause is said by the page.
struct LiveSign: View {
    var live: LiveRun
    @Environment(WatchLink.self) private var watch: WatchLink?
    @State private var alone = false
    private var lost: Bool { watch?.state == .lost }
    var body: some View {
        // Always there, or nothing would hear the watch go.
        ZStack { sign }.task(id: lost) {
            alone = lost
            guard lost else { return }
            AccessibilityNotification.Announcement(Self.gone).post()
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { alone = false }
        }
    }
    private static var gone: String { tr("Watch lost, the phone goes on") }
    @ViewBuilder private var sign: some View {
        if let (icon, words) = alone ? ("applewatch.slash", Self.gone) : live.paused ? nil : Self.state(live) {
            HStack(spacing: Spacing.x8) { Image(systemName: icon).font(.system(size: 14, weight: .semibold)).accessibilityHidden(true); Text(words).kitType(.secondary, 650).lineLimit(alone ? 2 : 1).minimumScaleFactor(0.7) }
                .foregroundStyle(Kit.ink).padding(.horizontal, Spacing.x16).padding(.vertical, Spacing.x4).frame(minHeight: 44)
                .background(Capsule().fill(Kit.paper.opacity(0.66)).background(.ultraThinMaterial, in: .capsule)).overlay(Capsule().strokeBorder(.white.opacity(0.6)))
                .accessibilityElement(children: .combine).accessibilityIdentifier("signal")
        }
    }
    static func state(_ live: LiveRun) -> (icon: String, words: String)? {
        if live.resting { return ("pause.fill", tr("Paused, standing still")) }
        if live.paused { return ("pause.fill", live.pausedAt.map { tr("Paused at \(Say.time($0))") } ?? tr("Paused")) }
        if live.lost { return ("location.slash", tr("GPS lost")) }
        guard let near = live.accuracy, near >= 0 else { return ("location", tr("Finding GPS")) }
        return near > Recorder.worstAccuracy ? ("location", tr("GPS weak")) : nil
    }
}

/// Why nothing can be recorded, or not kept, and the way to Settings where only that helps.
struct LiveProblems: View {
    var tracker: Tracker
    /// The way to Settings is the page's main button already.
    var led = false
    var settings: () -> Void
    var body: some View {
        let problem = tracker.location.locationProblem
        if problem != nil || tracker.failure != nil {
            VStack(alignment: .leading, spacing: Spacing.x12) {
                if let problem { SignWord(icon: "location.slash", text: problem, weight: 400).accessibilityElement(children: .combine).accessibilityAddTraits(.isStaticText).accessibilityIdentifier("locationProblem") }
                if tracker.location.fixedInSettings, !led { KitButton(text: tr("Open Settings"), style: .quiet, action: settings) }
                if let failure = tracker.failure { SignWord(icon: "exclamationmark.circle", text: failure, weight: 400) }
            }
            .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, alignment: .leading).padding(Spacing.x16)
            .background(Kit.paper, in: .rect(cornerRadius: Kit.radiusSmall, style: .continuous)).padding(.bottom, Spacing.x16)
        }
    }
}

/// A round sign on quiet ground, or on ink for the one that matters.
struct RoundFace: View {
    var icon: String
    var side: CGFloat = 60
    var main = false
    var body: some View {
        Image(systemName: icon).font(.system(size: main ? side * 0.36 : 21, weight: main ? .bold : .medium)).foregroundStyle(main ? .white : Kit.ink)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: side, height: side).background(Circle().fill(main ? Kit.ink : Kit.track)).contentShape([.interaction, .accessibility], .circle)
    }
}

/// The same at the foot of every outing being recorded: Pause, large, under the thumb, with the splits and the spoken cues
/// beside it. Paused, going on is the large one and finishing has to be held.
struct LiveControls: View {
    var live: LiveRun
    var details: () -> Void
    var finish: () -> Void
    @AppStorage(Voice.key) private var spoken = true
    var body: some View {
        Group {
            if live.paused {
                VStack(spacing: Spacing.x12) {
                    SeaButton(tr("Resume"), icon: "play.fill", action: toggle)
                    HStack(spacing: Spacing.x8) { list; Spacer(minLength: 0); HoldToFinish(kind: live.kind, action: finish); Spacer(minLength: 0); voice }
                }
            } else {
                HStack(spacing: Spacing.x24) {
                    list; voice; Spacer(minLength: 0)
                    Button(action: toggle) { WorldFace(icon: "pause.fill", side: 100, main: true) }.accessibilityLabel(tr("Pause"))
                }
            }
        }
        .buttonStyle(Pressed()).frame(maxWidth: .infinity)
    }
    private func toggle() { live.toggle(); Haptics.play(.click) }
    private var list: some View { Button(action: details) { WorldFace(icon: "list.bullet") }.accessibilityLabel(tr("Splits and details")) }
    private var voice: some View {
        Button { spoken.toggle(); Haptics.play(.click); if !spoken { Voice.shared.hush() } } label: { WorldFace(icon: spoken ? "speaker.wave.2" : "speaker.slash") }
            .accessibilityLabel(tr("Spoken cues")).accessibilityValue(spoken ? tr("On") : tr("Off"))
    }
}

/// The way out while it counts down, where Pause is going to be.
struct CancelSign: View {
    var action: () -> Void
    var body: some View {
        HStack { Spacer(minLength: 0); Button(action: action) { WorldFace(icon: "xmark", side: 100) }.buttonStyle(Pressed()).accessibilityLabel(tr("Cancel")) }
    }
}

/// Finish, held for 0.6 s: a quiet pill fills from the left; letting go early runs it back. VoiceOver is asked once more
/// instead of having to hold.
struct HoldToFinish: View {
    var kind: OutingKind
    var action: () -> Void
    static let seconds = 0.6
    @State private var filled = 0.0
    @State private var hint = false
    @State private var asking = false
    @Environment(\.accessibilityReduceMotion) private var still
    private var question: String { switch kind { case .run: tr("Finish this run?"); case .walk: tr("Finish this walk?"); case .hike: tr("Finish this hike?"); case .ride: tr("Finish this ride?") } }

    var body: some View {
        HStack(spacing: Spacing.x8) {
            Image(systemName: "flag").font(.system(size: 19, weight: .medium))
            Text(hint ? tr("Keep holding") : tr("Hold to finish")).kitType(.text, 600).lineLimit(1).minimumScaleFactor(0.5)
        }
        .foregroundStyle(.white).padding(.horizontal, Spacing.x16).frame(minWidth: 176).frame(height: 54)
        .background {
            GeometryReader { g in Rectangle().fill(.white.opacity(0.14)).overlay(alignment: .leading) { Rectangle().fill(.white.opacity(0.3)).frame(width: g.size.width * filled) } }.clipShape(.capsule)
        }
        .contentShape(.capsule)
        .onLongPressGesture(minimumDuration: Self.seconds) {
            Haptics.stopRise(); Haptics.play(.thud); filled = 0
            action()
        } onPressingChanged: { pressing in
            if pressing {
                hint = false; Haptics.startRise(seconds: Self.seconds)
                withAnimation(.linear(duration: Self.seconds)) { filled = 1 }
            } else {
                Haptics.stopRise()
                withAnimation(still ? nil : .spring(response: 0.35, dampingFraction: 0.85)) { filled = 0 }
                hint = true
                Task { try? await Task.sleep(for: .seconds(1.6)); hint = false }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement().accessibilityAddTraits(.isButton).accessibilityLabel(tr("Finish")).accessibilityHint(tr("Asks once more before it finishes"))
        .accessibilityAction { asking = true }
        .accessibilityIdentifier("finish")
        .alert(question, isPresented: $asking) {
            Button(tr("Finish"), action: action)
            Button(tr("Keep going"), role: .cancel) {}
        }
    }
}
