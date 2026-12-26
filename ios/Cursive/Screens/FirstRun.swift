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
        if args.contains("-firstrunreset") { d.removeObject(forKey: key); d.removeObject(forKey: Here.explainedKey); d.removeObject(forKey: Taste.key) }
        guard args.contains("-firstrun") else { return false }
        let placeKnown = args.contains("-fresh") ? false : known
        #else
        let placeKnown = known
        #endif
        return due(done: d.bool(forKey: key), locationDecided: Here.manager.authorizationStatus != .notDetermined, placeKnown: placeKnown)
    }
}

/// The first run: one scene from the first touch to the trial. It opens under a grey cloud; a swipe up, or Climb, breaks
/// through it to a real mountain at sunrise. Then what the person would get up for, where they are (iOS asks for
/// location only after this screen has said why, and only on "Use my location"; a typed town does the same), and the
/// cloud opens on a real place near them and its next good morning. iOS asks about notifications only on "Tell me the
/// evening before". Pro comes last, once there is a morning to be told about. No account; Skip is always there.
struct FirstRun: View {
    enum Step: Int { case promise, taste, town, place }
    var finder: Finder
    var done: () -> Void

    @State private var step: Step
    init(finder: Finder, start: Step = .promise, done: @escaping () -> Void) {
        self.finder = finder; self.done = done; _step = State(initialValue: start)
        _climb = State(initialValue: start == .promise ? 0 : 1)
        _open = State(initialValue: start != .place)
    }
    @State private var town = ""
    @State private var busy = false
    @State private var line: String?
    @State private var watched = false
    @State private var refused = false
    @State private var hour: (title: String, words: String?)?
    /// Their next morning is a good one: only then would a message come, so only then is it the Pro page's example.
    @State private var good = false
    @State private var liked = Taste.chosen
    @State private var pro = false
    /// The scene: how far up the climb is, the mountain of the first screens, then the person's own.
    @State private var climb: Double
    @State private var from: Double?
    @State private var first = Mountain(Mountain.first)
    @State private var theirs: Mountain?
    @State private var photo: Shot?
    /// Their place has come out of the cloud.
    @State private var open: Bool
    /// Minutes from sunrise at their place, which a finger can move.
    @State private var minute = -40.0
    /// Where the words begin, as a part of the screen: the cloud under them is always whole.
    @State private var top = 0.68
    @State private var screen = 900.0
    @State private var scrolled = false
    @FocusState private var typing: Bool
    @Environment(SkyAlerts.self) private var alerts
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type

    private var up: Bool { climb > 0.5 }

    var body: some View {
        ZStack(alignment: .top) {
            scene.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { screen = $0 }.ignoresSafeArea()
            Group {
                switch step {
                case .promise: promise
                case .taste: taste
                case .town: where_
                case .place: place
                }
            }
            // The old words go, the cloud comes up, then the new words stand on it.
            .transition(still ? .opacity : .asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.35).delay(0.6)), removal: .opacity.animation(.easeIn(duration: 0.18))))
            bar
            #if DEBUG
            // For ReduceMotionTests: whether iOS's Reduce Motion reaches the screen.
            Color.clear.frame(width: 1, height: 1).accessibilityElement()
                .accessibilityIdentifier("firstRun.motion").accessibilityValue(still ? "reduced" : "full")
            #endif
        }
        .background(Kit.paper)
        .animation(still ? nil : .easeOut(duration: 0.3), value: step)
        .tint(Kit.ink)
        .task { await first.load() }
        .fullScreenCover(isPresented: $pro, onDismiss: finish) { Paywall(mine: mine) }
        #if DEBUG
        .task { Dump.useFixtures() }
        #endif
    }

    // MARK: The scene

    private var scene: some View {
        let ease = { (a: Double, b: Double) in let t = min(max((climb - a) / (b - a), 0), 1); return t * t * (3 - 2 * t) }
        // Whole behind the words, at every text size.
        let rest = min(1.25, max(0.3, (1.30 - top) / 1.35))
        let own = step == .place
        let cloud = own && !open ? 1.3 : 1.3 + (rest - 1.3) * ease(0, 0.8)
        return FirstLand(mountain: own ? theirs : first, photo: own ? photo : nil,
                         minute: own ? minute : -4 + climb * 34, cloud: cloud, under: 0.86 * (1 - ease(0, 0.45)), turn: own ? 0 : climb * 0.22 + Double(step.rawValue) * 0.16)
            .animation(still ? nil : .easeInOut(duration: 0.75), value: top)
            .animation(still ? nil : .easeInOut(duration: 1.2), value: step)
            .animation(still ? nil : .easeInOut(duration: 1.8), value: open)
    }

    /// Up through the cloud, under the finger; on their own mountain the same finger moves the hour.
    private var pull: some Gesture {
        DragGesture(minimumDistance: 4).onChanged { d in
            if step == .promise {
                if from == nil { from = climb }
                let new = min(max((from ?? 0) - d.translation.height / 420, 0), 1)
                if (new > 0.3) != (climb > 0.3) { Haptics.play(.thud) } else if Int(new * 12) != Int(climb * 12) { Haptics.play(.tick) }
                climb = new
            } else if step == .place, open, photo == nil {
                if from == nil { from = minute }
                let new = min(max((from ?? 0) - d.translation.height / 3, -46), 90)
                if (new >= 0) != (minute >= 0) { Haptics.play(.thud) }
                minute = new
            }
        }.onEnded { _ in
            from = nil
            if step == .promise { glide(to: climb > 0.3 ? 1 : 0) }
        }
    }
    private func glide(to x: Double) { withAnimation(still ? nil : .easeInOut(duration: x == 1 ? 1.6 * (1 - climb) + 0.3 : 0.5)) { climb = x } }

    // MARK: Steps

    private var promise: some View {
        page(id: "firstRun.promise") {
            ZStack(alignment: .bottomLeading) {
                title("Down here,\nit’s grey.").opacity(up ? 0 : 1).accessibilityHidden(up)
                title("Up there,\nit isn’t.").opacity(up ? 1 : 0).accessibilityHidden(!up)
            }
            ZStack(alignment: .topLeading) {
                words("Swipe up to climb.").opacity(up ? 0 : 1).accessibilityHidden(up)
                words("Cursive finds the views above the cloud, and the morning to go.").opacity(up ? 1 : 0).accessibilityHidden(!up)
            }
        } bottom: {
            KitButton(text: up ? "Find my morning" : "Climb") {
                if up { step = .taste } else { Haptics.play(.thud); glide(to: 1) }
            }
        }
        .animation(still ? nil : .easeOut(duration: 0.25), value: up)
    }

    private var taste: some View {
        page(id: "firstRun.taste") {
            title("What would you get up for?")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Taste.allCases) { t in
                    let on = liked.contains(t)
                    Button {
                        if on { liked.remove(t) } else { liked.insert(t) }
                        Haptics.play(.tick)
                    } label: {
                        HStack(spacing: Spacing.x12) {
                            Text(t.words).kitType(.heading, on ? 650 : 450).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            Image(systemName: "checkmark").kitType(.text, 600).opacity(on ? 1 : 0)
                        }
                        .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).contentShape(.rect)
                    }
                    .buttonStyle(Pressed()).accessibilityAddTraits(on ? .isSelected : [])
                    if t != Taste.allCases.last { Hairline() }
                }
            }
        } bottom: {
            KitButton(text: liked.isEmpty ? "Surprise me" : "Next") { Taste.chosen = liked; step = .town }
        }
    }

    private var where_: some View {
        page(id: "firstRun.town") {
            title("Where are you?")
            words("So we can find a view near you, and work out when to leave.")
            if let line {
                Text(line).kitType(.text).foregroundStyle(Kit.ink).lineHeight(.text).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("firstRun.line")
                if line == Finder.noConnection { KitButton(text: "Try again", style: .quiet) { Task { await choose() } } }
            }
        } bottom: {
            VStack(spacing: Spacing.x16) {
                KitButton(text: "Use my location", busy: busy) { Task { await locate() } }
                TownField(text: $town, prompt: type.isAccessibilitySize ? "Town" : "Or type a town", typing: $typing) { Task { await choose() } }
                    .disabled(busy).id("townField")
            }
        }
    }

    @ViewBuilder private var place: some View {
        if let gem = finder.feed.first {
            page(id: "firstRun.place") {
                title(gem.name).accessibilityIdentifier("firstRun.placeName")
                VStack(alignment: .leading, spacing: Spacing.x4) {
                    if let hour {
                        Text(hour.title).kitType(.heading).foregroundStyle(Kit.ink).accessibilityIdentifier("firstRun.hour")
                        if let w = hour.words { words(w) }
                    }
                    if watched { words("You will hear from us the evening before a good one.").accessibilityIdentifier("firstRun.watched") }
                    else if refused { words("Messages are off for Cursive. You can turn them on in Settings.") }
                }
                .fixedSize(horizontal: false, vertical: true)
                if open { Text(credit).kitType(.fine).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true) }
            } bottom: {
                VStack(spacing: Spacing.x4) {
                    if watched || refused { KitButton(text: "Continue", action: offer) }
                    else {
                        KitButton(text: "Tell me the evening before", busy: busy) { Task { await watch(gem) } }
                        KitButton(text: "Not now", style: .quiet, action: offer)
                    }
                }
            }
            .task(id: gem.id) { await show(gem) }
        } else {
            // Offline, or nothing known near there: one sentence and Try again; Skip still goes on into the app.
            page(id: "firstRun.place") {
                words(finder.status ?? "Places could not be reached just now.").accessibilityIdentifier("firstRun.line")
            } bottom: {
                KitButton(text: "Try again", busy: busy) { Task { finder.fresh = false; await find { await finder.loadFeed() } } }
            }
        }
    }

    // MARK: Parts

    private func title(_ s: String) -> some View {
        Text(s).kitTitle(40).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
    private func words(_ s: String) -> some View {
        Text(s).kitType(.text).foregroundStyle(Kit.ink).lineHeight(.text).fixedSize(horizontal: false, vertical: true)
    }
    private var credit: String { photo?.shortCredit ?? Relief.credit }

    private var bar: some View {
        HStack {
            if step == .promise {
                Text("Cursive").font(Kit.font("Manrope", 17, 770, .body)).tracking(17 * TextStyle.title.tracking).foregroundStyle(Kit.ink)
                    .accessibilityAddTraits(.isHeader)
            } else {
                Button { back() } label: { Image(systemName: "chevron.left") }.buttonStyle(Circled()).accessibilityLabel("Back")
            }
            Spacer()
            Button("Skip") { skip() }.font(Kit.headline).foregroundStyle(Kit.ink).frame(minWidth: 44, minHeight: 44).buttonStyle(Pressed())
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, Spacing.margin)
        .frame(minHeight: 44)
    }
    private func back() {
        typing = false; line = nil
        step = Step(rawValue: step.rawValue - 1) ?? .promise
    }

    /// The words and their action at the foot of the screen, on the cloud; it all scrolls when it does not fit.
    private func page<Top: View, Bottom: View>(id: String, @ViewBuilder top: () -> Top, @ViewBuilder bottom: () -> Bottom) -> some View {
        let words = top(), action = bottom()
        return GeometryReader { g in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.x16) {
                        words
                        action.padding(.top, Spacing.x8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Where the words stand on the screen, the keyboard up or not: the cloud comes up to them.
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { y in
                        self.top = max(0.1, Double(y / max(1, screen)))
                    }
                    .padding(.horizontal, Spacing.margin).padding(.bottom, Spacing.x12).padding(.top, Spacing.x64)
                    .frame(maxWidth: .infinity, minHeight: g.size.height, alignment: .bottom)
                    .contentShape(.rect)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
                .scrollEdgeEffectHidden(true, for: .top)
                .simultaneousGesture(pull, including: type.isAccessibilitySize && step != .promise ? .subviews : .all)
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 1 } action: { scrolled = $1 }
                // Scrolled, nothing runs under the clock, Back and Skip.
                .mask {
                    VStack(spacing: 0) {
                        Color.black.opacity(scrolled ? 0 : 1).frame(height: 44)
                        LinearGradient(colors: [.black.opacity(scrolled ? 0 : 1), .black], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x16)
                        Color.black
                    }
                    .ignoresSafeArea(edges: .bottom)
                }
                // The town field stays above the keyboard, at every text size.
                .onChange(of: typing) { _, on in
                    guard on else { return }
                    Task { try? await Task.sleep(for: .milliseconds(350)); withAnimation(still ? nil : .easeOut(duration: 0.25)) { proxy.scrollTo("townField", anchor: .bottom) } }
                }
            }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier(id)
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
        theirs = nil; photo = nil; open = false; hour = nil; watched = false; refused = false; minute = -40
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

    /// Their place comes out of the cloud as the sun reaches it: the land itself where it stands up, else its photo.
    private func show(_ gem: Gem) async {
        let sunrise = await judge(gem)
        let mountain = Mountain(Point(lat: gem.coordinate.latitude, lon: gem.coordinate.longitude), sunrise: sunrise)
        await mountain.load(finer: false)
        guard !Task.isCancelled else { return }
        if mountain.land == nil || mountain.rise < 120 {
            // Its photo, if it comes within a few seconds.
            for _ in 0..<40 where photo == nil {
                photo = finder.feed.first?.shot?.own.flatMap { $0.waiting ? nil : $0 }
                if photo == nil { try? await Task.sleep(for: .milliseconds(100)) }
            }
        }
        guard !Task.isCancelled, mountain.land != nil || photo != nil else { return }
        theirs = mountain
        try? await Task.sleep(for: .milliseconds(120))
        open = true
        withAnimation(still ? nil : .easeInOut(duration: 2.6)) { minute = 8 }
        try? await Task.sleep(for: .seconds(still ? 0 : 1.4))
        Haptics.play(.rise)
        await mountain.load()
    }

    /// iOS asks about notifications here, on this tap, once it is clear what for.
    private func watch(_ gem: Gem) async {
        busy = true
        let answer = await alerts.watch(gem, pro: store.pro)
        busy = false
        withAnimation(still ? nil : .easeOut(duration: 0.25)) { watched = answer == .on; refused = answer != .on }
        if watched { Haptics.play(.click) }
    }

    /// Pro, once; then the app.
    private func offer() { if store.pro { finish() } else { pro = true } }
    /// Their own morning, for the top of the Pro page.
    private var mine: (title: String, words: String)? {
        guard good, let gem = finder.feed.first, let hour else { return nil }
        return ("\(gem.name), \(hour.title.replacing(" at ", with: " ").lowercasedFirst)", hour.words ?? "We watch its sky and tell you the evening before.")
    }

    /// The place's next sunrise in the coming week with the best sky, and when to leave once the drive is measured.
    private func judge(_ gem: Gem) async -> Date? {
        let lat = gem.coordinate.latitude, lon = gem.coordinate.longitude
        let hours = (try? await Sky.live.hours(at: gem.coordinate)) ?? []
        guard let (moment, _) = PlanMath.moment(for: Wish(mood: .sunrise), sky: nil, hours: hours, lat: lat, lon: lon, now: Clock.now, ready: 0) else { return nil }
        let sky = hours.isEmpty ? nil : SkyMoment.at(moment, lat: lat, lon: lon, hours: hours, relief: nil).verdict
        let words: String? = switch sky {
        case .good: "Clear sky expected at sunrise."
        case .fair: "Some cloud expected at sunrise."
        case .poor: "Cloud expected at sunrise."
        case nil: nil
        }
        hour = (FirstRun.when(moment), words); good = sky == .good
        Task { await leave(gem, moment, words) }
        return moment
    }

    private func leave(_ gem: Gem, _ moment: Date, _ said: String?) async {
        guard let here = Here.known else { return }
        let legs = await Planner.travel(to: gem, from: here)
        guard legs.driveSeconds != nil else { return }
        let leave = Date(timeIntervalSinceReferenceDate: ((moment - PlanMath.lead(legs, metres: gem.candidate.metres)).timeIntervalSinceReferenceDate / 300).rounded(.down) * 300)
        guard leave > Clock.now else { return }
        hour = (FirstRun.when(moment), [said, "Leave at \(leave.formatted(date: .omitted, time: .shortened))."].compactMap { $0 }.joined(separator: " "))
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

private extension String {
    /// "Tomorrow" within a sentence; a weekday keeps its capital.
    var lowercasedFirst: String { hasPrefix("To") ? prefix(1).lowercased() + dropFirst() : self }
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
