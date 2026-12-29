import CoreLocation
import SwiftUI

/// Whether the first run is due: once, on a fresh install. Someone who used the app before it existed (location already
/// answered, a saved feed or a typed town) counts as finished. Whoever has not paid sees it all the same (`PayGate`).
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
        if Dump.byHand { return !d.bool(forKey: key) }
        if step != nil { return true }
        guard args.contains("-firstrun") else { return false }
        let placeKnown = args.contains("-fresh") ? false : known
        #else
        let placeKnown = known
        #endif
        return due(done: d.bool(forKey: key), locationDecided: Here.manager.authorizationStatus != .notDetermined, placeKnown: placeKnown)
    }
    #if DEBUG
    /// -step N: starts at that step, to look at it.
    @MainActor static var step: FirstRun.Step? { Dump.args.contains("-step") ? FirstRun.Step(rawValue: UserDefaults.standard.integer(forKey: "step")) : nil }
    #endif
}

/// The way in: four short screens and the prices, on one land that never leaves the screen and goes into paper where the
/// words begin. What Cursive is, with a demo of what is paid for; what they would wake up for, in one tap; where they are
/// (iOS asks for location only on "Use my location"; a typed town does the same); then a real place near them and its next
/// good sunrise. The prices come under that morning. "Not now" goes back to it, and nothing else opens until it is paid
/// for. Last, where there is something to connect, Apple Health and the watch; iOS asks only on "Continue". No account is asked for, and nobody is asked about messages before they have paid.
struct FirstRun: View {
    enum Step: Int { case promise, taste, town, place, offer, connect }
    var finder: Finder
    /// Been here before and not paid: their own place at once, then the prices.
    var back: Bool
    var done: () -> Void

    @State private var step: Step
    init(finder: Finder, start: Step = .promise, back: Bool = false, done: @escaping () -> Void) {
        self.finder = finder; self.back = back; self.done = done
        var first = back ? .place : start
        #if DEBUG
        first = FirstRunGate.step ?? first
        #endif
        _step = State(initialValue: first)
    }
    @State private var town: Towns.Town?
    @State private var busy = false
    /// The place found for them, and what Discover opens on once it is paid for.
    @State private var found: Finder.Opening?
    @State private var line: String?
    /// Their next good sunrise, or the plain truth when there is none in the forecast.
    @State private var morning: Morning?
    struct Morning: Equatable {
        var title: String
        var date: Date?
        /// Its sky, what to say about it, and the same in two words.
        var look: SkyLook?, line: String?, short: String?
        /// "Leave at 5:35 AM", once the drive is known.
        var leave: String?
    }
    /// The prices have been seen: only their one morning is left to look at.
    @State private var offered = false
    @State private var health: HealthLink?
    @State private var asking = false
    @State private var demo: Demo.Opening?
    /// The scene: the sun over the first mountain, then the person's own place.
    @State private var dawn = false
    @State private var first = Mountain(Mountain.first)
    @State private var theirs: Mountain?
    @State private var photo: Shot?
    /// Their place, its morning and its view are all here: until then the first mountain stays.
    @State private var ready = false
    /// The cloud is over everything, while one land takes the other's place behind it.
    @State private var covered = false
    @State private var minute = -40.0
    /// Where the words begin, as a part of the screen: the land has gone into paper there.
    @State private var top = 0.56
    @State private var screen = 900.0
    @State private var scrolled = false
    @FocusState private var typing: Bool
    @Environment(Store.self) private var store
    @Environment(Social.self) private var social
    @Environment(WatchLink.self) private var wrist: WatchLink?
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type

    /// The one easing of the way in (docs/reel-analysis.md).
    private func ease(_ seconds: Double) -> Animation? { still ? nil : .timingCurve(0.22, 0.65, 0.30, 1, duration: seconds) }

    var body: some View {
        ZStack(alignment: .top) {
            scene.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { screen = $0 }.ignoresSafeArea()
            Group {
                switch step {
                case .promise: promise
                case .taste: taste
                case .town: where_
                case .place: place
                case .offer: page(id: "firstRun.offer") { Prices(morning: priced, shot: ready ? photo : nil) { finish() } }
                case .connect: connect
                }
            }
            .transition(still ? .identity : .asymmetric(insertion: .opacity.animation(ease(0.24)?.delay(0.12)), removal: .opacity.animation(ease(0.16))))
            bar
            #if DEBUG
            // For ReduceMotionTests: whether iOS's Reduce Motion reaches the screen.
            Color.clear.frame(width: 1, height: 1).accessibilityElement()
                .accessibilityIdentifier("firstRun.motion").accessibilityValue(still ? "reduced" : "full")
            #endif
        }
        .background(Kit.paper)
        .animation(ease(0.24), value: step).animation(ease(0.24), value: ready)
        .tint(Kit.ink)
        .demo($demo, then: onward)
        .task { await first.load(); dawn = true }
        // Begun at their place: found at once.
        .task { if step.rawValue >= Step.place.rawValue { await find { await finder.loadFeed() } } }
        #if DEBUG
        // -demo: the demo at once, to look at it.
        .task { Dump.useFixtures(); if Dump.args.contains("-demo") { try? await Task.sleep(for: .seconds(2)); watch() } }
        #endif
    }

    // MARK: The scene

    private var scene: some View {
        let own = ready && step.rawValue >= Step.place.rawValue
        return FirstLand(mountain: own ? theirs : first, photo: own ? photo : nil, minute: own ? minute : dawn ? 30 : -4, cloud: covered ? 1.3 : 0,
                         turn: own ? 0 : 0.22 + Double(min(step.rawValue, Step.town.rawValue)) * 0.16, lift: step == .offer ? 1 : 0, words: top, sun: !own)
            // The sun comes up over the first screen.
            .animation(still ? nil : .easeOut(duration: 1.6), value: dawn)
            .animation(ease(0.4), value: top)
            .animation(ease(step == .offer || offered ? 0.24 : 0.6), value: step)
            .animation(ease(covered ? 0.35 : 0.9), value: covered)
    }

    // MARK: Steps

    private var promise: some View {
        page(id: "firstRun.promise", centred: true) {
            VStack(spacing: Spacing.x12) {
                Text("Cursive").font(Kit.font("Manrope", 62, 780, .largeTitle)).tracking(-3.6).lineLimit(1).minimumScaleFactor(0.5).accessibilityAddTraits(.isHeader)
                Text(tr("Find a sunrise worth waking up for.")).kitType(.text, 500).lineHeight(.text).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            KitButton(text: tr("Find my morning")) { step = .taste }.padding(.top, Spacing.x48)
            VStack(spacing: Spacing.x4) {
                SeeDemo(action: watch)
                // A friend's plan needs no membership.
                Button { social.code = "" } label: { Text(tr("Enter invite code")).kitType(.secondary, 500).foregroundStyle(Kit.muted).frame(minWidth: 44, minHeight: 48) }
            }
            .buttonStyle(Pressed()).padding(.top, Spacing.x16)
        }
    }

    private static var wishes: [(name: String, icon: String, look: SkyLook, likes: Set<Taste>)] { [
        (tr("A mountain view"), "mountain.2", .fog, [.clouds]), (tr("Sunrise by the sea"), "water.waves", .colour, [.sunrise]), (tr("Surprise me"), "shuffle", .clear, [])] }
    private var taste: some View {
        page(id: "firstRun.taste") {
            title(tr("What would you\nwake up for?")).padding(.bottom, Spacing.x16)
            ForEach(Self.wishes, id: \.name) { wish in
                Button { Taste.chosen = wish.likes; Haptics.play(.tick); step = .town } label: {
                    HStack(spacing: Spacing.x16) {
                        SkySign(icon: wish.icon, fill: wish.look.gradient, size: 56)
                        Whole(wish.name).kitType(.heading).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward").font(.system(size: 14, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
                    }
                    .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
                }
                .buttonStyle(Pressed()).accessibilityElement(children: .ignore).accessibilityLabel(wish.name).accessibilityAddTraits(.isButton)
            }
        }
    }

    private var where_: some View {
        page(id: "firstRun.town") {
            title(tr("Where will you start?"))
            words(busy ? tr("Finding your morning…") : tr("We’ll find views nearby.")).padding(.top, Spacing.x8)
            if let line {
                words(line).padding(.top, Spacing.x8).accessibilityIdentifier("firstRun.line")
                if line != nil, finder.trouble == .offline { KitButton(text: tr("Try again"), icon: "arrow.clockwise", style: .quiet) { Task { await choose() } } }
            }
            KitButton(text: tr("Use my location"), icon: "location.fill", busy: busy) { Task { await locate() } }.padding(.top, Spacing.x24)
            TownField(prompt: type.isAccessibilitySize ? tr("Town") : tr("Or pick a town"), icon: "magnifyingglass", town: town?.short ?? "", typing: $typing) { town = $0; if $0 != nil { Task { await choose() } } }
                .disabled(busy).id("townField").padding(.top, Spacing.x12)
        }
    }

    @ViewBuilder private var place: some View {
        if ready, let found {
            page(id: "firstRun.place") {
                Text(found.gem.name).kitType(type.isAccessibilitySize ? .title : .hero).lineHeight(.hero).lineLimit(type.isAccessibilitySize ? 4 : 2).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader).accessibilityIdentifier("firstRun.placeName")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Who took the photo above, when it is a photo: over the words, as on a page's header.
                    .overlay(alignment: .topTrailing) { CreditMark(shot: photo).aside(CreditMark.room, y: -Spacing.x48) }
                if let morning {
                    Text(morning.title).kitType(.text, 650).lineHeight(.text).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x4).accessibilityIdentifier("firstRun.hour")
                    VStack(alignment: .leading, spacing: Spacing.x12) {
                        if let line = morning.line { SignWord(icon: morning.look?.icon ?? "bell", text: line, weight: 450) }
                        if let leave = morning.leave { SignWord(icon: "car", text: leave, weight: 450) }
                    }
                    .padding(.top, Spacing.x16)
                }
                KitButton(text: store.pro ? tr("Open Cursive") : tr("See prices")) { if store.pro { finish() } else { offer() } }.padding(.top, Spacing.x24)
            }
        } else {
            // Offline, or nothing known near there: one sentence and Try again. The prices can be seen all the same.
            page(id: "firstRun.place") {
                words(finder.status ?? (busy ? tr("Finding your morning…") : tr("Places could not be reached just now."))).accessibilityIdentifier("firstRun.line")
                KitButton(text: tr("Try again"), icon: "arrow.clockwise", busy: busy) { Task { finder.fresh = false; await find { await finder.loadFeed() } } }.padding(.top, Spacing.x24)
                KitButton(text: store.pro ? tr("Open Cursive") : tr("See prices"), style: .quiet) { if store.pro { finish() } else { offer() } }.frame(maxWidth: .infinity).padding(.top, Spacing.x4)
            }
        }
    }

    /// Health and the watch, once: each says how it stands, and nothing is asked before the tap.
    private var connect: some View {
        let theirs = Plug.health(health)
        return page(id: "firstRun.connect") {
            title(tr("Connect")).padding(.bottom, Spacing.x16)
            PlugRow(icon: "heart", fill: SkyLook.fog.gradient, name: tr("Apple Health"), plug: theirs, quiet: theirs.next == .connect)
            // Nobody without a watch is told about one.
            if let wrist, wrist.state != .none { PlugRow(icon: "applewatch", fill: SkyLook.clear.gradient, name: "Apple Watch", plug: .watch(wrist.state)) }
            if theirs.next == .connect {
                // One button, and it always leads to iOS's own question, where no is an answer too (Apple guideline 5.1.1).
                KitButton(text: tr("Continue"), busy: asking) { Task { asking = true; await Health().ask(); asking = false; end() } }.padding(.top, Spacing.x24)
            } else { KitButton(text: tr("Open Cursive")) { end() }.padding(.top, Spacing.x24) }
        }
        .task { if health == nil { health = await Health().link() } }
    }

    // MARK: Parts

    /// At the largest text every line breaks where it must, not where it looks best.
    private func title(_ s: String) -> some View { PageTitle(type.isAccessibilitySize ? s.replacing("\n", with: s.contains(" ") ? " " : "") : s).lineHeight(.title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader) }
    private func words(_ s: String) -> some View { Text(s).kitType(.text).lineHeight(.text).fixedSize(horizontal: false, vertical: true) }

    private var bar: some View {
        HStack(spacing: Spacing.x8) {
            if step == .offer, !store.pro { SeeDemo(pill: true, action: watch) }
            if step != .promise, step != .offer, step != .connect, !offered, !back { RoundSign("chevron.backward", tr("Back"), action: goBack) }
            Spacer(minLength: 0)
            if step == .offer { if !store.pro { NotNow { step = .place } } }
            // Someone who has paid already, on a new phone, need not go through it.
            else if store.pro, step != .connect { Button(action: skip) { Text(tr("Skip")).kitType(.secondary, 650) }.buttonStyle(FrostPill()) }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, Kit.margin).padding(.top, Spacing.x8)
    }
    private func goBack() {
        typing = false; line = nil
        if step == .place, ready { Task { await swap { ready = false; step = .town } } }
        else { step = Step(rawValue: step.rawValue - 1) ?? .promise }
    }

    /// The words and what to do at the foot of the screen, where the land has gone into paper; it all scrolls when it does
    /// not fit.
    private func page<Content: View>(id: String, centred: Bool = false, @ViewBuilder content: () -> Content) -> some View {
        let held = content(), side = centred ? Alignment.center : .leading
        return GeometryReader { g in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: side.horizontal, spacing: 0) { held }
                        .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, alignment: side)
                        // Where the words stand on the screen, the keyboard up or not: the paper comes up to them.
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { y in top = max(0.1, Double(y / max(1, screen))) }
                        .padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x12).padding(.top, Spacing.x64)
                        .frame(maxWidth: .infinity, minHeight: g.size.height, alignment: .bottom)
                        .contentShape(.rect)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDismissesKeyboard(.interactively)
                .scrollEdgeEffectHidden(true, for: .top)
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 1 } action: { scrolled = $1 }
                .clearOfTopBar(scrolled)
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
        // Gone back from a place already shown.
        if found != nil { finder.forget() }
        await find { await finder.loadFeed() }
    }

    private func choose() async {
        guard let town else { typing = true; return }
        typing = false
        finder.forget()
        await find { await finder.choose(town.whole) }
    }

    /// Runs a search; when the first place, its morning and its view are here they come out of the cloud together.
    private func find(_ work: @escaping @MainActor () async -> Void) async {
        busy = true; line = nil
        finder.status = nil; finder.needTown = false
        found = nil; ready = false; theirs = nil; photo = nil; morning = nil; minute = -40
        let started = Date.now, from = step
        Task { await work() }
        while finder.feed.isEmpty, finder.status == nil, !finder.needTown, Date.now.timeIntervalSince(started) < 60 {
            try? await Task.sleep(for: .milliseconds(100))
        }
        if let gem = finder.feed.first {
            await prepare(gem)
            busy = false
            // Gone back meanwhile: left where they are.
            if step == from || step == .offer { await show() }
            return
        }
        busy = false
        guard step != .connect else { return }
        if finder.needTown {
            let off = [.denied, .restricted].contains(Here.manager.authorizationStatus)
            line = off ? tr("Location is off. Pick a town and Cursive finds places near it.") : tr("Your location did not come through. Pick a town and Cursive finds places near it.")
            step = .town; await openKeyboard()
            return
        }
        if step == .town, let s = finder.status, finder.trouble == .unknown || finder.trouble == .offline { line = s; await openKeyboard(); return }
        step = .place
    }

    /// The field ready for typing, once it is enabled again and iOS's question has gone.
    private func openKeyboard() async {
        try? await Task.sleep(for: .milliseconds(400))
        typing = true
    }

    /// Its next sunrise, and what to look at: the land itself where it stands up, else its photo.
    private func prepare(_ gem: Gem) async {
        found = Finder.Opening(gem: gem, welcome: true)
        let sunrise = await judge(gem)
        let mountain = Mountain(Point(lat: gem.coordinate.latitude, lon: gem.coordinate.longitude), sunrise: sunrise)
        await mountain.load(finer: false)
        if mountain.land == nil || mountain.rise < 120 {
            // Its photo, if it comes within a few seconds.
            for _ in 0..<40 where photo == nil {
                photo = finder.feed.first { $0.id == gem.id }?.shot?.own.flatMap { $0.waiting ? nil : $0 }
                if photo == nil { try? await Task.sleep(for: .milliseconds(100)) }
            }
        }
        theirs = mountain
    }

    /// Their place comes out of the cloud with its words, as the sun reaches it.
    private func show() async {
        await swap { ready = true; if step.rawValue < Step.offer.rawValue { step = .place } }
        if theirs?.land != nil || photo != nil {
            withAnimation(still ? nil : .easeInOut(duration: 1.6)) { minute = 8 }
            if step == .place { Haptics.play(.rise) }
        }
        Task { await theirs?.load() }
        // The offer again, once they have seen it is their own place.
        if back, !offered, !store.pro { try? await Task.sleep(for: .seconds(1.6)); if step == .place { offer() } }
    }

    /// One land takes the other's place behind the cloud.
    private func swap(_ change: () -> Void) async {
        covered = true
        if !still { try? await Task.sleep(for: .milliseconds(360)) }
        change()
        try? await Task.sleep(for: .milliseconds(120))
        covered = false
    }

    private func offer() { offered = true; step = .offer }
    /// Their morning, over the prices.
    private var priced: Prices.Morning? {
        guard ready, let found else { return nil }
        return .init(name: found.gem.name, when: morning?.date.map { BestMornings.when($0, now: Clock.now, zone: .current) }, look: morning?.look, line: morning?.short)
    }

    /// The demo, over whatever is on the screen: from the first screen it leads on, from the prices to their own morning.
    private func watch() {
        let theirs = ready && step == .offer
        atOnce { demo = .init(lift: theirs ? nil : step == .offer ? 1 : 0, next: step == .promise ? tr("Find my morning") : tr("See prices"), own: theirs) }
    }
    /// Under the demo's last picture: the question comes next, or their own morning, out of the same cloud.
    private func onward() {
        if step == .promise { step = .taste; return }
        guard ready else { return }
        atOnce { covered = true; step = .place }
        Task { try? await Task.sleep(for: .milliseconds(120)); covered = false }
    }

    /// The first good sunrise there that can still be reached, and why; without one the page says so, and names the next.
    private func judge(_ gem: Gem) async -> Date? {
        let lat = gem.coordinate.latitude, lon = gem.coordinate.longitude
        let hours = (try? await Sky.live.hours(at: gem.coordinate)) ?? []
        let soonest = Clock.now + PlanMath.lead(nil, metres: gem.candidate.metres)
        let rises = (0..<10).compactMap { d in Calendar.current.date(byAdding: .day, value: d, to: Clock.now).flatMap { Sun.crossings(-0.833, on: $0, lat: lat, lon: lon, calendar: .current).rise } }.filter { $0 > soonest }
        guard let next = rises.first else { return nil }
        guard let end = hours.last?.date else { morning = Morning(title: Aim(date: next, name: "Sunrise").title, date: next); return next }
        // High enough to stand above low cloud, counted as Best mornings counts it: there, fog below is the finest of all.
        // On a slow network the height here can come after the places.
        if (gem.candidate.ele ?? 0) >= Sky.goodRelief { for _ in 0..<60 where !finder.measured { try? await Task.sleep(for: .milliseconds(100)) } }
        let high = finder.ground.flatMap { g in gem.candidate.ele.map { $0 - g } }.flatMap { $0 >= Sky.goodRelief && [.peak, .volcano].contains(gem.kind) ? $0 : nil }
        let known = rises.filter { $0 <= end }.map { t -> (Date, SkyCall.Chance?, Bool) in
            guard let h = Sky.hour(near: t, in: hours) else { return (t, nil, false) }
            if let high, Sky.chance(h, relief: high, lat: lat, lon: lon) == .good { return (t, .good, true) }
            let open = Sky.open(h, lat: lat, lon: lon)
            // No sunrise is called clear with low cloud on its horizon: Best mornings does not either.
            return (t, open == .good && h.low >= 0.3 ? .fair : open, false)
        }
        if let (good, _, above) = known.first(where: { $0.1 == .good }) {
            morning = Morning(title: Aim(date: good, name: "Sunrise").title, date: good, look: above ? .fog : .clear, line: above ? tr("Clear above, fog below") : tr("Clear sky expected at sunrise"), short: above ? tr("Fog below") : tr("Clear sky"))
            // Paid for, the app opens on this same morning.
            found?.aim = Aim(date: good, name: "Sunrise")
            if above { found?.sky = SkyCall(chance: .good, hour: good, reason: tr("Clear above, fog below."), relief: high) }
            Task { await leave(gem, good) }
            return good
        }
        // None: said plainly, with what Cursive does about it.
        if let fair = known.first(where: { $0.1 == .fair })?.0 {
            morning = Morning(title: Aim(date: fair, name: "Sunrise").title, date: fair, look: .cloud, line: tr("Some cloud expected. Cursive tells you when a clear one comes."), short: tr("Some cloud"))
            Task { await leave(gem, fair) }
            return fair
        }
        morning = Morning(title: tr("No clear sunrise in this forecast."), line: tr("Cursive tells you the night before one comes."))
        return next
    }

    private func leave(_ gem: Gem, _ moment: Date) async {
        guard let here = Here.known else { return }
        let legs = await Planner.travel(to: gem, from: here, leaving: Planner.leaving(for: moment, gem))
        guard legs.driveSeconds != nil else { return }
        let leave = Date(timeIntervalSinceReferenceDate: ((moment - PlanMath.lead(legs, metres: gem.candidate.metres)).timeIntervalSinceReferenceDate / 300).rounded(.down) * 300)
        guard leave > Clock.now else { return }
        withAnimation(ease(0.24)) { morning?.leave = tr("Leave at \(PlanMath.leaving(leave, for: moment, there: gem.zone))") }
    }

    private func skip() {
        // Skipped before the reason was given: the app does not ask on its own later; it asks for a town instead.
        if Here.manager.authorizationStatus == .notDetermined { Here.explained = false }
        end()
    }

    /// Paid for: the app opens on their own morning, with the picture that has come since. Before it, once, what can be
    /// connected.
    private func finish() {
        guard step != .connect else { return }
        if var it = found { it.gem = finder.feed.first { $0.id == it.gem.id } ?? it.gem; finder.opening = it }
        Task {
            let link = await Health().link()
            health = link
            if link == .notAsked || wrist?.state == .missing { step = .connect } else { end() }
        }
    }
    private func end() {
        typing = false
        UserDefaults.standard.set(true, forKey: FirstRunGate.key)
        done()
    }
}
