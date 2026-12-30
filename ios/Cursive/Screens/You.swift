import SwiftData
import SwiftUI

/// You: this week as a ring, the days in a row as a flame, the badges and the latest route. What you saved, your friends and
/// the settings are the round signs at the top.
struct YouHome: View {
    var finder: Finder
    @Binding var tab: Tab
    @AppStorage(Goal.key) private var stored: Data?
    @Query(filter: #Predicate<Place> { $0.lastVisit != nil }, sort: \Place.lastVisit, order: .reverse) private var visited: [Place]
    @Environment(Social.self) private var social
    @Environment(\.dynamicTypeSize) private var type
    @State private var page: Page?
    #if DEBUG
    /// A page from further in, opened at once.
    @State private var debug: String?
    #endif

    private enum Page: String { case saved, been, friends, settings, goal, streak, badges, history, book }

    var body: some View {
        NavigationStack {
            ScenePage(tall: 380) { SkyGround() } signs: { signs } content: {
                Tallied { t in
                    VStack(alignment: .leading, spacing: 0) {
                        week(t).padding(.top, Spacing.x4)
                        badges(t.awards).padding(.top, Spacing.x24)
                        if !visited.isEmpty { stamps.padding(.top, Spacing.x24) }
                        if !t.all.isEmpty { latest(t.outing(t.all.first { $0.metres > 0 }?.id)).padding(.top, Spacing.x24) }
                    }
                }
                .foregroundStyle(Kit.ink).buttonStyle(Pressed()).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
            }
            .floatingBar(fade: Spacing.x32) { TabBar(tab: $tab) }
            .navigationDestination(item: $page) { open($0) }
            // A stamp just earned is laid in the book.
            .onAppear { if BookDoor.arriving != nil { page = .book } }
            #if DEBUG
            // "historyfoot" is the end of "history".
            .navigationDestination(item: $debug) { name in debugged(name.replacing("foot", with: "")).defaultScrollAnchor(name.hasSuffix("foot") ? .bottom : nil) }
            #endif
        }
        #if DEBUG
        // A page pushed at once on start never comes.
        .task {
            guard let name = Dump.screen else { return }
            try? await Task.sleep(for: .seconds(1))
            debug = name
        }
        #endif
    }

    @ViewBuilder private func open(_ page: Page) -> some View {
        switch page {
        case .saved: Saved(finder: finder)
        case .been: Saved(finder: finder, shown: .been)
        case .friends: FriendsPage()
        case .settings: SettingsPage()
        case .goal, .streak: WeekPage()
        case .badges: BadgesPage()
        case .history: HistoryView()
        case .book: BookPage(finder: finder)
        }
    }
    #if DEBUG
    @ViewBuilder private func debugged(_ name: String) -> some View {
        switch name {
        case "badge": BadgePage(badge: .oneMile); case "tobadge": BadgePage(badge: .hundredMiles); case "outings": AllOutings(); case "day": DayPage(date: Clock.now)
        case "historyweek": HistoryView(period: .week); case "historyyear": HistoryView(period: .year)
        case "membership": MembershipPage(); case "profile": ProfilePage(); case "security": SecurityPage()
        case "alerts": AlertsPage(); case "health", "connect": ConnectPage(); case "about": AboutPage()
        default: if let page = Page(rawValue: name) { open(page) } else { SettingsPage() }
        }
    }
    #endif

    @ViewBuilder private var signs: some View {
        PageTitle(tr("You")).foregroundStyle(Kit.ink).accessibilityAddTraits(.isHeader)
        Spacer(minLength: 0)
        RoundSign("bookmark", tr("Saved")) { page = .saved }
        // Somebody wants to be friends: a dot.
        RoundSign("person.2", tr("Friends")) { page = .friends }.accessibilityValue(asked)
            .overlay(alignment: .topTrailing) { if !asked.isEmpty { Circle().fill(Kit.deep).stroke(Kit.paper, lineWidth: 2).frame(width: 12, height: 12).allowsHitTesting(false).accessibilityHidden(true) } }
        RoundSign("gearshape", tr("Settings")) { page = .settings }
    }
    private var asked: String {
        let all = social.asking
        return all.isEmpty ? "" : all.count == 1 ? all[0].from.map { tr("\($0.name) asked to be friends") } ?? tr("Someone asked to be friends") : tr("\(all.count) people asked to be friends")
    }

    // MARK: This week

    private func week(_ t: Tally) -> some View {
        let goal = Goal.days(stored), done = Int(Goal().done(t.all, now: t.now, calendar: .current)), so = "\(done)", days = t.streak.days
        return (type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Spacing.x24)) : AnyLayout(HStackLayout(alignment: .top, spacing: 0))) {
            sign(goal == nil ? tr("Set a goal") : tr("This week"), goal.map { tr("\(so) of \($0) days") }) { WeekRing(done: done, goal: goal) }.accessibilityIdentifier("goal")
            sign(tr("Day streak"), days == 1 ? tr("1 day") : tr("\(days) days")) { StreakFlame(days: days).frame(width: 128, height: 128) }.accessibilityIdentifier("streak")
        }
    }
    /// The ring and the flame, each with its word. Both open the week.
    private func sign(_ name: String, _ value: String?, @ViewBuilder _ art: () -> some View) -> some View {
        Button { page = .goal } label: {
            VStack(spacing: Spacing.x12) { art(); Text(name).font(Kit.font("Manrope", 16, 680, .callout)).tracking(-0.4).multilineTextAlignment(.center) }.frame(maxWidth: .infinity).contentShape(.rect)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityValue(value ?? "").accessibilityAddTraits(.isButton)
    }

    // MARK: The badges

    private func badges(_ all: [Award]) -> some View {
        let earned = all.latest, large = type.isAccessibilitySize
        return VStack(alignment: .leading, spacing: Spacing.x8) {
            PartHead(tr("Badges"), more: tr("\(earned.count) of \(all.count)")) { page = .badges }.accessibilityIdentifier("badges")
            if earned.isEmpty { one(Award(badge: .firstTracks), tr("Record your first route")).accessibilityIdentifier("firstBadge") }
            else if large { ForEach(earned.prefix(3)) { one($0, $0.badge.name).accessibilityIdentifier("badge") } }
            else {
                HRow {
                    HStack(alignment: .top, spacing: Spacing.x16) {
                        ForEach(earned) { a in
                            NavigationLink { BadgePage(badge: a.badge) } label: {
                                // A long name runs a little over its badge on both sides, never into the next one.
                                VStack(spacing: Spacing.x8) { BadgeArt(award: a).frame(width: 72, height: 72); Text(a.badge.name).kitType(.fine, 600).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.75).frame(width: 88).frame(width: 76) }.contentShape(.rect)
                            }
                            .accessibilityElement(children: .ignore).accessibilityLabel(a.badge.name).accessibilityValue(a.day ?? "").accessibilityAddTraits(.isButton).accessibilityIdentifier("badge")
                        }
                    }
                }
            }
        }
    }
    /// A badge with its words beside it.
    private func one(_ a: Award, _ words: String) -> some View {
        NavigationLink { BadgePage(badge: a.badge) } label: {
            HStack(spacing: Spacing.x16) {
                BadgeArt(award: a).frame(width: 72, height: 72)
                Text(words).kitType(.text, 550).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: The stamps

    private var stamps: some View {
        VStack(alignment: .leading, spacing: Spacing.x12) {
            PartHead(tr("Your book"), more: visited.count == 1 ? tr("1 stamp") : tr("\(visited.count) stamps")) { page = .book }.accessibilityIdentifier("yourBook")
            Button { page = .book } label: {
                HStack(spacing: Spacing.x12) { ForEach(visited.prefix(4)) { p in SmallStamp(place: p).frame(width: 74).rotationEffect(.degrees(BookLayout.tilt(p.id) * 2.2)) } }
                    .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }
            .accessibilityHidden(true)
        }
    }

    // MARK: The latest route

    @ViewBuilder private func latest(_ o: Outing?) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x8) {
            PartHead(o == nil ? tr("History") : tr("Latest route"), more: o == nil ? nil : tr("History")) { page = .history }.accessibilityIdentifier("history")
            if let o { LatestRoute(outing: o) }
        }
    }
}

/// The latest way as a wide picture on the land it went over. Its name and how far stand under it, on paper; a tap opens
/// it, where the land can be turned.
private struct LatestRoute: View {
    var outing: Outing
    @State private var trace = Trace(points: [])
    @State private var eye = WorldEye()
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let o = outing
        NavigationLink { OutingView(outing: o) } label: {
            VStack(alignment: .leading, spacing: Spacing.x12) {
                ZStack {
                    SkyGround(look: o.light)
                    if trace.points.count > 1 {
                        World(eye: eye, walked: trace.points, heights: trace.heights, room: CGRect(x: 0.14, y: 0.2, width: 0.72, height: 0.5), foot: Spacing.x8, touch: false)
                    }
                }
                .allowsHitTesting(false).frame(height: 156).clipShape(RoundedRectangle(cornerRadius: Kit.radius, style: .continuous))
                (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.x12))) {
                    Text(o.title).font(Kit.font("Manrope", 19, 700, .title3)).tracking(-0.7).fixedSize(horizontal: false, vertical: true)
                    if !type.isAccessibilitySize { Spacer(minLength: 0) }
                    Text(Say.distance(o.metres)).kitType(.secondary).foregroundStyle(Kit.muted).monospacedDigit()
                }
            }
            .multilineTextAlignment(.leading).contentShape(.rect)
        }
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(o.title), \(Say.day(o.start, zone: o.local)), \(Say.distance(o.metres))").accessibilityIdentifier("latestRoute")
        .task(id: o.id) { trace = await o.trace() }
    }
}

/// A page under You: a morning's sky, the way back with the page's name beside it, and what it holds.
struct YouPage<Content: View>: View {
    var title: String
    /// "4 of 14", at the end of the line.
    var more: String?
    @ViewBuilder var content: Content
    var body: some View {
        ScenePage(tall: 400) { SkyGround() } signs: {
            BackSign()
            Text(title).kitType(.heading, 740).foregroundStyle(Kit.ink).lineLimit(1).minimumScaleFactor(0.6).padding(.leading, Spacing.x4).accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.x8)
            if let more { Text(more).font(Kit.font("Manrope", 15, 650, .subheadline)).foregroundStyle(Kit.soft) }
        } content: {
            VStack(alignment: .leading, spacing: 0) { content }
                .foregroundStyle(Kit.ink).buttonStyle(Pressed())
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
        }
    }
}

/// Nothing here yet: a small sky with its sign, and how it fills.
struct NothingYet: View {
    var icon: String, words: String
    /// Where it is filled from: Home with its places, or a workout.
    enum Way { case home, workout }
    var way: Way?
    @Environment(\.goHome) private var goHome
    @Environment(\.setUp) private var setUp
    var body: some View {
        VStack(spacing: Spacing.x16) {
            SkySign(icon: icon, fill: SkyLook.fog.gradient, size: 80)
            Text(words).kitType(.text).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            if let way { KitButton(text: way == .home ? tr("Find a place") : tr("Start a workout")) { if way == .home { goHome(.home) } else { setUp() } }.padding(.top, Spacing.x16) }
        }
        .frame(maxWidth: .infinity).padding(.top, Spacing.x64)
    }
}

struct Hairline: View { var body: some View { Rectangle().fill(Kit.line).frame(height: 1).accessibilityHidden(true) } }

/// Your places as pictures: the ones you saved, the last one first, and the ones you have been to, with when.
struct Saved: SamePage {
    enum Shown: CaseIterable { case saved, been
        var name: String { switch self { case .saved: tr("Saved"); case .been: tr("Been there") } }
    }
    var finder: Finder
    @State var shown = Shown.saved
    nonisolated static func == (a: Self, b: Self) -> Bool { a.finder === b.finder }
    @Query(filter: #Predicate<Place> { $0.saved }, sort: \Place.savedAt, order: .reverse) private var saved: [Place]
    @Query(filter: #Predicate<Place> { $0.lastVisit != nil }, sort: \Place.lastVisit, order: .reverse) private var visited: [Place]
    @State private var width: CGFloat = 0
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let places = shown == .saved ? saved : visited, large = type.isAccessibilitySize
        YouPage(title: tr("Places")) {
            Words(all: Shown.allCases, chosen: $shown) { $0.name }.padding(.top, Spacing.x12).padding(.bottom, Spacing.x24)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            if places.isEmpty { NothingYet(icon: shown == .saved ? "bookmark" : "flag", words: shown == .saved ? tr("Places you save appear here.") : tr("Places you have been appear here."), way: .home) }
            else if width > 0 {
                // A long name gets a little smaller before it is cut.
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.x12, alignment: .topLeading), count: large ? 1 : 2), alignment: .leading, spacing: Spacing.x24) {
                    ForEach(places) { p in
                        let gem = p.gem, line = shown == .saved ? gem.kind.name : Self.been(p)
                        NavigationLink { PlaceView(gem: gem, sky: nil, finder: finder) } label: {
                            if large { PlaceLine(gem: gem, line: line) } else { PlaceTile(gem: gem, line: line, width: (width - Spacing.x12) / 2) }
                        }
                        .accessibilityIdentifier("place")
                    }
                }
                .minimumScaleFactor(0.8)
            }
        }
    }
    /// "Dec 28 · 3 visits".
    private static func been(_ p: Place) -> String? {
        p.lastVisit.map { Say.day($0, weekday: false) + (p.visits.count > 1 ? " · " + tr("\(p.visits.count) visits") : "") }
    }
}
