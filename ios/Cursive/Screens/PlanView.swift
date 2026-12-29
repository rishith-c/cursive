import MapKit
import MessageUI
import SwiftUI

/// A plan: its place under the clock, when to leave, to be there and the light, the sky of that hour and who is in. The
/// chat, the way there and what to bring are a sign each. The way to call it off is the last thing on it.
struct PlanView: SamePage {
    var finder: Finder
    /// The plan as it was opened, and as it is once moved here.
    private let given: Plan
    @State private var mine: Plan?
    private var plan: Plan { mine ?? given }
    /// Takes this page away once the plan is off. Without it the Plans tab opens: the pages behind, where the plan was
    /// made or found, are about a plan that is gone.
    private let close: (() -> Void)?
    init(plan: Plan, finder: Finder, close: (() -> Void)? = nil) { given = plan; self.finder = finder; self.close = close }
    nonisolated static func == (a: Self, b: Self) -> Bool { a.given == b.given && a.finder === b.finder }
    /// What the newest forecast says, when it has turned bad since the plan was made.
    @State private var news: TripWatch.News?
    /// The newest forecast for its hour, once it is here.
    @State private var newest: SkyHour?
    @State private var trail = TrailModel()
    @State private var paywall = false
    @State private var moving = false
    @State private var problem: String?
    @Environment(Store.self) private var store
    @Environment(SkyAlerts.self) private var alerts
    @Environment(\.dismiss) private var dismiss
    @Environment(Social.self) private var social
    /// The place's photo, for a plan a friend sent.
    @State private var photo: Shot?
    @State private var invite = false
    @Environment(\.guest) private var guest
    @Environment(\.dynamicTypeSize) private var type
    @State private var go = false
    @State private var calendar = false
    /// The time just put in the calendar.
    @State private var noted: Date?
    /// Which maps app shows the way there.
    @State private var leading = false
    @State private var page: Page?
    private enum Page: String, Hashable { case people, route, bring, place, chat }
    /// Cancelling: the question, the server's answer to it, and the message to the others after it.
    @State private var asking = false
    @State private var ending = Try()
    @State private var telling = false
    @Environment(\.goHome) private var goHome

    private var large: Bool { type.isAccessibilitySize }
    private var shared: SharedPlan? { social.shared(plan) }
    private var place: Gem { plan.gem(photo) }
    /// In it: whoever made it, and friends who said yes or maybe.
    private var joined: Bool { shared.map { [.yes, .maybe].contains($0.answer(of: social.me?.id)) } ?? true }
    /// A guest comes along: only members ask others.
    private var asks: Bool { joined && !guest }
    /// Someone else is in it, or asked.
    private var company: Bool { !plan.crew.isEmpty || (shared?.plan_members.count ?? 0) > 1 }
    /// Whoever made it can call it off. A friend's plan is left with the answers.
    private var endable: Bool { social.mayMove(plan) && plan.moment > Clock.now }

    var body: some View {
        ScenePage(tall: 378, words: 241) { Melt { Scenery(gem: place, at: plan.moment) } } signs: {
            BackSign()
            Spacer(minLength: 0)
            if asks, company { RoundSign("person.badge.plus", tr("Invite friends")) { invite = true }.disabled(ending.busy) }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: Spacing.x12) {
                    OpenName(name: plan.placeName).accessibilityAddTraits(.isHeader).accessibilityIdentifier("ticketName")
                    Spacer(minLength: 0)
                    Button { page = .place } label: { PaperSign("arrow.up.forward") }.accessibilityLabel(tr("About \(plan.placeName)")).accessibilityHint(tr("Opens the place"))
                }
                .overlay(alignment: .topTrailing) { CreditMark(shot: place.shot).aside(CreditMark.room, y: -Spacing.x48) }
                let stops = stops
                HStack(spacing: Spacing.x8) {
                    Image(systemName: "calendar").font(.system(size: 17, weight: .medium)).accessibilityHidden(true)
                    Text(day(stops)).kitType(.text, 550).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("ticketWhen")
                }
                .foregroundStyle(Kit.soft).padding(.top, Spacing.x8)
                if guest { FreeUntil(plan: plan).padding(.top, Spacing.x8) }
                if stops.count > 1 { Stops(all: stops).padding(.top, Spacing.x24) }
                if let local = plan.localTime { Text(local).kitType(.fine).foregroundStyle(Kit.muted).padding(.top, Spacing.x12).accessibilityIdentifier("localTime") }
                Hairline().padding(.top, Spacing.x24)
                VStack(alignment: .leading, spacing: 0) {
                    if let news { change(news) } else if let sky { SkyLine(sky: sky) }
                    if company { people } else if asks { Button { invite = true } label: { SignRow(icon: "person.badge.plus", text: tr("Invite friends")) } }
                    if let shared, !social.hosts(shared) { AnswerRow(plan: shared) { if $0 == .no { dismiss() } }.padding(.vertical, Spacing.x8) }
                }
                .padding(.vertical, Spacing.x8)
                Hairline()
                signs.padding(.top, Spacing.x12)
                if noted != plan.moment, social.calendarIsOld(plan) { Text(tr("Your calendar still has the old time.")).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).padding(.vertical, Spacing.x8) }
                if news != nil || sky != nil { WeatherMark() }
                // At the largest text the foot has no room for it.
                if large, endable { cancel }
            }
            .foregroundStyle(Kit.ink).buttonStyle(Pressed()).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x16)
        }
        .actionBar { EmptyView() } main: {
            VStack(spacing: Spacing.x4) {
                HStack(spacing: Spacing.x12) {
                    KitButton(text: tr("Directions"), icon: "arrow.triangle.turn.up.right.diamond") { leading = true }.directions($leading, to: place, finder)
                    Button { Haptics.play(.click); go = true } label: {
                        Image(systemName: "play.fill").font(.system(size: 22)).foregroundStyle(Kit.ink).frame(width: 64, height: 64).background(Kit.sea, in: .circle).contentShape([.interaction, .accessibility], .circle)
                    }
                    .buttonStyle(Pressed()).accessibilityLabel(tr("Go"))
                }
                // Not while it is being cancelled: an outing would begin on a plan that is gone.
                .disabled(ending.busy)
                if !large, endable { cancel }
            }
            .padding(.bottom, large || !endable ? 0 : -Spacing.x12)
        }
        .task {
            await social.refresh()
            let found = await plan.photo()
            withAnimation(.easeOut(duration: 0.25)) { photo = found }
        }
        .task { await trail.load(place.coordinate) }
        // Judged again for each hour the plan is at, and again once a membership is bought.
        .task(id: "\(plan.moment) \(store.pro)") { let found = await alerts.news(plan, pro: store.pro); newest = found.hour; news = found.change }
        .kitSheet(isPresented: $paywall) { Paywall(shot: place.shot) }
        .navigationDestination(isPresented: $invite) { WhosIn(plan: plan) }
        .navigationDestination(isPresented: $go) { TrackingView(plan: plan) }
        .navigationDestination(item: $page) { p in
            switch p {
            case .people: PeoplePage(plan: plan)
            case .route: RoutePage(plan: plan, weather: newest.map(PlanMath.weather))
            case .bring: BringPage(plan: plan)
            // Judged there as here: a plan to stand above the clouds is no open sky.
            case .place: PlaceView(gem: place, sky: plan.sky.map { SkyCall(chance: chance ?? .poor, hour: plan.moment, reason: $0.reason, relief: $0.relief) }, aim: Aim(date: plan.moment, name: plan.momentName, zone: plan.clock), finder: finder)
            case .chat: if let shared { ChatPage(plan: shared) }
            }
        }
        .sheet(isPresented: $calendar) { CalendarSheet(plan: plan) { social.savedToCalendar(plan); noted = plan.moment }.ignoresSafeArea() }
        .sheet(isPresented: $telling, onDismiss: isOff) { OffMessage(plan: plan) }
        // The host called it off while it was open here: Plans says so. Not from under an outing that has begun.
        .onChange(of: !go && social.calledOff.contains { $0.id == plan.id }, initial: true) { _, off in if off { isOff() } }
        #if DEBUG
        // -page route: a page of the ticket just made (`-screen ticket`).
        .task {
            let args = Dump.args, page = args.firstIndex(of: "-page").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil } ?? Dump.screen ?? ""
            try? await Task.sleep(for: .seconds(1))
            switch page { case "invite": invite = true; case "cancel": asking = true; default: self.page = Page(rawValue: page) }
        }
        #endif
    }
    /// Taken away once more: a message's page keeps its plan again when the forecast comes, also while the others are
    /// written to.
    private func isOff() { PlanStore.remove(plan.id); if let close { close() } else { goHome(.plans) } }

    // MARK: When

    /// When to leave, to be there, and the light: as many as are known, in their order.
    private var stops: [Stop] {
        let there = plan.steps.first { $0.title == "Arrive" }?.time, sun = Sun.near(plan.moment, lat: plan.lat, lon: plan.lon)
        let light = sun.flatMap { s in s.at >= there ?? plan.leave ?? .distantPast ? Stop(icon: s.icon, name: s.name, at: s.at, zone: plan.clock, light: true) : nil }
        let drive = plan.driveMinutes.map { DrivePage.length(Double($0) * 60) }, walk = plan.walkMetres.flatMap { $0 > 80 ? Say.distance($0) : nil }
        return [plan.leave.map { Stop(icon: "car", name: tr("Leave"), at: $0, said: PlanMath.leaving($0, for: plan.moment, there: plan.clock), way: there == nil ? nil : drive.map { .drive($0) }) },
                there.map { Stop(icon: "mappin.and.ellipse", name: tr("Arrive"), at: $0, zone: plan.clock, way: walk.map { .walk($0) }) },
                light ?? Stop(icon: "flag", name: plan.momentName.split(separator: ",").first.map { Plan.shown(String($0)) } ?? tr("Start##a time"), at: plan.moment, zone: plan.clock)].compactMap { $0 }
    }
    /// "Saturday, Jan 2", with the time where the signs under it do not say it: the sun is named only for its own minute.
    private func day(_ stops: [Stop]) -> String {
        let last = stops.last, same = last.map { abs($0.at.timeIntervalSince(plan.moment)) < 150 } ?? false
        if same, stops.count > 1 { return Say.day(plan.moment, zone: plan.clock) }
        return "\(Say.day(plan.moment, zone: plan.clock)) · \(same && last?.light == true ? "\(last!.name) " : "")\(Say.time(plan.moment, plan.clock))"
    }

    // MARK: The sky and the people

    /// The forecast's hour for the plan, once it is there. Its chance is judged again by the newest forecast; what was
    /// likely when it was made stands in until then.
    private var sky: PlanSky? { PlanSky(chance: chance, hour: trail.weather?.hour(at: plan.moment), at: place.spot) }
    private var chance: SkyCall.Chance? {
        guard let s = plan.sky else { return nil }
        return newest.flatMap { TripWatch.verdict(plan, hours: [$0]) } ?? plan.chance ?? (s.hour.map { abs($0.timeIntervalSince(plan.moment)) <= 5_400 } == true ? s.chance : nil)
    }
    /// What changed, in the place of the sky, and for members what is better. Only the host can move a shared plan.
    private func change(_ news: TripWatch.News) -> some View {
        let pro = FreeTier.tripWatch(pro: store.pro)
        let better = !pro ? nil : news.time.map { tr("\(TripWatch.say($0, zone: plan.clock)) looks better.") } ?? news.place.map { tr("\($0) looks better at the same time.") }
        return VStack(alignment: .leading, spacing: Spacing.x8) {
            HStack(spacing: Spacing.x12) {
                if !large { SkyDisc(look: sky.flatMap { [.rain, .snow, .storm].contains($0.look) ? $0.look : nil } ?? .cloud, size: 46) }
                Text([news.words, better].compactMap { $0 }.joined(separator: " ")).kitType(.text, 550).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("tripNews")
            }
            if !pro, !guest {
                Button { paywall = true } label: {
                    Text(tr("Members get told, and see a better time.")).kitType(.secondary).foregroundStyle(Kit.muted).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect)
                }
            } else if let time = news.time, let moved = news.moved, social.mayMove(plan) {
                WordPill(text: moving ? tr("One moment…") : tr("Move to \(TripWatch.say(time, zone: plan.clock))"), icon: "calendar", wide: true) { move(moved) }.disabled(moving)
            }
            if let problem { Text(problem).kitType(.secondary) }
        }
        .padding(.vertical, Spacing.x8)
    }
    private func move(_ to: Plan) {
        moving = true; problem = nil
        Task {
            defer { moving = false }
            do { try await social.move(to); Haptics.play(.click); news = nil; newest = nil; mine = to; alerts.tripsChanged() }
            catch { problem = (error as? SocialError ?? .server).words }
        }
    }

    private var people: some View {
        Button { page = .people } label: {
            HStack(spacing: Spacing.x8) {
                Faces(plan: plan, size: 40)
                Spacer(minLength: Spacing.x8)
                Text(counts).foregroundStyle(Kit.muted)
                Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
            }
            .kitType(.secondary).multilineTextAlignment(.trailing).frame(minHeight: 62).contentShape(.rect)
        }
        .accessibilityElement(children: .combine).accessibilityHint(tr("Who’s in"))
    }
    /// "2 in · 1 maybe"; whoever was only asked is counted for the host.
    private var counts: AttributedString {
        let all = shared?.plan_members ?? [], n = { (a: Member.Answer) in all.count { $0.rsvp == a } }
        let asked = plan.crew.count + (shared.map(social.hosts) == true ? n(.invited) : 0)
        var words = AttributedString(), first = true
        for (count, said) in [(n(.yes), tr("\(n(.yes)) in")), (n(.maybe), tr("\(n(.maybe)) maybe")), (asked, tr("\(asked) asked"))] where count > 0 {
            var part = AttributedString((first ? "" : " · ") + said)
            if first { part.font = Kit.style(.secondary, 650); part.foregroundColor = Kit.ink }
            words += part; first = false
        }
        return words
    }

    // MARK: Further

    /// A friend's plan can come with nothing but its time.
    private var hasRoute: Bool {
        plan.drive.count > 1 || plan.walk.count > 1 || !plan.steps.isEmpty || !plan.notes.isEmpty || [news?.weather, plan.weather, plan.parking, plan.meet].contains { $0 != nil }
    }
    private var signs: some View {
        SignTiles {
            if shared != nil, joined {
                let new = social.unread(plan.id)
                SignTile("bubble.left", tr("Chat"), new: new) { page = .chat }.accessibilityLabel(new > 0 ? tr("Chat, \(new) new") : tr("Chat")).accessibilityIdentifier("chatLine")
            }
            if hasRoute { SignTile("point.topleft.down.to.point.bottomright.curvepath", tr("Route")) { page = .route } }
            if !plan.bring.isEmpty { SignTile("backpack", tr("Bring")) { page = .bring }.accessibilityLabel(tr("What to bring")) }
            SignTile("calendar.badge.plus", tr("Calendar")) { calendar = true }.accessibilityLabel(tr("Add to Calendar"))
        }
    }

    private var cancel: some View {
        VStack(spacing: 0) {
            if let p = ending.problem { Text(p).kitType(.secondary).foregroundStyle(Kit.ink).multilineTextAlignment(.center) }
            Button { asking = true } label: { Text(ending.busy ? tr("Cancelling…") : tr("Cancel plan")).kitType(.secondary, 500).foregroundStyle(Kit.muted).frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect) }
                .buttonStyle(Pressed()).disabled(ending.busy)
                .modifier(CancelQuestion(plan: plan, asking: $asking, attempt: ending) { tell in if tell { telling = true } else { isOff() } })
        }
    }
}

/// A few ways further side by side, each a sign with its word; under one another at the largest text.
struct SignTiles<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var type
    @ViewBuilder var signs: Content
    var body: some View { (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .top, spacing: 0))) { signs } }
}
struct SignTile: View {
    @Environment(\.dynamicTypeSize) private var type
    var icon: String, name: String, new: Int, action: () -> Void
    init(_ icon: String, _ name: String, new: Int = 0, action: @escaping () -> Void) { self.icon = icon; self.name = name; self.new = new; self.action = action }
    var body: some View {
        Button(action: action) {
            if type.isAccessibilitySize { SignRow(icon: icon, text: new > 0 ? tr("\(name), \(new) new") : name) } else {
                VStack(spacing: Spacing.x4) {
                    Image(systemName: icon).font(.system(size: 24, weight: .regular)).frame(height: 32).overlay(alignment: .topTrailing) { NewCount(count: new) }
                    Text(name).kitType(.fine, 600).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                }
                .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, minHeight: 76).contentShape([.interaction, .accessibility], .rect)
            }
        }
        .buttonStyle(Pressed())
    }
}

/// One moment of the way: its sign, its name and its time.
/// What the sky will be at a plan's hour: its look, its words and how warm it is, as far as that is known.
struct PlanSky {
    var look: SkyLook, words: String, degrees: String?
    init?(chance: SkyCall.Chance?, hour: TrailHour?, at p: Point) {
        let seen = hour?.look(lat: p.lat, lon: p.lon)
        // Rain is said before fog.
        if let fog = chance?.fog, seen.map({ [.rain, .snow, .storm].contains($0) }) != true { look = .fog; words = fog }
        else if let seen, let hour { look = seen; words = Self.words(seen, cloud: hour.cloud) }
        else { return nil }
        degrees = hour.map { Trail.degrees($0.temp) }
    }
    private static func words(_ look: SkyLook, cloud: Double) -> String {
        switch look {
        case .fog: tr("Fog"); case .rain: tr("Rain"); case .snow: tr("Snow"); case .storm: tr("Thunderstorm"); case .cloud: tr("Cloudy")
        case .clear, .colour, .night: cloud < 0.3 ? tr("Clear sky") : tr("Some cloud")
        }
    }
}

private struct SkyLine: View {
    var sky: PlanSky
    var body: some View {
        HStack(spacing: Spacing.x12) {
            SkyDisc(look: sky.look, size: 46)
            Whole(sky.words).kitType(.text, 600).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Spacing.x8)
            if let degrees = sky.degrees { Text(degrees).font(Kit.font("Manrope", 21, 720, .title3)).tracking(-0.8) }
        }
        .frame(minHeight: 62).accessibilityElement(children: .combine)
    }
}

extension TrailWeather {
    /// The hour nearest to a time, where the forecast reaches it.
    func hour(at t: Date) -> TrailHour? {
        hours.min { abs($0.date.timeIntervalSince(t)) < abs($1.date.timeIntervalSince(t)) }.flatMap { abs($0.date.timeIntervalSince(t)) <= 5_400 ? $0 : nil }
    }
}

extension Sun {
    /// Its rise or set, where a time is within three quarters of an hour of it.
    struct Edge { var at: Date, up: Bool; var name: String { up ? tr("Sunrise") : tr("Sunset") }; var icon: String { up ? "sunrise" : "sunset" } }
    static func near(_ t: Date, lat: Double, lon: Double) -> Edge? {
        let day = crossings(-0.833, on: t, lat: lat, lon: lon)
        return [day.rise.map { Edge(at: $0, up: true) }, day.set.map { Edge(at: $0, up: false) }].compactMap { $0 }.first { abs($0.at.timeIntervalSince(t)) <= 45 * 60 }
    }
}

/// Asks once whether to cancel a plan of one's own, on its page and on its row in Plans, and cancels it.
struct CancelQuestion: ViewModifier {
    @Environment(Social.self) private var social
    @Environment(SkyAlerts.self) private var alerts
    var plan: Plan
    @Binding var asking: Bool
    /// Busy while the server is asked; says why when it did not work.
    var attempt: Try
    /// It is off; true when the others are to be told now.
    var cancelled: (Bool) -> Void

    func body(content: Content) -> some View {
        content.confirmationDialog(tr("Cancel \(plan.placeName) on \(Plan.day(plan.moment, calendar: plan.calendar))?"), isPresented: $asking, titleVisibility: .visible) {
            if invited { Button(tr("Cancel and tell them"), role: .destructive) { cancel(tell: true) } }
            Button(tr("Cancel plan"), role: .destructive) { cancel(tell: false) }
            // Without the role of a cancel button: iOS draws none of those, since a tap beside the question does the same.
            Button(tr("Keep it")) {}
        } message: {
            if let words { Text(words) }
        }
    }

    private func cancel(tell: Bool) { attempt { try await social.cancel(plan); alerts.tripsChanged(plan); cancelled(tell) } }

    /// Someone was asked along: in Cursive, by its link, or named when it was made.
    private var invited: Bool { social.isShared(plan) || !plan.crew.isEmpty }
    /// What it means for them, and for the calendar. Only those who are in it in Cursive hear of it there.
    private var words: String? {
        let inside = social.shared(plan).map { $0.plan_members.contains { $0.user_id != social.me?.id && $0.rsvp != .no } } ?? social.isShared(plan)
        let people = inside ? tr("It goes for everyone you invited. They see it when they next open Cursive.") : invited ? tr("Anyone you asked will hear it only from you.") : nil
        let all = [people, social.inCalendar(plan) ? tr("It stays in your calendar until you delete it there.") : nil].compactMap { $0 }
        return all.isEmpty ? nil : all.joined(separator: " ")
    }
}

/// The words that a plan is off, ready to send: in Messages to the people named with it, where the phone sends texts and
/// has their numbers, else in the share sheet.
struct OffMessage: View {
    var plan: Plan
    var body: some View {
        let numbers = plan.crew.compactMap(\.phone)
        if !numbers.isEmpty, MFMessageComposeViewController.canSendText() { Composer(recipients: numbers, body: plan.offMessage).ignoresSafeArea() }
        else { ShareSheet(items: [plan.offMessage]).presentationDetents([.medium, .large]) }
    }
}

extension Plan {
    var gem: Gem { Gem(candidate: Candidate(id: placeID, name: placeName, kind: kind, metres: 0, latitude: lat, longitude: lon, ele: ele, zone: zone), shot: shot) }
    /// With a photo found later, for a plan that came without one.
    func gem(_ found: Shot?) -> Gem { var g = gem; g.shot = shot ?? found; return g }
    /// The place's photo: a plan a friend sent comes without it.
    func photo() async -> Shot? {
        if let shot { return shot }
        guard let row = try? await PlacesAPI.live.get([placeID]).first else { return nil }
        return await Photos.fetch(Candidate(row), width: 1280)
    }
    /// What goes in the message to friends. A join link comes with accounts.
    var message: String {
        return [tr("\(Self.shown(momentName)) at \(placeName), \(moment.formatted(.dateTime.weekday(.wide).month().day().at(clock)))."),
                leave.map { tr("Leaving \(PlanMath.leaving($0, for: moment, there: clock)).") }, tr("In or out?"), gem.mapsLink.absoluteString].compactMap { $0 }.joined(separator: " ")
    }
}
