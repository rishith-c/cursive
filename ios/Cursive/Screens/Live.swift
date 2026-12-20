import SwiftUI

struct LiveView: View {
    var app: AppModel, live: LiveRun
    @Environment(\.accessibilityReduceMotion) private var still
    private var mode: Mode { app.run }

    var body: some View {
        Page { Inner(app: app, live: live, mode: mode) }
            .background { if let world = mode.world3D { WorldView(function: world, input: live.world, paused: live.paused).ignoresSafeArea() } }
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
            .sensoryFeedback(.impact(weight: .heavy), trigger: live.next?.turn.along)
            .sensoryFeedback(.success, trigger: live.reached)
    }

    private struct Inner: View {
        @Environment(\.k) private var k
        var app: AppModel, live: LiveRun, mode: Mode
        @State private var page = 0           // 0: two numbers only, 1: four more, 2: another four
        @State private var talking = false
        @State private var pressed: Date?

        var body: some View {
            if mode.world3D == nil, let hills = mode.landscape {
                let scene = live.scene
                Clock(paused: live.paused) { now in Art { c in var s = scene; s.time = drift(now, 0.9); hills(&c, s) } }
            }
            // Tap anywhere for the next set of numbers.
            Color.clear.contentShape(Rectangle()).onTapGesture { withAnimation(.snappy) { page = (page + 1) % 3 } }
                .accessibilityElement().accessibilityLabel("Show other numbers").accessibilityAddTraits(.isButton).accessibilityAction { page = (page + 1) % 3 }
                .at(0, 105, 393, 630)
            HStack(spacing: 8 * k) {
                talk
                Text(talking ? (app.ear.words.isEmpty ? "Listening" : app.ear.words) : live.paused ? "Paused" : live.demo == nil ? live.name : "Demo · \(live.name)")
                    .text(17).foregroundStyle(mode.ink).lineLimit(1)
                Spacer()
                if !live.paused, !talking, let t = live.finishTime {
                    Text("Finish \(t.formatted(date: .omitted, time: .shortened))").text(16).foregroundStyle(Color(hex: "#095839")).lineLimit(1)
                }
            }
            .at(15, 57, 357, 48)

            ForEach(mode.heroes.indices, id: \.self) { i in
                let (v, label) = live.value(mode.heroes[i])
                Fact(value: v, label: label, size: heroSize, small: 16, gap: 3, colour: mode.ink, muted: mode.muted).at(20 + 202 * CGFloat(i), 112, 158, 130)
            }
            if page > 0 {
                let metrics = page == 1 ? mode.facts : mode.more
                ForEach(metrics.indices, id: \.self) { i in
                    let (v, label) = live.value(metrics[i])
                    Fact(value: v, label: label, size: 41, small: 16, gap: 4, colour: mode.ink, muted: mode.muted)
                        .at(20 + 188 * CGFloat(i % 2), 567 + 88 * CGFloat(i / 2), 172, 76).allowsHitTesting(false)
                }
                .transition(.opacity)
            }
            if live.paused {
                Button { app.finishRun() } label: { Text("Finish").hero(40).foregroundStyle(mode.ink).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).contentShape(Rectangle()) }
                    .buttonStyle(.plain).at(21, 742, 240, 65)
            } else { turn }
            Button { UIImpactFeedbackGenerator(style: .rigid).impactOccurred(); live.toggle() } label: {
                Circle().fill(mode.ink).overlay {
                    if live.paused { Play().fill(.white).frame(width: 21 * k, height: 26 * k).offset(x: 2.5 * k) }
                    else { HStack(spacing: 8 * k) { Rectangle().frame(width: 6 * k); Rectangle().frame(width: 6 * k) }.foregroundStyle(.white).frame(height: 23 * k) }
                }
            }
            .buttonStyle(.plain).accessibilityLabel(live.paused ? "Resume" : "Pause").at(303, 740, 70, 70)
        }

        /// Both heroes share the size at which the wider one fits.
        private var heroSize: CGFloat { mode.heroes.map { Face.fit(live.value($0).0 ?? "", 86, in: 151) }.min() ?? 86 }

        /// The orb stays on a run: hold it to ask something.
        private var talk: some View {
            BallSpot(light: mode.light, page: mode.paper)
                .frame(width: (talking ? 40 : 30) * k, height: (talking ? 40 : 30) * k).frame(width: 46 * k, height: 48 * k).contentShape(Rectangle())
                .onAppear { Ball.shared.level = { [ear = app.ear] in talking ? ear.level : 0 } }
                .onDisappear { Ball.shared.level = { 0 } }
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { _ in if pressed == nil { pressed = .now; talking ? answer() : listen() } }
                    .onEnded { _ in if talking, let p = pressed, Date.now.timeIntervalSince(p) > 0.4 { answer() }; pressed = nil })
                .accessibilityElement().accessibilityLabel(talking ? "Finish speaking" : "Ask Cursive").accessibilityAddTraits(.isButton)
                .accessibilityAction { talking ? answer() : listen() }
        }
        private func listen() {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            talking = true
            Task { await app.ear.start(); if let p = app.ear.problem { talking = false; app.mouth.say(p) } }
        }
        private func answer() {
            talking = false
            Task { let words = await app.ear.stop(); if !words.isEmpty { await app.hear(words) } }
        }

        @ViewBuilder private var turn: some View {
            if let n = live.next {
                HStack(spacing: 13 * k) {
                    Image(systemName: n.turn.way == .left ? "arrow.turn.up.left" : n.turn.way == .right ? "arrow.turn.up.right" : "arrow.up")
                        .font(.system(size: 34 * k, weight: .semibold)).foregroundStyle(mode.accent).frame(width: 40 * k)
                    VStack(alignment: .leading, spacing: 3 * k) {
                        Text("\(n.turn.way.rawValue.capitalized) in \(away(n.metres))").hero(29).minimumScaleFactor(0.6).foregroundStyle(mode.ink)
                        Text(n.turn.road).text(17, 440).foregroundStyle(mode.muted).lineLimit(1)
                    }
                }
                .accessibilityElement(children: .combine).at(19, 742, 276, 65, .leading)
            } else if live.guide?.off == true {
                Text("Off the route").hero(29).foregroundStyle(mode.ink).at(21, 742, 270, 65, .leading)
            } else if live.reached {
                Text("That's your run.").hero(29).foregroundStyle(mode.ink).at(21, 742, 270, 65, .leading)
            }
        }
        /// Feet or metres when near, rounded so it does not flicker.
        private func away(_ m: Double) -> String {
            let u = app.units
            if m > u.metres / 4 { return "\(u.distance(m, 1)) \(u.short)" }
            let h = Double(u.height(m)), by = h > 100 ? 20.0 : 10
            return "\(Int((h / by).rounded() * by)) \(u.climb)"
        }
    }
}
