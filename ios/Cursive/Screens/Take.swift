import SwiftUI

/// Onboarding and talking: one continuous take with one orb. A port of prototypes/onboarding/onboarding.js.
struct TakeView: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var phase
    @Environment(\.k) private var k
    var app: AppModel, talking: Bool, held = false

    @State private var index = 0
    @State private var shown = Date.now
    @State private var from: [CGFloat] = []
    @State private var mode = 0
    @State private var turns = 0
    @State private var drag = 0.0
    @State private var typed = ""
    @State private var note: String?
    @State private var spoken = ""
    @State private var request = Request()
    @State private var question: Question?
    @State private var answer = ""
    @State private var example = false
    @State private var pressed: Date?
    @State private var metres = 0.0
    @State private var busy = false
    @FocusState private var typing: Bool

    private let layout = Layout.it
    private var step: Layout.Step { layout.steps[index] }
    private var world: Mode { step.id == "mode" ? Mode.all[mode] : Mode.all[0] }
    private var units: Units { app.units }

    var body: some View {
        Page(paper: .paper) {
            ZStack(alignment: .topLeading) {
                // One page, so the circle clips the page and not each word in its own box.
                ZStack(alignment: .topLeading) { words }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .id("\(step.id) \(mode)").transition(still ? .identity : .opening(x: step.orb[0], y: step.orb[1])).zIndex(Double(turns))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .zIndex(0)
            orb.zIndex(1)
            controls.zIndex(2)
        }
        .onAppear {
            from = target
            if talking { show("speak", sweep: false); from = [196.5, 218, 125]; if held { listen() } }
        }
        .task {
            guard !talking, index == 0 else { return }
            touch(.soft)
            try? await Task.sleep(for: .seconds(voiceOver ? 4 : 1.25))
            if index == 0 { next() }
        }
        .onChange(of: phase) { if phase == .background, step.id == "listen" { finishSpeaking() } }
        .onDisappear { Task { _ = await app.ear.stop() } }
    }

    // MARK: Steps

    private func touch(_ style: UIImpactFeedbackGenerator.FeedbackStyle) { UIImpactFeedbackGenerator(style: style).impactOccurred() }

    private func show(_ id: String, sweep: Bool = false) { show(layout.steps.firstIndex { $0.id == id }!, sweep: sweep) }
    private func show(_ i: Int, sweep: Bool = false) {
        from = pose(.now)
        shown = .now
        if sweep { turns += 1; withAnimation(still ? nil : layout.motion.sweep.animation) { index = i } } else { index = i }
    }
    private func next() {
        note = nil
        if step.id == "run" { app.preferences.onboarded = true; Task { await app.refresh() }; return app.go(.ask, from: CGPoint(x: target[0], y: target[1])) }
        show(index + 1, sweep: step.id == "mode" || layout.steps[index + 1].id == "mode")
    }
    private func back() {
        if step.id == "listen" { Task { _ = await app.ear.stop() } }
        example = false; note = nil
        let voice = ["listen", "think", "question", "answer", "suggestion"]
        if voice.contains(step.id) { return show("speak") }
        if talking { return app.go(.ask) }
        if step.id == "distance" { return show("speak") }
        show(index - 1, sweep: step.id == "mode" || layout.steps[index - 1].id == "mode")
    }
    private func turn(_ by: Int) {
        turns += 1; shown = .now; touch(.light)
        withAnimation(still ? nil : layout.motion.sweep.animation) { mode = (mode + by + Mode.all.count) % Mode.all.count }
    }
    private func keep() {
        touch(.medium)
        if let i = app.preferences.modes.firstIndex(of: world.id) { app.preferences.modes.remove(at: i) } else { app.preferences.modes.append(world.id) }
    }
    private func allow() {
        guard !busy else { return }
        busy = true
        Task {
            switch step.permission {
            case "location": await app.whereabouts.ask()
            case "health": await app.health.ask()
            case "motion": await Permissions.motion()
            default: await Permissions.notifications()
            }
            busy = false
            next()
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
        spoken = "A three-mile run"
        show("listen")
        Task {
            try? await Task.sleep(for: .milliseconds(layout.controls.extra.timing.listen))
            guard example, step.id == "listen" else { return }
            spoken = "Three miles"; show("think")
            try? await Task.sleep(for: .milliseconds(layout.controls.extra.timing.think))
            guard example, step.id == "think" else { return }
            question = Question(text: "Hills or flat?", answers: [.init(text: "Hills", metres: 3 * 1609.344), .init(text: "Flat", metres: 3 * 1609.344)])
            show("question")
        }
    }

    // MARK: Words

    private var headline: String {
        switch step.id {
        case "listen": example ? String(spoken.prefix(max(1, Int(14 * Date.now.timeIntervalSince(shown))))) : app.ear.words.isEmpty ? "Listening" : app.ear.words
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
        let full = ["wait", "hello", "run"].contains(step.id)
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
        if step.id == "mode" { world.paper.padding(-300); if let b = world.backdrop { Clock { now in Art { c in b(&c, drift(now, layout.art.phasePerSecond)) } } } }
        else { Color.paper.padding(-300) }
        TimelineView(.animation(minimumInterval: 0.05, paused: !(example && step.id == "listen"))) { _ in title }
        if step.id == "mode" {
            Text(world.name).hero(min(layout.controls.modeFont, layout.controls.extra.heroSizeFactor / CGFloat(world.name.count))).foregroundStyle(world.ink).at(layout.controls.modeName).offset(y: 16 * k)
            Text(world.ready ? "Ready now" : "Coming soon").text(layout.type.secondary).foregroundStyle(world.muted).at(layout.controls.modeState)
            Text("Turn to explore · Tap the orb to keep").text(layout.type.small).foregroundStyle(world.muted).lineLimit(1).at(layout.controls.keep)
        } else if !text.isEmpty {
            Text(text).text(layout.type.body, 440).lineSpacing(1).foregroundStyle(Color.grey)
                .at(layout.controls.margin, step.bodyY, layout.controls.bodyWidth, 130)
        }
    }
    private var title: some View {
        let (rows, size) = lines(headline), t = step.title
        return VStack(alignment: t.centred ? .center : .leading, spacing: 0) {
            ForEach(rows.indices, id: \.self) { i in
                Text(rows[i]).hero(size).fixedSize().foregroundStyle(world.ink).at(0, 0, 1, size * 0.94, t.centred ? .center : .leading)
            }
        }
        .transition(.fold)
        .id(step.id)
        .animation(still ? nil : layout.motion.fold.animation, value: index)
        .accessibilityElement(children: .ignore).accessibilityLabel(headline.replacing("\n", with: " ")).accessibilityAddTraits(.isHeader)
        .at(t.x, t.y + size * Layout.drop, Layout.page.width - 2 * t.x, size * 0.94 * CGFloat(rows.count), t.centred ? .top : .topLeading)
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
        if index > 0 { BackButton(action: back).foregroundStyle(world.ink) }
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
                TextField("", text: $typed, prompt: Text("Or type your request").foregroundStyle(Color.grey))
                    .text(layout.type.body).foregroundStyle(Color.ink).focused($typing).submitLabel(.go).onSubmit(useTyped).frame(maxHeight: .infinity)
                Color.grey.frame(height: 1)
            }
            .at(x.textInput)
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
                    Text(a[i].text).text(layout.type.secondary).lineLimit(1).foregroundStyle(first ? Color.paper : .ink)
                        .frame(maxWidth: .infinity, maxHeight: .infinity).background { if first { Capsule().fill(Color.ink) } }.contentShape(Capsule())
                }
                .at(33 + CGFloat(i) * (w + 14), x.answer1[1], w, x.answer1[3])
            }
            if example { hint("Example") }
        case "distance": distance
        case "goal":
            ForEach(Purpose.allCases.indices, id: \.self) { i in
                let p = Purpose.allCases[i], on = app.preferences.purpose == p
                Button { touch(.light); app.preferences.purpose = p } label: {
                    Text(p.rawValue).hero(on ? x.goalItalicSize : x.goalSize, on ? 400 : 500, italic: on).foregroundStyle(on ? Color(hex: "#0b6b45") : .ink)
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
                Text(label).text(layout.type.cta).lineLimit(1).foregroundStyle(world.paper).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(world.ink, in: Capsule())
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
        return Text(s).text(layout.type.small).foregroundStyle(Color.grey).multilineTextAlignment(.center).at(h[0], h[1] - 12, h[2], h[3] + 18, .center)
    }
    private func skip(_ s: String, _ action: @escaping @MainActor () -> Void) -> some View {
        Button(action: action) { Text(s).text(layout.type.secondary).foregroundStyle(Color.ink).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle()) }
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
        from = target; shown = .distantPast
    }
    @ViewBuilder private var distance: some View {
        let c = layout.controls
        Text(distanceText(easy * units.metres)).hero(c.extra.distanceFont).foregroundStyle(Color.ink).at(c.distance).offset(y: -12 * k).accessibilityHidden(true)
        GeometryReader { g in
            Color.clear.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onChanged { v in
                let p = min(1, max(0, v.location.x / g.size.width)), s = layout.distance
                setEasy(p < 0.5 ? s.min + (s.midpoint - s.min) * p * 2 : s.midpoint + (s.max - s.midpoint) * (2 * p - 1))
            })
        }
        .at(c.slider)
        .accessibilityElement().accessibilityLabel("Easy distance").accessibilityValue(distanceText(easy * units.metres))
        .accessibilityAdjustableAction { setEasy(easy + ($0 == .increment ? 0.5 : -0.5)) }
        Pills(names: ["Miles", "Kilometres"], chosen: Binding(get: { units == .miles ? 0 : 1 }, set: { i in
            let d = easy
            app.preferences.units = i == 0 ? .miles : .kilometres
            app.preferences.easy = nearest(d * (i == 0 ? 1000 : 1609.344))
            from = target; shown = .distantPast
        }))
        .at(c.units)
    }

    // MARK: The orb

    /// Where the orb rests in this step.
    private var target: [CGFloat] {
        var o = step.orb
        switch step.id {
        case "listen": o = [196.5, 160, 78]
        case "think", "question", "answer", "suggestion": o = [196.5, 190, 92]
        case _ where step.permission != nil: o = [196.5, 225, 100]
        default: break
        }
        if ["wait", "hello", "run"].contains(step.id) {
            let t = step.title, size = lines(step.headline).size, f = Face.font(size, 500, italic: false)
            let up = CTFontGetAscent(f), down = CTFontGetDescent(f)
            o[0] = t.x + Face.width(step.headline, size) + o[2] + size * (0.065 + 0.044)
            o[1] = t.y + size * Layout.drop + (size * 0.94 - up - down) / 2 + up - o[2]
        }
        if step.id == "distance" { o[0] = layout.controls.slider[0] + layout.controls.slider[2] * position(easy) }
        return o
    }
    private func pose(_ now: Date) -> [CGFloat] {
        let to = target
        guard from.count == 3, !still else { return to }
        let u = layout.motion.travel.value(now.timeIntervalSince(shown))
        return zip(from, to).map { $0 + ($1 - $0) * u }
    }

    private var orb: some View {
        Clock { now in
            let t = still ? 0 : drift(now, layout.art.phasePerSecond), o = pose(now)
            let r = o[2] * (step.id == "listen" ? 1 + 0.12 * (example ? 0.5 + 0.5 * sin(t * 6) : app.ear.level) : 1)
            Art { c in
                if step.id == "distance" { c.fill(Path(CGRect(x: 24, y: 494, width: 345, height: 2)), with: .color(.grey)) }
                c.glow(o[0], o[1], r, world.accent)
            }
            Placed(x: o[0], y: o[1], w: r * 2, h: r * 2) { OrbFace(material: world.material, phase: t).rotationEffect(.degrees(drag * 0.66)) }
        }
        .overlay(alignment: .topLeading) { handle }
    }
    /// The part of the orb you can touch.
    @ViewBuilder private var handle: some View {
        if step.id == "mode" {
            Color.clear.contentShape(Circle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag = $0.translation.width }.onEnded { v in
                    withAnimation(still ? nil : .spring(duration: 0.35)) { drag = 0 }
                    if abs(v.translation.width) < 18 { keep() } else { turn(v.translation.width > 0 ? -1 : 1) }
                })
                .accessibilityElement().accessibilityLabel(world.name + (world.ready ? "" : ", coming soon"))
                .accessibilityValue(app.preferences.modes.contains(world.id) ? "Kept" : "Not kept").accessibilityAddTraits(.isButton)
                .accessibilityHint("Swipe up or down to turn. Double tap to keep.")
                .accessibilityAction { keep() }.accessibilityAdjustableAction { turn($0 == .increment ? 1 : -1) }
                .at(step.orb[0] - step.orb[2], step.orb[1] - step.orb[2], step.orb[2] * 2, step.orb[2] * 2)
        } else if step.id == "speak" || step.id == "listen" && !example {
            // Stays in place while the orb moves, so letting go is always noticed. A short tap keeps listening.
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

/// Centres a view on a page point.
struct Placed<Content: View>: View {
    @Environment(\.k) var k
    var x, y, w, h: CGFloat
    @ViewBuilder var content: Content
    var body: some View { content.frame(width: w * k, height: h * k).position(x: x * k, y: y * k).allowsHitTesting(false) }
}

private struct Bead: View {
    @Environment(\.k) var k
    var mode: Mode, size: CGFloat
    var body: some View {
        Circle().fill(RadialGradient(colors: [Color(hex: mode.world.light), mode.accent, Color(hex: mode.world.shadow)], center: UnitPoint(x: 0.32, y: 0.27), startRadius: 0, endRadius: size * 0.8 * k))
            .frame(width: size * k, height: size * k).accessibilityLabel("\(mode.name), kept")
    }
}
