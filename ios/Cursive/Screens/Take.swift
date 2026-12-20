import SwiftUI

/// Onboarding and talking: one continuous take with one orb. A port of prototypes/onboarding/onboarding.js.
struct TakeView: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var phase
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
                words.id("\(step.id) \(mode)").transition(still ? .identity : .opening(x: step.orb[0], y: step.orb[1])).zIndex(Double(turns))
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
            async let least: Void? = try? await Task.sleep(for: .seconds(layout.controls.extra.timing.think))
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
            try? await Task.sleep(for: .seconds(still ? 0.4 : layout.controls.extra.timing.answer))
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
            try? await Task.sleep(for: .seconds(layout.controls.extra.timing.listen))
            guard example, step.id == "listen" else { return }
            spoken = "Three miles"; show("think")
            try? await Task.sleep(for: .seconds(layout.controls.extra.timing.think))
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
            Text(world.name).hero(min(layout.controls.modeFont, layout.controls.extra.heroSizeFactor / CGFloat(world.name.count))).foregroundStyle(world.ink).at(layout.controls.modeName)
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
        .accessibilityElement(children: .ignore).accessibilityLabel(headline).accessibilityAddTraits(.isHeader)
        .at(t.x, t.y, Layout.page.width - 2 * t.x, size * 0.94 * CGFloat(rows.count), t.centred ? .top : .topLeading)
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
        Text(distanceText(easy * units.metres)).hero(c.extra.distanceFont).foregroundStyle(Color.ink).at(c.distance).accessibilityHidden(true)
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
        if ["wait", "hello", "run"].contains(step.id) {
            let t = step.title, size = lines(step.headline).size, f = Face.font(size, 500, italic: false)
            let up = CTFontGetAscent(f), down = CTFontGetDescent(f)
            o[0] = t.x + Face.width(step.headline, size) + o[2] + size * (0.065 + 0.044)
            o[1] = t.y + (size * 0.94 - up - down) / 2 + up - o[2]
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
            let t = still ? 0 : drift(now, layout.art.phasePerSecond), e = still ? 1 : max(0, now.timeIntervalSince(shown))
            let o = moved(pose(now), t, e)
            Art { c in draw(&c, o, t, e) }
            Placed(x: o.x, y: o.y, w: o.r * 2 * o.sx, h: o.r * 2 * o.sy) {
                OrbFace(material: world.material, phase: t, mesh: o.r > layout.art.meshMinimumRadius).rotationEffect(.degrees(drag * 0.66))
            }
            if step.id == "notifications" {
                Placed(x: 261, y: 165, w: 60, h: 60) { OrbFace(material: .leaf, phase: t) }
            }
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

    private typealias Shape = (x: CGFloat, y: CGFloat, r: CGFloat, sx: CGFloat, sy: CGFloat)
    /// Its own movement in each step: bouncing for Motion, beating for Health, dropping in for Location, stretching with your voice.
    private func moved(_ p: [CGFloat], _ t: Double, _ e: Double) -> Shape {
        var s: Shape = (p[0], p[1], p[2], 1, 1)
        let m = layout.motion.permission
        switch step.id {
        case "motion":
            let b = abs(sin(e * .pi * m.cadence / 60))
            s.y = 273 - 102 * b; s.sy = 0.73 + 0.43 * b; s.sx = 1.75 - s.sy * 0.74
        case "health": s.r *= 1 + 0.17 * pow(cos(.pi * e / m.pulseSeconds), 10)
        case "listen":
            let v = example ? 0.5 + 0.5 * sin(t * 6) : app.ear.level
            s.sx = 1.1 + 0.39 * v; s.sy = 0.91 - 0.16 * v
        case "think": s.x += 29 * sin(t * 3.8)
        case "answer": s.sx = 1 + 0.23 * cos(t * 4)
        case "location": s.y -= 87 * pow(1 - min(1, e / m.dropSeconds), 2)
        default: break
        }
        return s
    }

    private func draw(_ c: inout GraphicsContext, _ o: Shape, _ t: Double, _ e: Double) {
        let art = layout.art, green = Color(hex: "#0b6b45")
        if step.id == "location" {
            for j in 0..<43 {
                let j = Double(j)
                c.stroke(Path { p in
                    p.addLines(stride(from: -40.0, through: 434, by: 3).map { k in
                        let a = (k - 196) / 65
                        return CGPoint(x: k, y: 185 + 3.5 * j + 36 * sin(a + j * 0.045 + t * 0.2) + 13 * cos(1.9 * a + j * 0.09))
                    })
                }, with: .color(Color(hex: "#086940").opacity(0.46)), lineWidth: 0.68)
            }
            c.stroke(Path { $0.move(to: CGPoint(x: o.x, y: o.y)); $0.addLine(to: CGPoint(x: o.x, y: 326)) }, with: .color(.now), lineWidth: 2.4)
            c.disc(o.x, 326, 5, .color(.now))
        } else if step.id == "suggestion" {
            let drawn = exampleLoop.trimmedPath(from: 0, to: min(1, e * 1.17))
            var line = c
            for _ in 0..<29 { line.stroke(drawn, with: .color(green.opacity(0.26)), lineWidth: 0.96); line.translateBy(x: 0.29, y: -0.26) }
        } else if let ribbon = step.ribbon, world.backdrop == nil {
            let halo = o.r * art.orbHaloScale
            c.fill(Path(CGRect(x: o.x - halo, y: o.y - halo, width: 2 * halo, height: 2 * halo)), with: .radialGradient(
                Gradient(colors: [world.accent.opacity(art.haloOpacity), world.accent.opacity(0)]), center: CGPoint(x: o.x, y: o.y), startRadius: 0, endRadius: halo))
            let moon = world.id == "night" ? GraphicsContext.Shading.radialGradient(Gradient(colors: [.white, Color(hex: "#cfefff"), .clear]), center: CGPoint(x: o.x, y: o.y), startRadius: 48, endRadius: 176) : .color(world.accent)
            for j in 0..<art.strands {
                let s = Double(j) / Double(art.strands)
                var p = Path()
                for (n, k) in stride(from: -40.0, through: 434, by: 3).enumerated() {
                    let wave = sin(k / art.waveLength + t + s * 3.7) + 0.46 * sin(k / 35 - t - s * 3)
                    let rest = step.id == "distance" ? 1 - exp(-pow((k - o.x) / 46, 2)) : 1
                    var y = ribbon[0] + ribbon[1] * wave * rest
                    if step.id == "health" {
                        let z = k - (80 + (e * 300).truncatingRemainder(dividingBy: 345))
                        y += 75 * exp(-pow(z / 18, 2)) * sin(z * 0.23)
                    }
                    n == 0 ? p.move(to: CGPoint(x: k, y: y)) : p.addLine(to: CGPoint(x: k, y: y))
                }
                c.opacity = 0.048 + 0.2 * pow(cos(s * 4.7), 6)
                c.stroke(p, with: moon, lineWidth: art.stroke)
            }
            c.opacity = 1
        }
        if ["listen", "think", "answer", "question"].contains(step.id) {
            let b = layout.controls.extra, w = b.waveform, p = step.id == "think" ? 0.75 : 0.29 + 0.14 * sin(t * 3)
            let x = w[0] + w[2] * p, loud = step.id == "listen" && !example ? 0.25 + 0.75 * app.ear.level : 1
            c.fill(Path(CGRect(x: x, y: w[1], width: b.caret, height: w[3])), with: .color(.now))
            for k in stride(from: b.spacing, to: w[2] * (1 - p), by: b.spacing) {
                let h = max(1, loud * w[3] * (0.35 + 0.58 * pow(sin(k * 0.22 + t * 8), 2)) * pow(1 - k / (w[2] * (1 - p)), 2))
                c.fill(Path(CGRect(x: x + k, y: w[1] + (w[3] - h) / 2, width: b.stroke, height: h)), with: .color(.ink))
            }
        }
        if step.id == "notifications" {
            let p = min(1, e / layout.motion.permission.ringSeconds)
            for k in 0..<3 { c.ring(261, 165, 33 + p * Double(35 + 18 * k), green.opacity(0.11 + 0.59 * (1 - p)), 1.25) }
        }
        if step.id == "think" { for j in 1...3 { c.ring(o.x, o.y, o.r + 12 * CGFloat(j) + sin(t + Double(j)) * 6, green.opacity(0.33), 1.3) } }
    }
}

private let exampleLoop = Path { p in
    p.move(to: CGPoint(x: 66, y: 211))
    for (a, b, c) in [((24, 158), (92, 76), (147, 133)), ((205, 195), (256, 77), (320, 141)), ((382, 204), (327, 282), (266, 245)), ((173, 189), (198, 311), (115, 290)), ((83, 283), (66, 254), (66, 211))]
        as [((Double, Double), (Double, Double), (Double, Double))] {
        p.addCurve(to: CGPoint(x: c.0, y: c.1), control1: CGPoint(x: a.0, y: a.1), control2: CGPoint(x: b.0, y: b.1))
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
