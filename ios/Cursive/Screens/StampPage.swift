import SwiftUI

/// The stamp of a place you reached: printed, punched, postmarked by you with the day it was, and put in your book.
struct StampPage: View {
    var plan: Plan
    var run: Run
    var units: Units
    @State private var land: UIImage?
    @State private var print: StampPrint?
    /// The land, while it is being looked for.
    @State private var looking: Task<Void, Never>?
    /// When the printing began; nil while the picture is being made.
    @State private var began: Date?
    @State private var done = false
    @State private var held = 0.0
    @State private var marked = false
    @State private var leaving = false
    @State private var hideName = false
    @State private var story: Image?
    @State private var yaw = Self.rest.yaw
    @State private var pitch = Self.rest.pitch
    /// Where the stamp stood when the finger took it.
    @State private var from: (yaw: Double, pitch: Double)?
    @State private var room: CGFloat = 700
    @Environment(\.goHome) private var goHome
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type
    private static let rest = (yaw: -13.0, pitch: 7.0, roll: -2.5)

    private var name: String { hideName ? "A hidden gem" : plan.placeName }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Button { dismiss() } label: { Image(systemName: "chevron.left").font(Kit.headline).dynamicTypeSize(.large).foregroundStyle(Kit.ink).frame(width: 44, height: 44, alignment: .leading).contentShape(.rect) }
                    .buttonStyle(.plain).accessibilityLabel("Back")
                TimelineView(.animation(paused: done || began == nil)) { t in
                    let m = StampMoment(done ? .infinity : began.map { t.date.timeIntervalSince($0) } ?? 0)
                    VStack(alignment: .leading, spacing: 0) {
                        stage(m)
                        ZStack(alignment: .topLeading) {
                            if m.step < 5 { steps(m).transition(.asymmetric(insertion: .identity, removal: .opacity.animation(.easeOut(duration: 0.12)))) }
                            else { finished.transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 8)).animation(.easeOut(duration: 0.3).delay(0.14)), removal: .identity)) }
                        }
                        .animation(still ? nil : .easeOut(duration: 0.3), value: m.step)
                        .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
                    }
                    .onChange(of: m.step) { _, s in if !done { Haptics.play(s == 4 ? .stitch : .tick) } }
                    .onChange(of: m.lifted) { if m.lifted >= 1, began != nil { done = true } }
                }
            }
            .padding(.horizontal, Kit.margin)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
        // A tap anywhere goes to the end of the printing.
        .contentShape(.rect)
        .simultaneousGesture(TapGesture().onEnded { skip() })
        .background { ground }
        .actionBar {
            ZStack {
                if let story { ShareLink(item: story, preview: SharePreview("My stamp", image: story)) { Label("Share to Stories", systemImage: "square.and.arrow.up").modifier(PillLook(main: false)) } }
                else { Text("Share to Stories").modifier(PillLook(main: false)).hidden() }
            }
            .modifier(Ready(marked))
        } main: { KitButton(text: "Put it in my book", action: keep).modifier(Ready(marked)) }
        // The hold is where the buttons it leads to will be.
        .overlay(alignment: .bottomLeading) {
            if done, !marked {
                PostmarkButton(held: $held) { mark() }.dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x16).transition(.asymmetric(insertion: .opacity, removal: .identity))
            }
        }
        .animation(still ? nil : .easeOut(duration: 0.25), value: done)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .task { await prepare() }
        .task(id: "\(hideName)\(marked)\(land != nil)") { if marked { await makeStory() } }
    }

    // MARK: The stamp

    private var ground: some View {
        LinearGradient(stops: [.init(color: print.map { $0.ground } ?? Kit.paper, location: 0), .init(color: Kit.paper, location: 0.62)], startPoint: .top, endPoint: .bottom)
            .background(Kit.paper).ignoresSafeArea().animation(still ? nil : .easeOut(duration: 0.5), value: print?.key)
    }
    private func stage(_ m: StampMoment) -> some View {
        // Tall text needs the room under it more.
        let height = min(470, max(230, room * (type.isAccessibilitySize ? 0.42 : 0.66))), width = min(300, (height - 76) * StampMath.ratio)
        let up = m.lifted
        return ZStack {
            StampSelvage(punched: m.punched, torn: m.torn).frame(width: width, height: width / StampMath.ratio)
            TurningStamp(yaw: yaw * up, pitch: pitch * up, roll: Self.rest.roll * up, lifted: up) {
                Stamp(shot: plan.shot, land: land, name: name, date: run.start, ink: m.ink, punched: m.punched, postmark: marked ? 1 : min(0.99, held))
            } back: { StampBack(shot: plan.shot, land: land, facts: facts) }
                .frame(width: width, height: width / StampMath.ratio)
                .scaleEffect(1 + 0.05 * up)
            StampPunch(punched: m.punched).frame(width: width, height: width / StampMath.ratio)
        }
        // The whole sheet has to fit while it is printed; the stamp comes nearer once it is free of it.
        .scaleEffect((0.82 + 0.04 * m.sheet + 0.14 * up) * (leaving ? 0.24 : 1)).compositingGroup().opacity(leaving ? 0 : m.sheet).offset(y: 30 * (1 - m.sheet) + (leaving ? 330 : 0))
        .frame(maxWidth: .infinity).frame(height: height)
        .contentShape(.rect)
        .highPriorityGesture(turn, isEnabled: done)
        .accessibilityElement(children: .contain).accessibilityIdentifier("stamp")
        .accessibilityAction(named: "Turn over") { over() }
    }
    private var turn: some Gesture {
        DragGesture(minimumDistance: 8).onChanged { d in
            let f = from ?? (yaw, pitch); from = f
            yaw = f.yaw + d.translation.width * 0.62
            pitch = min(38, max(-38, f.pitch - d.translation.height * 0.3))
        }.onEnded { d in
            let to = ((from?.yaw ?? 0) + d.predictedEndTranslation.width * 0.62 - Self.rest.yaw) / 180
            // It comes to lie on the nearer face, one side further at the most.
            let now = ((yaw - Self.rest.yaw) / 180), face = min(now.rounded() + 1, max(now.rounded() - 1, to.rounded()))
            from = nil
            withAnimation(still ? nil : .interpolatingSpring(stiffness: 90, damping: 13)) { yaw = face * 180 + Self.rest.yaw; pitch = Self.rest.pitch }
        }
    }
    private func over() { withAnimation(still ? nil : .spring(response: 0.7, dampingFraction: 0.75)) { yaw += 180 } }

    /// Only what was measured.
    private var facts: [(name: String, value: String)] {
        let end = run.start + run.elapsed
        return [("Date", run.start.formatted(date: .long, time: .omitted)), ("Time", "\(Say.time(run.start)) to \(Say.time(end))"),
                run.metres > 0 ? ("Distance", "\(units.distance(run.metres)) \(units.short)") : nil,
                run.climb.map { ("Climb", "\(units.height($0).formatted()) \(units.climb)") },
                run.seconds > 0 ? ("Moving time", clock(run.seconds)) : nil].compactMap { $0 }
    }

    // MARK: Under it

    private static let inks = ["#f3c80e", "#d2375f", "#2b87bd", "#15181d"].map(Color.init(hex:))
    private func steps(_ m: StampMoment) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x16) {
            Text(["Yellow goes down", "Red over it", "Blue for the distance", "Black for the detail", "Holes round the edge"][min(4, m.step)])
                .kitType(.heading, 700).foregroundStyle(Kit.ink).contentTransition(.identity)
            HStack(spacing: Spacing.x12) {
                ForEach(0..<4, id: \.self) { i in
                    let full = min(1, max(0, m.ink * 4 - Double(i)) * 2)
                    Circle().fill(Kit.ink.opacity(0.1)).overlay { Circle().fill(Self.inks[i]).scaleEffect(full) }.frame(width: 14, height: 14)
                }
            }
        }
        .padding(.top, Spacing.x8)
        .accessibilityElement(children: .ignore).accessibilityLabel("Printing your stamp. Tap to finish.").accessibilityIdentifier("printing")
    }
    private var finished: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(plan.placeName).kitType(.title).lineLimit(type.isAccessibilitySize ? 4 : 2).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
            Text(marked ? "Postmarked \(Say.day(run.start)). Drag the stamp to turn it over." : "Your stamp from \(Say.day(run.start)).").kitType(.text).lineHeight(.text).padding(.top, Spacing.x4).fixedSize(horizontal: false, vertical: true)
            Toggle("Hide place name", isOn: $hideName).kitType(.text).toggleStyle(KitSwitch()).padding(.top, Spacing.x12).modifier(Ready(marked))
        }
        .foregroundStyle(Kit.ink)
    }

    // MARK: Doing

    private func prepare() async {
        guard began == nil else { return }
        // Also where there is a photo that may not be shared: it leaves the card to the land.
        if StoryCard.photo(plan.shot) == nil { looking = Task { land = await LandStill.image(of: Point(lat: plan.lat, lon: plan.lon), on: run.start, side: 640); looking = nil } }
        if StampPrint.Source(shot: plan.shot, land: nil) == nil { await waitForLand() }
        if let s = StampPrint.Source(shot: plan.shot, land: land) { print = await StampPrint.make(s, large: true) }
        began = .now
        if still { done = true }
    }
    /// On a summit without a signal the land may never come: after 4 seconds the stamp is printed without it, and takes it if it comes later.
    private func waitForLand() async {
        for _ in 0..<40 where looking != nil && !Task.isCancelled { try? await Task.sleep(for: .seconds(0.1)) }
    }
    private func skip() {
        guard !done, let b = began else { return }
        if Date.now.timeIntervalSince(b) < StampMoment.loose { began = Date.now - StampMoment.loose }
    }
    private func mark() {
        guard !marked else { return }
        withAnimation(still ? nil : .easeOut(duration: 0.2)) { marked = true }
        held = 1
        // It is knocked down and comes back.
        guard !still else { return }
        if cos(yaw * .pi / 180) < 0 { over() }
        withAnimation(.easeOut(duration: 0.07)) { pitch = -3 } completion: { withAnimation(.interpolatingSpring(stiffness: 210, damping: 10)) { pitch = Self.rest.pitch } }
    }
    private func keep() {
        guard !leaving else { return }
        BookDoor.arriving = plan.placeID
        guard !still else { goHome(.you); return }
        withAnimation(.easeIn(duration: 0.34)) { leaving = true } completion: { goHome(.you) }
    }
    private func makeStory() async {
        if StoryCard.photo(plan.shot) == nil { await waitForLand() }
        guard !Task.isCancelled else { return }
        story = await StoryCard(plan: plan, run: run, units: units, name: hideName ? nil : plan.placeName, land: land).image().map { Image(uiImage: $0) }
    }
}

/// Its place is kept, and it comes when it can be used.
private struct Ready: ViewModifier {
    var on: Bool
    init(_ on: Bool) { self.on = on }
    func body(content: Content) -> some View { content.opacity(on ? 1 : 0).disabled(!on).accessibilityHidden(!on).animation(.easeOut(duration: 0.25), value: on) }
}

/// A 1080 x 1920 card for Stories, made on the phone: the stamp, postmarked, on its own colour.
struct StoryCard: View {
    var plan: Plan, run: Run, units: Units
    var name: String?
    var land: UIImage?
    /// Look Around pictures may be shown only inside the app: the card's stamp then shows the place's land.
    static func mayShare(_ shot: Shot?) -> Bool { shot?.source == .commons }
    /// The photo the card shows: one that may be shared, and is on this phone.
    static func photo(_ shot: Shot?) -> Shot? { mayShare(shot) && StampPrint.Source(shot: shot, land: nil) != nil ? shot : nil }
    private var photo: Shot? { Self.photo(plan.shot) }

    /// The picture is made first: a view drawn into an image cannot wait for it.
    @MainActor func image() async -> UIImage? {
        if let s = StampPrint.Source(shot: photo, land: land) { _ = await StampPrint.make(s, large: true) }
        let r = ImageRenderer(content: frame(width: 360, height: 640)); r.scale = 3
        return r.uiImage
    }
    var body: some View {
        let print = StampPrint.Source(shot: photo, land: land).flatMap { StampPrint.kept($0, large: true) }
        let credit = photo?.credit ?? (photo == nil && land != nil ? Relief.credit : nil)
        ZStack {
            Kit.paper
            LinearGradient(stops: [.init(color: print.map { $0.ground } ?? Kit.paper, location: 0), .init(color: Kit.paper, location: 0.72)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 0) {
                Stamp(shot: photo, land: land, name: name ?? "A hidden gem", date: run.start, postmark: 1)
                    .frame(width: 230, height: 230 / StampMath.ratio).rotationEffect(.degrees(-3)).frame(maxWidth: .infinity)
                Spacer(minLength: Spacing.x16)
                Text(name ?? "A hidden gem").kitType(.title).lineLimit(2).minimumScaleFactor(0.6)
                Text(([Say.day(run.start, weekday: false)] + [run.metres > 0 ? "\(units.distance(run.metres)) \(units.short)" : nil, run.climb.map { "\(units.height($0).formatted()) \(units.climb) climbed" }].compactMap { $0 }).joined(separator: " · "))
                    .kitType(.text).lineLimit(2).padding(.top, Spacing.x4)
                Text("Found with Cursive").kitType(.text, 600).padding(.top, Spacing.x16)
                if let credit { Text(credit).kitType(.fine).foregroundStyle(Kit.muted).lineLimit(2).minimumScaleFactor(0.7).padding(.top, Spacing.x8) }
            }
            .foregroundStyle(Kit.ink).padding(.horizontal, Spacing.x32)
            // Clear of the top 250 and the bottom 340 of 1920, about where Stories lays its own controls.
            .frame(height: 446).frame(maxHeight: .infinity, alignment: .top).offset(y: 82)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .dynamicTypeSize(.large).clipped()
    }
}
