import CoreLocation
import SwiftUI

/// Whether the first run is shown: once, on a fresh install, never after it is finished or skipped. Someone who used
/// the app before it existed (location already answered, a saved feed or a typed town) counts as finished.
enum FirstRunGate {
    static let key = "firstRunDone"
    static func due(done: Bool, locationDecided: Bool, placeKnown: Bool) -> Bool { !done && !locationDecided && !placeKnown }

    @MainActor static var now: Bool {
        let d = UserDefaults.standard
        var known: Bool { Feed.load() != nil || Here.chosen != nil }
        #if DEBUG
        // Debug builds show it only with -firstrun, so the other UI tests start where they always did.
        // -firstrunreset forgets that it was finished; -fresh forgets the saved feed and town, as a new install has none.
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-firstrunreset") { d.removeObject(forKey: key); d.removeObject(forKey: Here.explainedKey) }
        guard args.contains("-firstrun") else { return false }
        let placeKnown = args.contains("-fresh") ? false : known
        #else
        let placeKnown = known
        #endif
        return due(done: d.bool(forKey: key), locationDecided: Here.manager.authorizationStatus != .notDetermined, placeKnown: placeKnown)
    }
}

/// The first run (A23 option 1, its middle step as A23b option 1): one sentence on the fog photo, "Where are you?"
/// (iOS asks for location only after this screen has said why, and only on "Use my location"; a typed town does the
/// same), then a real place near them with its next good morning. No account, no notification question.
struct FirstRun: View {
    enum Step: Int { case promise, town, place }
    var finder: Finder
    var done: () -> Void
    /// Filled where watching exists (the `pro` branch): watch this place and say the evening before. Nil here, so the
    /// place step offers Discover instead of a promise it cannot keep. pro's `SkyAlerts.watch` asks iOS about
    /// notifications when that is undecided, which the first run must not do: fill it only with a watch that does not ask.
    @MainActor static var watch: ((Gem) async -> Bool)?

    @State private var step: Step
    init(finder: Finder, start: Step = .promise, done: @escaping () -> Void) {
        self.finder = finder; self.done = done; _step = State(initialValue: start)
    }
    @State private var town = ""
    @State private var busy = false
    @State private var line: String?
    @State private var watched = false
    @State private var hour: (title: String, words: String?)?
    @State private var scrolled = false
    @FocusState private var typing: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        GeometryReader { g in
            let screen = g.size.height + g.safeAreaInsets.top + g.safeAreaInsets.bottom
            ZStack(alignment: .top) {
                Kit.paper.ignoresSafeArea()
                Group {
                    switch step {
                    case .promise: promise(screen, g.size.width)
                    case .town: where_(screen, g.size.width)
                    case .place: place(screen, g.size.width)
                    }
                }
                .transition(.opacity)
                bar
                #if DEBUG
                // For ReduceMotionTests: whether iOS's Reduce Motion reaches the screen.
                Color.clear.frame(width: 1, height: 1).accessibilityElement()
                    .accessibilityIdentifier("firstRun.motion").accessibilityValue(still ? "reduced" : "full")
                #endif
            }
        }
        .animation(still ? nil : .easeOut(duration: 0.25), value: step)
        .tint(Kit.ink)
        #if DEBUG
        .task { Dump.useFixtures() }
        #endif
    }

    // MARK: Steps

    private func promise(_ screen: CGFloat, _ width: CGFloat) -> some View {
        page(screen, id: "firstRun.promise") {
            PhotoHeader(shot: SkyPhotos.aboveCloud, height: drawn(screen, width, small: 0.55, normal: 0.70)) {
                // "up for." stays together: no word alone on the last line (it was "for." on the Pro Max).
                Text("Know which morning the view is worth waking up\u{00A0}for.").kitTitle().foregroundStyle(Kit.ink)
                    .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            }
            credit(SkyPhotos.aboveCloud).padding(.bottom, Spacing.x32)
        } bottom: {
            KitButton(text: "Find a morning") { step = .town }
        }
    }

    private func where_(_ screen: CGFloat, _ width: CGFloat) -> some View {
        page(screen, id: "firstRun.town") {
            PhotoHeader(shot: SkyPhotos.aboveCloud, height: drawn(screen, width, small: 0.46, normal: 0.53)) {
                VStack(alignment: .leading, spacing: Spacing.x8) {
                    Text("Where are you?").kitTitle().foregroundStyle(Kit.ink).accessibilityAddTraits(.isHeader)
                    Text("Cursive uses your starting point to find a view nearby and work out when to leave.")
                        .kitType(.text).foregroundStyle(Kit.ink).lineHeight(.text).fixedSize(horizontal: false, vertical: true)
                }
            }
            credit(SkyPhotos.aboveCloud).padding(.bottom, Spacing.x24)
            if let line {
                Text(line).kitType(.text).foregroundStyle(Kit.ink).lineHeight(.text).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Spacing.margin).padding(.bottom, Spacing.x24).accessibilityIdentifier("firstRun.line")
                if line == Finder.noConnection {
                    KitButton(text: "Try again", style: .quiet) { Task { await choose() } }.padding(.horizontal, Spacing.margin)
                }
            }
        } bottom: {
            VStack(spacing: 0) {
                KitButton(text: "Use my location", busy: busy) { Task { await locate() } }
                Text("Or type a town").kitType(.text).foregroundStyle(Kit.ink)
                    .frame(maxWidth: .infinity).padding(.top, Spacing.x12).padding(.bottom, Spacing.x16)
                TownField(text: $town, prompt: type.isAccessibilitySize ? "Town" : "Town or city", typing: $typing) { Task { await choose() } }
                    .disabled(busy).id("townField")
            }
        }
    }

    @ViewBuilder private func place(_ screen: CGFloat, _ width: CGFloat) -> some View {
        if let gem = finder.feed.first {
            page(screen, id: "firstRun.place") {
                PhotoHeader(shot: gem.shot?.own.flatMap { $0.waiting ? nil : $0 }, height: drawn(screen, width, small: 0.46, normal: 0.54), bare: 100) {
                    Text(gem.name).kitTitle().foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("firstRun.placeName")
                }
                if let shot = gem.shot?.own, !shot.waiting { credit(shot).padding(.bottom, Spacing.x24) }
                VStack(alignment: .leading, spacing: Spacing.x4) {
                    if let hour {
                        Text(hour.title).kitType(.text, 610).foregroundStyle(Kit.ink).accessibilityIdentifier("firstRun.hour")
                        if let w = hour.words { Text(w).kitType(.text).foregroundStyle(Kit.ink).lineHeight(.text) }
                    }
                    if watched { Text("\(gem.name) is on your watch list.").kitType(.text).foregroundStyle(Kit.ink).padding(.top, Spacing.x16) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Spacing.margin).padding(.bottom, Spacing.x32)
                .task(id: gem.id) { await judge(gem) }
            } bottom: {
                if let watch = FirstRun.watch, !watched {
                    KitButton(text: "Tell me the evening before", busy: busy) {
                        Task { busy = true; watched = await watch(gem); busy = false; if !watched { finish() } }
                    }
                } else {
                    KitButton(text: "View Discover") { finish() }
                }
            }
        } else {
            // Offline, or nothing known near there: one sentence and Try again; Skip still goes on into the app.
            page(screen, id: "firstRun.place") {
                Color.clear.frame(height: max(160, screen * 0.3))
                Text(finder.status ?? "Places could not be reached just now.").kitType(.text).foregroundStyle(Kit.ink).lineHeight(.text)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, Spacing.margin).accessibilityIdentifier("firstRun.line")
            } bottom: {
                KitButton(text: "Try again", busy: busy) { Task { finder.fresh = false; await find { await finder.loadFeed() } } }
            }
        }
    }

    // MARK: Parts

    private var bar: some View {
        HStack {
            if step == .promise {
                Text("Cursive").font(Kit.font("Manrope", 17, 770, .body)).tracking(17 * TextStyle.title.tracking).foregroundStyle(Kit.ink)
                    .accessibilityAddTraits(.isHeader)
            } else {
                Button { typing = false; line = nil; step = step == .place ? .town : .promise } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(Circled()).accessibilityLabel("Back")
            }
            Spacer()
            Button("Skip") { skip() }.font(Kit.headline).foregroundStyle(Kit.ink).frame(minWidth: 44, minHeight: 44).buttonStyle(Pressed())
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, Spacing.margin)
        .frame(minHeight: 44)
    }

    /// A page: what scrolls, from the screen's top edge, then its action at the foot; at the largest text it all scrolls.
    private func page<Top: View, Bottom: View>(_ screen: CGFloat, id: String, @ViewBuilder top: () -> Top, @ViewBuilder bottom: () -> Bottom) -> some View {
        let top = top(), bottom = bottom()
        return GeometryReader { g in
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    top
                    Spacer(minLength: Spacing.x16)
                    bottom.padding(.horizontal, Spacing.margin).padding(.bottom, Spacing.x12)
                }
                .frame(maxWidth: .infinity, minHeight: g.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .scrollEdgeEffectHidden(true, for: .top)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 1 } action: { scrolled = $1 }
            // Scrolled (large text, or the keyboard up), nothing runs under the clock, Back and Skip; at rest the
            // photo reaches the top edge as drawn.
            .mask {
                VStack(spacing: 0) {
                    Color.black.opacity(scrolled ? 0 : 1).frame(height: g.safeAreaInsets.top + 44)
                    LinearGradient(colors: [.black.opacity(scrolled ? 0 : 1), .black], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x16)
                    Color.black
                }
                .ignoresSafeArea()
            }
            .ignoresSafeArea(.container, edges: .top)
            // The town field stays above the keyboard, at every text size.
            .onChange(of: typing) { _, on in
                guard on else { return }
                Task { try? await Task.sleep(for: .milliseconds(350)); withAnimation(still ? nil : .easeOut(duration: 0.25)) { proxy.scrollTo("townField", anchor: .bottom) } }
            }
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier(id)
    }

    /// The photo's height as drawn on a 393 pt wide screen, for a share of this screen's height (less on a short one).
    private func drawn(_ screen: CGFloat, _ width: CGFloat, small: CGFloat, normal: CGFloat) -> CGFloat {
        screen * (screen <= 740 ? small : normal) * 393 / max(1, width)
    }

    private func credit(_ shot: Shot) -> some View {
        let raw = (shot.shortCredit ?? "").replacingOccurrences(of: "Photo: ", with: "")
        let parts = raw.components(separatedBy: ", ")
        let words = parts.count > 1 ? parts[0] + "\u{00A0}· " + parts[parts.count - 1] : raw
        return Text(words).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Spacing.margin).padding(.top, Spacing.x8)
    }

    // MARK: Doing

    /// "Use my location": now iOS asks. Refused, or no fix within its wait: the town field, ready.
    private func locate() async {
        typing = false
        Here.explained = true
        await find { await finder.loadFeed() }
    }

    private func choose() async {
        let t = town.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { typing = true; return }
        typing = false
        await find { await finder.choose(t) }
    }

    /// Runs a search and goes on as soon as the first place is known, while its photos and sky go on filling in.
    private func find(_ work: @escaping @MainActor () async -> Void) async {
        busy = true; line = nil
        finder.status = nil; finder.needTown = false
        let started = Date.now
        Task { await work() }
        while finder.feed.isEmpty, finder.status == nil, !finder.needTown, Date.now.timeIntervalSince(started) < 60 {
            try? await Task.sleep(for: .milliseconds(100))
        }
        busy = false
        if !finder.feed.isEmpty { step = .place; return }
        if finder.needTown {
            let off = [.denied, .restricted].contains(Here.manager.authorizationStatus)
            line = (off ? "Location is off." : "Your location did not come through.") + " Type a town and Cursive finds places near it."
            step = .town; await ready()
            return
        }
        if step == .town, let s = finder.status, s.hasSuffix("Try another town.") || s == Finder.noConnection { line = s; await ready(); return }
        step = .place
    }

    /// The field ready for typing, once it is enabled again and iOS's question has gone.
    private func ready() async {
        try? await Task.sleep(for: .milliseconds(400))
        typing = true
    }

    /// The place's next sunrise in the coming week with the best sky, and when to leave once the drive is measured.
    private func judge(_ gem: Gem) async {
        let lat = gem.coordinate.latitude, lon = gem.coordinate.longitude
        let hours = (try? await Sky.live.hours(at: gem.coordinate)) ?? []
        guard let (moment, _) = PlanMath.moment(for: Wish(mood: .sunrise), sky: nil, hours: hours, lat: lat, lon: lon, now: Clock.now, ready: 0) else { return }
        let sky = hours.isEmpty ? nil : SkyMoment.at(moment, lat: lat, lon: lon, hours: hours, relief: nil).verdict
        var words: String? = switch sky {
        case .good: "Clear sky expected at sunrise."
        case .fair: "Some cloud expected at sunrise."
        case .poor: "Cloud expected at sunrise."
        case nil: nil
        }
        hour = (FirstRun.when(moment), words)
        guard let here = Here.known else { return }
        let legs = await Planner.travel(to: gem, from: here)
        guard legs.driveSeconds != nil else { return }
        let leave = Date(timeIntervalSinceReferenceDate: ((moment - PlanMath.lead(legs, metres: gem.candidate.metres)).timeIntervalSinceReferenceDate / 300).rounded(.down) * 300)
        guard leave > Clock.now else { return }
        words = [words, "Leave at \(leave.formatted(date: .omitted, time: .shortened))."].compactMap { $0 }.joined(separator: " ")
        hour = (FirstRun.when(moment), words)
    }

    /// "Tomorrow at 7:05 AM", "Today at …", or the weekday.
    static func when(_ d: Date, calendar: Calendar = .current) -> String {
        let day = calendar.isDateInToday(d) ? "Today" : calendar.isDateInTomorrow(d) ? "Tomorrow" : d.formatted(.dateTime.weekday(.wide))
        return "\(day) at \(d.formatted(date: .omitted, time: .shortened))"
    }

    private func skip() {
        // Skipped before the reason was given: the app does not ask on its own later; it asks for a town instead.
        if Here.manager.authorizationStatus == .notDetermined { Here.explained = false }
        finish()
    }

    private func finish() {
        typing = false
        UserDefaults.standard.set(true, forKey: FirstRunGate.key)
        done()
    }
}

/// The town field as drawn (A23b): a 1 pt rule, 20 pt corners, the prompt, and an arrow that sends it.
private struct TownField: View {
    @Binding var text: String
    var prompt: String
    var typing: FocusState<Bool>.Binding
    var submit: () -> Void
    var body: some View {
        HStack(spacing: Spacing.x12) {
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Kit.ink.opacity(0.75)))
                .kitType(.text).foregroundStyle(Kit.ink)
                .textContentType(.addressCity).autocorrectionDisabled().submitLabel(.go)
                .focused(typing).onSubmit(submit)
                .accessibilityLabel("Town or city").accessibilityIdentifier("firstRun.townField")
            Button(action: submit) { Image(systemName: "chevron.right").font(Kit.inter(17, 500)).frame(width: 44, height: 44) }
                .buttonStyle(Pressed()).foregroundStyle(Kit.ink).accessibilityLabel("Find this town")
        }
        .padding(.leading, Spacing.x16).padding(.trailing, Spacing.x4)
        .frame(minHeight: 56)
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Kit.ink.opacity(0.26), lineWidth: 1))
        .contentShape(.rect).onTapGesture { typing.wrappedValue = true }
    }
}
