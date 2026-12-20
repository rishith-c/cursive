import SwiftUI

/// Onboarding and talking: one continuous take with one glowing ball. A port of prototypes/onboarding/onboarding.js.
struct TakeView: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var phase
    @Environment(\.k) private var k
    var app: AppModel, talking: Bool, held = false

    @State private var index = 0
    @State private var mode = 0
    @State private var turns = 0
    @State private var typed = ""
    @State private var note: String?
    @State private var spoken = ""
    @State private var request = Request()
    @State private var question: Question?
    @State private var answer = ""
    @State private var example = false
    @State private var pressed: Date?
    @State private var arrived = false
    @State private var metres = 0.0
    @State private var busy = false
    @State private var asking: Task<Void, Never>?
    @FocusState private var typing: Bool

    private let layout = Layout.it
    private var step: Layout.Step { layout.steps[index] }
    private var world: Mode { step.id == "mode" ? Mode.all[mode] : Mode.all[0] }
    private var units: Units { app.units }
    /// Everything happens in the dark, where the ball gives the light. Only the modes show their own page.
    private var page: Color { step.id == "mode" ? world.paper : .black }
    private var ink: Color { step.id == "mode" ? world.ink : .paper }
    private var soft: Color { step.id == "mode" ? world.muted : Color(hex: "#b4bcb7") }
    private var light: SIMD3<Double> {
        switch step.id {
        case "mode": world.light
        case "health": [1, 0.10, 0.12]
        case "motion": [1, 0.36, 0.03]
        case "notifications": [0.10, 0.36, 1]
        default: Ball.green
        }
    }

    var body: some View {
        Page {
            BallSpot(light: light, page: page).at(target[0] - target[2], target[1] - target[2], target[2] * 2, target[2] * 2)
            // One page, so the circle cuts the page and not each word in its own box.
            ZStack(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    if arrived {
                        ZStack(alignment: .topLeading) { words }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .lit(light, x: target[0], y: target[1], r: target[2], k: k)
                        controls
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .id("\(step.id) \(mode)").transition(still ? .identity : .opening).zIndex(Double(turns))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            handle.zIndex(1)
        }
        .onAppear {
            Ball.shared.level = { [ear = app.ear] in
                guard step.id == "listen" else { return 0 }
                return example ? 0.45 + 0.4 * sin(Date.now.timeIntervalSinceReferenceDate * 7) * sin(Date.now.timeIntervalSinceReferenceDate * 2.3) : ear.level
            }
            if talking { index = layout.steps.firstIndex { $0.id == "speak" }! }
            arrived = true
            if held { listen() }
        }
        .task {
            guard !talking, index == 0 else { return }
            touch(.soft)
            try? await Task.sleep(for: .seconds(voiceOver ? 4 : 1.6))
            if index == 0 { next() }
        }
        .onChange(of: step.id) { Ball.shared.thinking = step.id == "think" }
        .onChange(of: phase) { if phase == .background, step.id == "listen" { finishSpeaking() } }
        .onDisappear { Ball.shared.level = { 0 }; Ball.shared.thinking = false; Task { _ = await app.ear.stop() } }
    }

    // MARK: Steps

    private func touch(_ style: UIImpactFeedbackGenerator.FeedbackStyle) { UIImpactFeedbackGenerator(style: style).impactOccurred() }

    private func show(_ id: String) { show(layout.steps.firstIndex { $0.id == id }!) }
    private func show(_ i: Int) {
        busy = false; asking?.cancel()
        sweep { index = i }
    }
    /// The next page opens out of the ball, from wherever it is at that moment.
    private func sweep(_ change: () -> Void) {
        turns += 1
        Ball.shared.open()
        withAnimation(still ? nil : Ball.sweep.animation, change)
    }
    private func next() {
        note = nil
        if step.id == "run" {
            app.preferences.onboarded = true; Task { await app.refresh() }
            return app.go(.ask)
        }
        show(index + 1)
    }
    private func back() {
        if step.id == "listen" { Task { _ = await app.ear.stop() } }
        example = false; note = nil
        let voice = ["listen", "think", "question", "answer", "suggestion"]
        if voice.contains(step.id) { return show("speak") }
        if talking { return app.go(.ask) }
        if step.id == "distance" { return show("speak") }
        show(index - 1)
    }
    private func turn(_ by: Int) {
        touch(.light)
        sweep { mode = (mode + by + Mode.all.count) % Mode.all.count }
    }
    private func keep() {
        touch(.medium)
        if let i = app.preferences.modes.firstIndex(of: world.id) { app.preferences.modes.remove(at: i) } else { app.preferences.modes.append(world.id) }
    }
    private func allow() {
        guard !busy else { return }
        busy = true
        let asked = step.id
        asking = Task {
            switch step.permission {
            case "location": await app.whereabouts.ask()
            case "health": await app.health.ask()
            case "motion": await Permissions.motion()
            default: await Permissions.notifications()
            }
            if step.id == asked { Ball.shared.flare(); next() }      // unless you skipped it meanwhile
        }
    }

    // MARK: Talking

    private func listen() {
        example = false; note = nil; spoken = ""
        touch(.medium)
        show("listen")
        Task {
            await app.ear.start()
            if let p = app.ear.problem, step.id == "listen" { note = p; show("speak") }
        }
    }
    private func finishSpeaking() {
        guard step.id == "listen", !example else { return }
        Task {
            let text = await app.ear.stop()
            guard step.id == "listen" else { return }
            if text.isEmpty { note = app.ear.problem ?? "I did not hear anything. Hold the orb while you speak."; show("speak") } else { think(text) }
        }
    }
    private func think(_ text: String) {
        typing = false
        spoken = text; note = nil
        show("think")
        Task {
            async let least: Void? = try? await Task.sleep(for: .milliseconds(layout.controls.extra.timing.think))
            let r = await Assistant.understand(text, today: app.todayFacts)
            _ = await least
            guard step.id == "think" else { return }
            Ball.shared.flare(); touch(.medium)
            request = r
            if let m = r.mode, !Mode.named(m).ready {
                note = "\(Mode.named(m).name) is coming soon. I can take you on a run today."
                return show("speak")
            }
            if let q = Question.next(for: r, easy: app.preferences.easy, today: app.today, units: units) { question = q; return show("question") }
            settle(r.metres ?? r.minutes! * 60 / (app.today.usualPace ?? assumedPace))
        }
    }
    private func choose(_ a: Question.Answer) {
        touch(.light)
        answer = a.text
        show("answer")
        Task {
            try? await Task.sleep(for: .milliseconds(still ? 400 : layout.controls.extra.timing.answer))
            if step.id == "answer" { if example { metres = a.metres; show("suggestion") } else { settle(a.metres) } }
        }
    }
    private func settle(_ m: Double) {
        if talking { return app.showPlan(request, metres: m) }
        metres = m
        app.preferences.easy = nearest(m)
        show("suggestion")
    }
    /// The design's own example, marked as one.
    private func tryExample() {
        example = true; note = nil
        spoken = ""
        show("listen")
        Task {
            let words = "A three-mile run", each = layout.controls.extra.timing.listen / (words.count + 8)
            for i in 1...words.count + 8 {
                try? await Task.sleep(for: .milliseconds(each))
                guard example, step.id == "listen" else { return }
                spoken = String(words.prefix(i))
            }
            spoken = "Three miles"; show("think")
            try? await Task.sleep(for: .milliseconds(layout.controls.extra.timing.think))
            guard example, step.id == "think" else { return }
            Ball.shared.flare()
            question = Question(text: "Hills or flat?", answers: [.init(text: "Hills", metres: 3 * 1609.344), .init(text: "Flat", metres: 3 * 1609.344)])
            show("question")
        }
    }

    // MARK: Words

    private var headline: String {
        switch step.id {
        case "listen": example && !spoken.isEmpty ? spoken : app.ear.words.isEmpty ? "Listening" : app.ear.words
        case "think": spoken
        case "question": question?.text ?? ""
        case "answer": answer
        case "suggestion": example && answer == "Hills" ? "Ridge Trail" : "Laurel Loop"
        default: step.headline
        }
    }
    /// Breaks long words into lines and finds the size that fits above what comes next.
    private func lines(_ text: String) -> (lines: [String], size: CGFloat) {
        let t = step.title, width = Layout.page.width - 2 * t.x
        let full = step.id == "wait"
        if !["listen", "think", "question", "answer"].contains(step.id) {
            return (text.split(separator: "\n").map(String.init), Face.fit(text, t.size, in: width - (full ? t.size * 0.222 : 0)))
        }
        var size = t.size
        while true {
            var out: [String] = [""]
            for word in text.split(whereSeparator: \.isWhitespace) {
                let longer = out.last!.isEmpty ? String(word) : out.last! + " " + word
                if Face.width(longer, size) <= width || out.last!.isEmpty { out[out.count - 1] = longer } else { out.append(String(word)) }
            }
            if CGFloat(out.count) * size * 0.94 <= max(t.size, 455 - t.y), out.allSatisfy({ Face.width($0, size) <= width }) || size < 24 { return (out, size) }
            size -= 3
        }
    }

    @ViewBuilder private var words: some View {
        title
        if step.id == "mode" {
            Letters(text: world.name, size: min(layout.controls.modeFont, layout.controls.extra.heroSizeFactor / CGFloat(world.name.count))).foregroundStyle(ink).at(layout.controls.modeName).offset(y: 16 * k)
            Text(world.ready ? "Ready now" : "Coming soon").text(layout.type.secondary).foregroundStyle(soft).at(layout.controls.modeState)
            Text("Turn to explore · Tap the orb to keep").text(layout.type.small).foregroundStyle(soft).lineLimit(1).at(layout.controls.keep)
        } else if !text.isEmpty, !typing {
            Text(text).text(layout.type.body, 440).lineSpacing(1).foregroundStyle(soft)
                .at(layout.controls.margin, step.bodyY, layout.controls.bodyWidth, 130)
        }
    }
    private var title: some View {
        let (rows, size) = lines(headline), t = step.title
        return VStack(alignment: t.centred ? .center : .leading, spacing: 0) {
            ForEach(rows.indices, id: \.self) { i in
                Group { if step.id == "listen" { Text(rows[i]).hero(size).fixedSize() } else { Letters(text: rows[i], size: size, delay: 0.14 + 0.12 * Double(i)) } }
                    .foregroundStyle(ink).at(0, 0, 1, size * 0.94, t.centred ? .center : .leading)
            }
        }
        .at(t.x, t.y + size * Layout.drop, Layout.page.width - 2 * t.x, size * 0.94 * CGFloat(rows.count), t.centred ? .top : .topLeading)
        .accessibilityElement(children: .ignore).accessibilityLabel(headline.replacing("\n", with: " ")).accessibilityAddTraits(.isHeader)
    }
    private var text: String {
        let d = distanceText(app.preferences.easy)
        switch step.id {
        case "suggestion": return "\(distanceText(metres)) · about \(Int((metres * assumedPace / 60).rounded())) min" + (example ? " · \(answer)" : "")
        case "run": return "Start with \(distanceText(app.suggestion)) from here." + (app.today.tired ? " Shorter than your \(d), because you are short of rest." : "")
        default: return step.body
        }
    }
    private func distanceText(_ m: Double) -> String {
        let v = (m / units.metres * 10).rounded() / 10
        return "\(v == v.rounded() ? String(Int(v)) : String(v)) \(units == .miles ? (v == 1 ? "mile" : "miles") : "km")"
    }

    // MARK: Controls

    @ViewBuilder private var controls: some View {
        let c = layout.controls, x = c.extra
        if index > 0 { BackButton(action: back).foregroundStyle(ink) }
        switch step.id {
        case "wait":
            Button(action: next) { Color.clear.contentShape(Rectangle()) }.accessibilityLabel("Continue").at(0, 0, 393, 852)
        case "mode":
            HStack(spacing: x.beadGap) {
                ForEach(app.preferences.modes, id: \.self) { id in
                    Bead(mode: .named(id), size: x.beadSize)
                }
            }
            .at(c.modeCounter)
        case "speak":
            VStack(spacing: 0) {
                TextField("", text: $typed, prompt: Text("Or type your request").foregroundStyle(soft))
                    .text(layout.type.body).foregroundStyle(ink).focused($typing).submitLabel(.go).onSubmit(useTyped).frame(maxHeight: .infinity)
                soft.frame(height: 1)
            }
            .at(typing ? [x.textInput[0], 466, x.textInput[2], 50] : x.textInput)      // above the keyboard
            hint(note ?? Assistant.engine)
            if !talking { skip("Skip for now") { show("distance") } }
        case "listen": hint(example ? "Example" : "Listening on this phone")
        case "think": hint(example ? "Example" : Assistant.engine)
        case "suggestion": hint("Example route. Yours starts where you are.")
        case "question":
            let a = question?.answers ?? [], w = (327 - 14 * CGFloat(a.count - 1)) / CGFloat(max(1, a.count))
            ForEach(a.indices, id: \.self) { i in
                let first = i == a.count / 2
                Button { choose(a[i]) } label: {
                    Text(a[i].text).text(layout.type.secondary).lineLimit(1).foregroundStyle(first ? page : ink)
                        .frame(maxWidth: .infinity, maxHeight: .infinity).background { if first { Capsule().fill(ink) } }.contentShape(Capsule())
                }
                .at(33 + CGFloat(i) * (w + 14), x.answer1[1], w, x.answer1[3])
            }
            if example { hint("Example") }
        case "distance": distance
        case "goal":
            ForEach(Purpose.allCases.indices, id: \.self) { i in
                let p = Purpose.allCases[i], on = app.preferences.purpose == p
                Button { touch(.light); app.preferences.purpose = p } label: {
                    Text(p.rawValue).hero(on ? x.goalItalicSize : x.goalSize, on ? 400 : 500, italic: on).foregroundStyle(on ? Color(hex: "#5fd394") : ink)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .accessibilityAddTraits(on ? .isSelected : [])
                .at(c.margin, c.goalY + CGFloat(i) * c.choiceStep, c.bodyWidth, c.choiceHeight, .leading)
            }
        default: EmptyView()
        }
        if step.permission != nil { skip("Skip for now", next) }
        if let (label, action) = main {
            Button(action: action) {
                Text(label).text(layout.type.cta).lineLimit(1).foregroundStyle(page).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(ink, in: Capsule())
            }
            .at(c.bottom).disabled(busy).buttonStyle(.plain)
        }
    }
    private var main: (String, @MainActor () -> Void)? {
        switch step.id {
        case "wait", "question", "think", "answer": return nil
        case "speak":
            if !typed.isEmpty { return ("Use these words", useTyped) }
            return talking ? nil : ("Try an example", tryExample)
        case "listen": return example ? nil : ("Finish speaking", finishSpeaking)
        default: return step.permission == nil ? (step.next, next) : (step.next, allow)
        }
    }
    private func useTyped() {
        let t = typed.trimmingCharacters(in: .whitespaces)
        if !t.isEmpty { typed = ""; example = false; think(t) }
    }
    private func hint(_ s: String) -> some View {
        let h = layout.controls.extra.voiceHint
        return Text(s).text(layout.type.small).foregroundStyle(soft).multilineTextAlignment(.center).at(h[0], h[1] - 12, h[2], h[3] + 18, .center)
    }
    private func skip(_ s: String, _ action: @escaping @MainActor () -> Void) -> some View {
        Button(action: action) { Text(s).text(layout.type.secondary).foregroundStyle(ink).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle()) }
            .buttonStyle(.plain).at(layout.controls.skip)
    }

    // MARK: How far is easy

    /// 0 to 1 along the ribbon: the first half is 0.5 to 3, the second 3 to 15.
    private func position(_ d: Double) -> Double {
        let s = layout.distance
        return d <= s.midpoint ? (d - s.min) / (s.midpoint - s.min) / 2 : 0.5 + 0.5 * (d - s.midpoint) / (s.max - s.midpoint)
    }
    /// The nearest half mile or half kilometre the ribbon can show.
    private func nearest(_ m: Double) -> Double {
        let s = layout.distance
        return min(s.max, max(s.min, (m / units.metres / s.step).rounded() * s.step)) * units.metres
    }
    private var easy: Double { nearest(app.preferences.easy) / units.metres }
    private func setEasy(_ d: Double) {
        let s = layout.distance, v = min(s.max, max(s.min, (d / s.step).rounded() * s.step))
        if v != easy { UISelectionFeedbackGenerator().selectionChanged(); app.preferences.easy = v * units.metres }
    }
    @ViewBuilder private var distance: some View {
        let c = layout.controls, x = target[0], r = target[2] + 5
        Art { a in
            a.fill(Path(CGRect(x: 24, y: 494, width: max(0, x - r - 24), height: 2)), with: .color(soft))
            a.fill(Path(CGRect(x: x + r, y: 494, width: max(0, 369 - x - r), height: 2)), with: .color(soft))
        }
        Text(distanceText(easy * units.metres)).hero(c.extra.distanceFont).foregroundStyle(ink).at(c.distance).contentTransition(.numericText(value: easy)).animation(.snappy, value: easy).offset(y: -12 * k).accessibilityHidden(true)
        GeometryReader { g in
            Color.clear.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onChanged { v in
                let p = min(1, max(0, v.location.x / g.size.width)), s = layout.distance
                Ball.shared.held = true
                setEasy(p < 0.5 ? s.min + (s.midpoint - s.min) * p * 2 : s.midpoint + (s.max - s.midpoint) * (2 * p - 1))
            }.onEnded { _ in Ball.shared.held = false })
        }
        .at(c.slider)
        .accessibilityRepresentation {
            Slider(value: Binding(get: { easy }, set: setEasy), in: layout.distance.min...layout.distance.max, step: layout.distance.step) { Text("Easy distance") }
                .accessibilityValue(distanceText(easy * units.metres))
        }
        Pills(names: ["Miles", "Kilometres"], chosen: Binding(get: { units == .miles ? 0 : 1 }, set: { i in
            let d = easy
            app.preferences.units = i == 0 ? .miles : .kilometres
            app.preferences.easy = nearest(d * (i == 0 ? 1000 : 1609.344))
            }), ink: ink, page: page)
        .at(c.units)
    }

    // MARK: The ball

    /// Where the ball rests in this step.
    private var target: [CGFloat] {
        var o = step.orb
        switch step.id {
        case "listen": o = [196.5, 160, 78]
        case "hello": o = [196.5, 232, 112]
        case "run": o = [196.5, 228, 108]
        case "think", "question", "answer", "suggestion": o = [196.5, 190, 92]
        case _ where step.permission != nil: o = [196.5, 225, 100]
        default: break
        }
        if step.id == "wait" {
            let t = step.title, size = lines(step.headline).size, f = Face.font(size, 500, italic: false)
            let up = CTFontGetAscent(f), down = CTFontGetDescent(f)
            o[0] = t.x + Face.width(step.headline, size) + o[2] + size * (0.065 + 0.044)
            o[1] = t.y + size * Layout.drop + (size * 0.94 - up - down) / 2 + up - o[2]
        }
        if step.id == "distance" { o[0] = layout.controls.slider[0] + layout.controls.slider[2] * position(easy) }
        return o
    }
    /// The part of the ball you can touch.
    @ViewBuilder private var handle: some View {
        if step.id == "mode" {
            Color.clear.contentShape(Circle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { Ball.shared.held = true; Ball.shared.nudge = $0.translation.width * 0.4 }.onEnded { v in
                    Ball.shared.held = false; Ball.shared.nudge = 0
                    if abs(v.translation.width) < 18 { keep() } else { turn(v.translation.width > 0 ? -1 : 1) }
                })
                .accessibilityElement().accessibilityLabel(world.name + (world.ready ? "" : ", coming soon"))
                .accessibilityValue(app.preferences.modes.contains(world.id) ? "Kept" : "Not kept").accessibilityAddTraits(.isButton)
                .accessibilityHint("Swipe up or down to turn. Double tap to keep.")
                .accessibilityAction { keep() }.accessibilityAdjustableAction { turn($0 == .increment ? 1 : -1) }
                .at(step.orb[0] - step.orb[2], step.orb[1] - step.orb[2], step.orb[2] * 2, step.orb[2] * 2)
        } else if step.id == "speak" || step.id == "listen" && !example {
            // Stays in place while the ball moves, so letting go is always noticed. A short tap keeps listening.
            Color.clear.contentShape(Circle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { _ in if pressed == nil { pressed = .now; if step.id == "speak" { listen() } } }
                    .onEnded { _ in if let p = pressed, Date.now.timeIntervalSince(p) > 0.4 { finishSpeaking() }; pressed = nil })
                .accessibilityElement().accessibilityLabel(step.id == "speak" ? "Start speaking" : "Listening").accessibilityAddTraits(.isButton)
                .accessibilityAction { step.id == "speak" ? listen() : finishSpeaking() }
                .at(80, 105, 233, 233)
        }
    }
}

private struct Bead: View {
    @Environment(\.k) var k
    var mode: Mode, size: CGFloat
    var body: some View {
        Circle().fill(RadialGradient(colors: [Color(hex: mode.world.light), mode.accent, Color(hex: mode.world.shadow)], center: UnitPoint(x: 0.32, y: 0.27), startRadius: 0, endRadius: size * 0.8 * k))
            .frame(width: size * k, height: size * k).accessibilityLabel("\(mode.name), kept")
    }
}
