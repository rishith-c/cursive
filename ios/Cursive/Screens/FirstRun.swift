import CoreLocation
import SwiftUI

/// Whether the first run is due: once, on a fresh install. Someone who used the app before it existed (location already
/// answered, a saved feed or a typed town) counts as finished. Whoever has not paid sees it all the same (`PayGate`).
enum FirstRunGate {
    static let key = "firstRunDone"
    /// They have been as far as the prices.
    static let pricesKey = "firstRunPrices"
    static func due(done: Bool, locationDecided: Bool, placeKnown: Bool) -> Bool { !done && !locationDecided && !placeKnown }

    @MainActor static var now: Bool {
        let d = UserDefaults.standard
        var known: Bool { Feed.load() != nil || Here.chosen != nil }
        #if DEBUG
        // Debug builds show it only with -firstrun, so the other UI tests start where they always did.
        // -firstrunreset forgets that it was finished; -fresh forgets the saved feed and town, as a new install has none.
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-firstrunreset") { for k in [key, pricesKey, Here.explainedKey, Taste.key] { d.removeObject(forKey: k) } }
        if Dump.byHand { return !d.bool(forKey: key) }
        if step != nil { return true }
        guard args.contains("-firstrun") else { return false }
        let placeKnown = args.contains("-fresh") ? false : known
        #else
        let placeKnown = known
        #endif
        return due(done: d.bool(forKey: key), locationDecided: Here.manager.authorizationStatus != .notDetermined, placeKnown: placeKnown)
    }
    /// Been here before. A saved feed or a town says so too (`back`), but the places near can have stayed away, and a
    /// location allowed once is forgotten by the next start.
    static var seen: Bool { [key, pricesKey].contains { UserDefaults.standard.bool(forKey: $0) } }
    /// Where the way in starts: at its first page once, at the prices from then on. Whoever came as a guest and has paid goes
    /// on with the first question.
    static func first(_ start: FirstRun.Step, back: Bool, seen: Bool) -> FirstRun.Step { back || seen && start == .promise ? .offer : start }
    #if DEBUG
    /// -step N: starts at that step, to look at it.
    @MainActor static var step: FirstRun.Step? { Dump.args.contains("-step") ? FirstRun.Step(rawValue: UserDefaults.standard.integer(forKey: "step")) : nil }
    #endif
}

/// The way in: three short screens on one land that never leaves the screen and goes into paper where the words begin, then
/// the wall, then the app. What Cursive is, with a demo of what is paid for; what they would wake up for, in one tap; where
/// they are (iOS asks for location only on "Use my location"; a typed town does the same). As soon as that is known they go
/// on, and the places near it come meanwhile: to the prices, a page of their own with no way round, or, paid for already,
/// straight to Home. No place is opened for them (Mario, 2026-12-29). After paying, once, Apple Health, where
/// there is something to connect; iOS asks only on "Continue". No account is asked for, and nobody is asked about messages
/// before they have paid.
struct FirstRun: View {
    enum Step: Int { case promise, taste, town, offer, connect }
    var finder: Finder
    /// Been here before and not paid: the prices at once.
    var back: Bool
    var done: () -> Void

    @State private var step: Step
    init(finder: Finder, start: Step = .promise, back: Bool = false, done: @escaping () -> Void) {
        self.finder = finder; self.back = back; self.done = done
        var first = FirstRunGate.first(start, back: back, seen: FirstRunGate.seen)
        #if DEBUG
        first = FirstRunGate.step ?? first
        #endif
        _step = State(initialValue: first)
    }
    @State private var town: Towns.Town?
    @State private var busy = false
    /// Why it did not work out.
    @State private var line: String?
    @State private var health: HealthLink?
    @State private var asking = false
    @State private var demo: Demo.Opening?
    /// The scene: the sun over the first mountain.
    @State private var dawn = false
    @State private var first = Mountain(Mountain.first)
    /// Where the words begin, as a part of the screen: the land has gone into paper there.
    @State private var top = 0.56
    @State private var screen = 900.0
    @State private var scrolled = false
    @FocusState private var typing: Bool
    @Environment(Store.self) private var store
    @Environment(Social.self) private var social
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
                case .offer: Wall(demo: watch, paid: finish).accessibilityElement(children: .contain).accessibilityIdentifier("firstRun.offer")
                case .connect: connect
                }
            }
            .transition(still ? .identity : .asymmetric(insertion: .opacity.animation(ease(0.24)?.delay(0.12)), removal: .opacity.animation(ease(0.16))))
            if step != .offer { bar }
            #if DEBUG
            // For ReduceMotionTests: whether iOS's Reduce Motion reaches the screen.
            Color.clear.frame(width: 1, height: 1).accessibilityElement()
                .accessibilityIdentifier("firstRun.motion").accessibilityValue(still ? "reduced" : "full")
            #endif
        }
        .background(Kit.paper)
        .animation(ease(0.24), value: step)
        .tint(Kit.ink)
        .demo($demo, then: onward)
        .task { await first.load(); dawn = true }
        // Asked for by holding the app's icon: nothing opens before it is paid for, so that leads to the prices.
        .onChange(of: QuickAction.pressed, initial: true) { if QuickAction.pressed != nil { QuickAction.pressed = nil; if step != .connect { step = .offer } } }
        #if DEBUG
        // -demo: the demo at once, to look at it.
        .task { Dump.useFixtures(); if Dump.args.contains("-demo") { try? await Task.sleep(for: .seconds(2)); watch() } }
        #endif
    }

    // MARK: The scene

    private var scene: some View {
        FirstLand(mountain: first, minute: dawn ? 30 : -4, turn: 0.22 + Double(min(step.rawValue, Step.town.rawValue)) * 0.16, words: top)
            // The sun comes up over the first screen.
            .animation(still ? nil : .easeOut(duration: 1.6), value: dawn)
            .animation(ease(0.4), value: top)
            .animation(ease(0.6), value: step)
    }

    // MARK: Steps

    private var promise: some View {
        page(id: "firstRun.promise", centred: true) {
            VStack(spacing: Spacing.x16) {
                Lettering().frame(width: 300).accessibilityHidden(false).accessibilityElement().accessibilityLabel(Text(verbatim: "Cursive")).accessibilityAddTraits([.isHeader, .isStaticText])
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
            words(tr("We’ll find views nearby.")).padding(.top, Spacing.x8)
            if let line {
                words(line).padding(.top, Spacing.x8).accessibilityIdentifier("firstRun.line")
                if finder.trouble == .offline { KitButton(text: tr("Try again"), icon: "arrow.clockwise", style: .quiet) { Task { await choose() } } }
            }
            KitButton(text: tr("Use my location"), icon: "location.fill", busy: busy) { Task { await locate() } }.padding(.top, Spacing.x24)
            TownField(prompt: type.isAccessibilitySize ? tr("Town") : tr("Or pick a town"), icon: "magnifyingglass", town: town?.short ?? "", typing: $typing) { town = $0; if $0 != nil { Task { await choose() } } }
                .disabled(busy).id("townField").padding(.top, Spacing.x12)
        }
    }

    /// Apple Health, once: it says how it stands, and nothing is asked before the tap.
    private var connect: some View {
        let theirs = Plug.health(health)
        return page(id: "firstRun.connect") {
            title(tr("Connect")).padding(.bottom, Spacing.x16)
            PlugRow(plug: theirs, quiet: theirs.next == .connect)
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
            if [.taste, .town].contains(step) { RoundSign("chevron.backward", tr("Back"), action: goBack) }
            Spacer(minLength: 0)
            // Someone who has paid already, on a new phone, need not go through it.
            if store.pro, step != .connect { Button(action: skip) { Text(tr("Skip")).kitType(.secondary, 650) }.buttonStyle(GlassPill()) }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, Kit.margin).padding(.top, Spacing.x8)
    }
    private func goBack() {
        typing = false; line = nil
        step = Step(rawValue: step.rawValue - 1) ?? .promise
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
        Here.explained = true
        await begin { await finder.loadFeed() }
    }

    private func choose() async {
        guard let town else { typing = true; return }
        await begin { await finder.choose(town.whole) }
    }

    /// Where they are is all it takes to go on. The places near there are looked for meanwhile.
    private func begin(_ search: @escaping @MainActor () async -> Void) async {
        typing = false; busy = true; line = nil
        finder.forget(); finder.status = nil; finder.needTown = false
        let started = Date.now
        Task { await search() }
        // iOS's question may stand there for a while.
        while finder.near == nil, finder.status == nil, !finder.needTown, Date.now.timeIntervalSince(started) < 300 { try? await Task.sleep(for: .milliseconds(50)) }
        busy = false
        // Gone back meanwhile: left where they are.
        guard step == .town else { return }
        if finder.near != nil { if store.pro { end() } else { UserDefaults.standard.set(true, forKey: FirstRunGate.pricesKey); step = .offer }; return }
        if finder.needTown {
            let off = [.denied, .restricted].contains(Here.manager.authorizationStatus)
            line = off ? tr("Location is off. Pick a town and Cursive finds places near it.") : tr("Your location did not come through. Pick a town and Cursive finds places near it.")
        } else { line = finder.status }
        await openKeyboard()
    }

    /// The field ready for typing, once it is enabled again and iOS's question has gone.
    private func openKeyboard() async {
        try? await Task.sleep(for: .milliseconds(400))
        typing = true
    }

    /// The demo, over whatever is on the screen: from the first screen it leads on, from the prices back to them.
    private func watch() { atOnce { demo = .init(lift: step == .offer ? nil : 0, next: step == .promise ? tr("Find my morning") : tr("See prices")) } }
    /// Under the demo's last picture: from the first screen the question comes next.
    private func onward() { if step == .promise { step = .taste } }

    private func skip() {
        // Skipped before the reason was given: the app does not ask on its own later; it asks for a town instead.
        if Here.manager.authorizationStatus == .notDetermined { Here.explained = false }
        end()
    }

    /// Paid for. Before the app opens, once, what can be connected.
    private func finish() {
        guard step == .offer else { return }
        Task {
            let link = await Health().link()
            health = link
            if link == .notAsked { step = .connect } else { end() }
        }
    }
    private func end() {
        typing = false
        UserDefaults.standard.set(true, forKey: FirstRunGate.key)
        done()
    }
}
