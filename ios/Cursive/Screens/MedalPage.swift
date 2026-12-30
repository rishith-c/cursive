import SwiftUI

/// The medal of an outing. The first time it is struck before your eyes; then it can be turned with a finger.
struct MedalPage: View {
    var run: Run, plan: Plan, why: MedalReason
    /// Straight to the finished medal: from History.
    var struck = false
    @State private var made: Medal.Made?
    @State private var failed = false
    @State private var began: Date?
    @State private var done = false
    @State private var spin = MedalSpin()
    @State private var held: (from: Double, angle: Double, tip: Double)?
    @State private var moving = false
    @State private var shares = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        GeometryReader { g in
            let side = g.size.width, tall = type.isAccessibilitySize ? side : min(side * 1.12, max(side * 0.86, g.size.height - 190))
            ScrollView {
                VStack(spacing: 0) {
                    stage(side, tall)
                    words
                }
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden).scrollClipDisabled()
        }
        .foregroundStyle(Kit.ink)
        .background(Kit.paper)
        .actionBar {} main: {
            HStack(spacing: Spacing.x12) {
                KitButton(text: tr("Done")) { dismiss() }
                if made != nil { Button { finish(); shares = true } label: { RoundFace(icon: "square.and.arrow.up") }.buttonStyle(Pressed()).accessibilityLabel(tr("Share medal")) }
            }
        }
        .toolbarVisibility(.hidden, for: .navigationBar)
        .sheet(isPresented: $shares) { MedalShare(run: run, plan: plan, why: why) }
        .task {
            guard made == nil else { return }
            made = await Medal.make(run, plan, why)
            guard made != nil else { failed = true; done = true; return }
            if still || struck { done = true; return }
            began = .now; moving = true
            await feel()
        }
    }

    // MARK: The coin

    private func stage(_ side: CGFloat, _ tall: CGFloat) -> some View {
        TimelineView(.animation(paused: !moving)) { clock in
            let m = moment(clock.date), rest = 0.86, size = m.size * rest
            ZStack {
                if let made {
                    // What it stands over: a soft shadow that narrows as the coin turns its edge to you.
                    Ellipse().fill(Kit.ink.opacity(0.26 * m.coin))
                        .frame(width: side * size * max(0.16, abs(cos(m.spin))) * 0.92, height: side * size * 0.92)
                        .blur(radius: 22).offset(y: side * 0.055)
                    MedalSurface(stamp: made.stamp, pose: MedalPose(spin: Float(m.spin), tip: Float(m.tip), carved: Float(m.carved), size: Float(size)), moves: moving)
                        // Taller than its place on the page, for the coin while it is large.
                        .frame(height: side * 1.3)
                        .opacity(m.coin)
                    if m.carved < 1 {
                        MedalLine(points: made.line, scale: size * 1.009).trim(from: m.carved, to: max(m.carved, m.drawn))
                            .stroke(Kit.ink, style: StrokeStyle(lineWidth: side / 2 * size * 0.030, lineCap: .round, lineJoin: .round))
                    }
                }
            }
            .frame(width: side, height: tall)
        }
        .contentShape(.rect)
        .onTapGesture { tapped() }
        .gesture(DragGesture(minimumDistance: 6).onChanged { turn($0, side) }.onEnded { let_go($0, side) })
        .accessibilityElement()
        .accessibilityLabel(told).accessibilityIdentifier("medal")
        .accessibilityAddTraits(.isImage).accessibilityAction(named: tr("Turn over")) { tapped() }
    }

    private func moment(_ now: Date) -> MedalMotion.Moment {
        if !done { return began.map { MedalMotion.at(now.timeIntervalSince($0)) } ?? MedalMotion.at(0) }
        var m = MedalMotion.Moment()
        if let held { m.spin = held.angle; m.tip = held.tip } else {
            m.spin = spin.angle(now)
            m.tip = tipped * exp(-MedalSpin.pull * max(0, now.timeIntervalSince(spin.start)))
        }
        return m
    }
    @State private var tipped = 0.0

    private func turn(_ d: DragGesture.Value, _ side: CGFloat) {
        finish()
        let from = held?.from ?? spin.angle(.now)
        // The metal goes with the finger.
        held = (from, from + d.translation.width / (side * 0.43), max(-0.7, min(0.7, d.translation.height / (side * 0.6))))
        moving = true
    }
    private func let_go(_ d: DragGesture.Value, _ side: CGFloat) {
        guard let h = held else { return }
        tipped = h.tip; spin = MedalSpin(from: h.angle, speed: d.velocity.width / (side * 0.43), at: .now); held = nil
        settle()
    }
    private func tapped() {
        if !done { finish(); return }
        let now = Date.now, a = spin.angle(now), to = (a / .pi).rounded() * .pi + .pi
        Haptics.play(.tick)
        tipped = 0; spin = still ? MedalSpin(rest: to) : MedalSpin(from: a, to: to, at: now); settle()
    }
    private func finish() { if !done { done = true; moving = false } }
    /// Drawn until it is still, then left alone.
    private func settle() {
        moving = true
        let mine = spin
        Task { try? await Task.sleep(for: .seconds(2.3)); if spin == mine, held == nil { moving = false } }
    }
    /// What the hand feels while it is struck, and the end of it.
    private func feel() async {
        func until(_ t: Double) async { if let began { try? await Task.sleep(for: .seconds(max(0, t - Date.now.timeIntervalSince(began)))) } }
        await until(MedalMotion.forms.upperBound - 0.15); if done { return }
        Haptics.play(.thud)
        for i in 0..<9 { await until(MedalMotion.cuts.lowerBound + 0.1 + Double(i) * 0.21); if done { return }; Haptics.play(.tick) }
        await until(MedalMotion.length); if done { return }
        Haptics.play(.click); finish()
    }

    // MARK: Words

    private var told: String { why.gold ? tr("Gold medal for \(plan.placeName) with your route engraved") : tr("Silver medal for \(plan.placeName) with your route engraved") }
    private var words: some View {
        TimelineView(.animation(paused: !moving)) { clock in
            VStack(spacing: Spacing.x8) {
                Text(why.record ?? plan.placeName).kitType(.title).multilineTextAlignment(.center).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader).accessibilityIdentifier("medalTitle")
                Text([why.record == nil ? Say.day(run.start) : plan.placeName, Say.distance(run.metres), Cursive.clock(run.seconds)].joined(separator: " · ")).kitType(.text).foregroundStyle(Kit.muted).multilineTextAlignment(.center)
                if failed { Text(tr("The medal could not be drawn on this iPhone.")).kitType(.text) }
                if made?.land == true { Text(Relief.credit).kitType(.fine).foregroundStyle(Kit.muted).multilineTextAlignment(.center).padding(.top, Spacing.x8) }
            }
            .padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
            .opacity(moment(clock.date).words)
        }
    }
}

/// The way as a line on the paper, where the coin will have it.
struct MedalLine: Shape {
    var points: [SIMD2<Float>], scale: Double
    func path(in r: CGRect) -> Path {
        Path { p in p.addLines(points.map { CGPoint(x: r.midX + Double($0.x) * scale * r.width / 2, y: r.midY - Double($0.y) * scale * r.width / 2) }) }
    }
}

/// A picture of the medal to send, without where the outing began and ended unless that is asked for.
struct MedalShare: View {
    var run: Run, plan: Plan, why: MedalReason
    @State private var ends = false
    @State private var hides = false
    @State private var card: UIImage?
    @State private var shares = false
    @Environment(\.dismiss) private var dismiss
    private var hidden: String { Say.units == .miles ? "650 ft" : "200 m" }

    var body: some View {
        VStack(spacing: 0) {
            HStack { Text(tr("Share medal")).kitType(.heading).accessibilityAddTraits(.isHeader); Spacer(); Button { dismiss() } label: { Image(systemName: "xmark") }.buttonStyle(Circled()).accessibilityLabel(tr("Close")) }
            ZStack { if let card { Image(uiImage: card).resizable().scaledToFit().clipShape(.rect(cornerRadius: Spacing.x16)).shadow(color: Kit.ink.opacity(0.12), radius: 16, y: 6).accessibilityLabel(tr("The picture to share")) } }
                .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, Spacing.x16)
            SwitchLine(icon: "point.topleft.down.to.point.bottomright.curvepath", text: tr("Show the first and last \(hidden)"), on: $ends).accessibilityIdentifier("ends")
            SwitchLine(icon: "eye.slash", text: tr("Hide place name"), on: $hides)
            KitButton(text: tr("Share picture"), enabled: card != nil) { shares = true }.padding(.top, Spacing.x8)
        }
        .foregroundStyle(Kit.ink).padding(Kit.margin).background(Kit.paper)
        .task(id: "\(ends) \(hides)") {
            guard let made = await Medal.make(run, plan, why, ends: ends, named: !hides), let coin = await Medal.image(made, side: 344, pose: MedalPose(spin: -0.16, tip: 0.07, size: 0.96)), !Task.isCancelled else { return }
            let r = ImageRenderer(content: MedalCard(coin: coin, title: why.record ?? (hides ? tr("A hidden gem") : plan.placeName), facts: [why.record == nil || hides ? nil : plan.placeName, Say.distance(run.metres), clock(run.seconds)].compactMap { $0 }.joined(separator: " · "), land: made.land).frame(width: 360, height: 640))
            r.scale = 3; r.isOpaque = true
            card = r.uiImage
        }
        .sheet(isPresented: $shares) { if let card { ShareSheet(items: [card]).ignoresSafeArea() } }
    }
}

/// 1080 x 1920, for Stories.
struct MedalCard: View {
    var coin: UIImage, title: String, facts: String, land: Bool
    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Image(uiImage: coin).resizable().scaledToFit().frame(width: 344)
                .background { Ellipse().fill(Kit.ink.opacity(0.28)).frame(width: 300, height: 300).blur(radius: 22).offset(y: 20) }
            Text(title).kitTitle(34).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6).padding(.top, Spacing.x32)
            Text(facts).font(Kit.inter(15, 500)).foregroundStyle(Kit.muted).multilineTextAlignment(.center).lineLimit(2).padding(.top, Spacing.x8)
            Spacer(minLength: 0)
            Text("Cursive").font(Kit.manrope(18, 700))
            if land { Text(Relief.credit).font(.system(size: 7)).foregroundStyle(Kit.muted).multilineTextAlignment(.center).padding(.top, Spacing.x4) }
        }
        .foregroundStyle(Kit.ink).padding(.horizontal, Spacing.x24).padding(.vertical, Spacing.x48).frame(maxWidth: .infinity, maxHeight: .infinity).background(Kit.paper)
        .dynamicTypeSize(.large)
    }
}
