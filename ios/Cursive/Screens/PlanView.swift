import MapKit
import MessageUI
import SwiftUI

/// Screen 14: the plan as a ticket. Photo, the day, the route flown in 3D, the timeline, the sky, what to bring, who is in.
struct PlanView: View {
    var finder: Finder
    /// The plan as it was opened, and as it is once moved here.
    private let given: Plan
    @State private var mine: Plan?
    private var plan: Plan { mine ?? given }
    init(plan: Plan, finder: Finder) { given = plan; self.finder = finder }
    /// What the newest forecast says, when it has turned bad since the plan was made.
    @State private var news: TripWatch.News?
    @State private var paywall = false
    @State private var moving = false
    @State private var problem: String?
    @Environment(Store.self) private var store
    @Environment(SkyAlerts.self) private var alerts
    @Environment(\.dismiss) private var dismiss
    @Environment(Social.self) private var social
    /// The place's photo, for a plan a friend sent.
    @State private var picture: Shot?
    @State private var invite = false
    @Environment(\.dynamicTypeSize) private var type
    @State private var go = false
    @State private var everyone = false
    @State private var calendar = false
    private let time = Date.FormatStyle(date: .omitted, time: .shortened)

    var body: some View {
        HeroPage(shot: plan.shot ?? picture, title: plan.placeName, subtitle: subtitle, height: 288) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.momentName + " at " + plan.moment.formatted(.dateTime.hour().minute())).kitType(.heading).foregroundStyle(Kit.ink)
                    Text([plan.leave.map { "Leave at \($0.formatted(time))" }, plan.driveMinutes.map { "\($0) min drive" }].compactMap { $0 }.joined(separator: " · "))
                        .kitType(.text).foregroundStyle(Kit.ink)
                }
                if let news { change(news).padding(.top, Spacing.x16) }
                Perforation().padding(.vertical, 24)
                if plan.drive.count > 1 || plan.walk.count > 1 {
                    RouteFlight(plan: plan).frame(height: 260).clipShape(.rect(cornerRadius: Kit.radius))
                    Text([plan.driveMinutes.map { "\($0) min drive" }, plan.walkMetres.map { "\(Gem.distance($0)) on foot" }].compactMap { $0 }.joined(separator: " · "))
                        .kitType(.secondary).foregroundStyle(Kit.muted).padding(.top, 8).padding(.bottom, 16)
                }
                timeline
                VStack(alignment: .leading, spacing: 4) {
                    // One verdict on the ticket: the planned hour's, as in the header (audit 1).
                    if news == nil, let sky = plan.sky, let chance = plan.chance ?? (sameHour ? sky.chance : nil) {
                        KitFact(icon: "cloud", title: chance.cloudsBelow,
                                detail: sameHour ? sky.reason : "For \(plan.moment.formatted(.dateTime.weekday(.wide).hour().minute())). A chance, not a promise.")
                    }
                    if let weather = news?.weather ?? plan.weather { KitFact(icon: "wind", title: "Weather then", detail: weather) }
                    KitFact(icon: "backpack", title: "Bring along", detail: bring)
                    if let parking = plan.parking { KitFact(icon: "parkingsign", title: "Parking", detail: parking) }
                }
                .padding(.top, 8)
                Perforation().padding(.vertical, 24)
                Text("Who's in").kitType(.heading).foregroundStyle(Kit.ink)
                HRow {
                    HStack(spacing: 16) {
                        if let shared {
                            ForEach(shared.coming) { m in
                                let me = m.user_id == social.me?.id
                                Face(text: me ? "You" : Person(id: "", name: m.name).initials, caption: m.rsvp == .maybe ? "Maybe" : m.user_id == shared.owner ? "Host" : me ? "In" : m.name.split(separator: " ").first.map(String.init), filled: me)
                            }
                        } else { Face(text: "You", filled: true) }
                        ForEach(plan.crew) { Face(text: $0.initials, caption: $0.name.split(separator: " ").first.map(String.init)) }
                    }
                }
                .padding(.top, 12)
                if let shared {
                    if !social.hosts(shared) { AnswerRow(plan: shared) { if $0 == .no { dismiss() } }.padding(.top, Spacing.x16) }
                    if [.yes, .maybe].contains(shared.answer(of: social.me?.id)) { ChatLine(plan: shared).padding(.top, Spacing.x8) }
                }
                if let meet = plan.meet { Text("Meet first at \(meet)").kitType(.secondary).foregroundStyle(Kit.muted).padding(.top, 8) }
                ForEach(plan.notes, id: \.self) { Text($0).kitType(.secondary).foregroundStyle(Kit.muted).padding(.top, 8) }
                // The host's page: everyone in one message, and the plan in the calendar.
                VStack(alignment: .leading, spacing: 0) {
                    // Messages only where the device can send texts; elsewhere the share sheet (WhosIn does the same).
                    if !plan.crew.isEmpty {
                        if MFMessageComposeViewController.canSendText() {
                            KitButton(text: "Message everyone", icon: "message", style: .quiet) { everyone = true }
                        } else {
                            ShareLink(item: plan.message) { Label("Message everyone", systemImage: "message").modifier(PillLook(main: false)) }
                                .buttonStyle(Pressed())
                        }
                    }
                    KitButton(text: "Add to Calendar", icon: "calendar.badge.plus", style: .quiet) { calendar = true }
                }
                .padding(.top, 16)
            }
        }
        .actionBar {
                KitButton(text: "Go", icon: "location.north", style: .quiet) { go = true }
        } main: {
                KitButton(text: "Invite friends") { invite = true }
        }
        .task {
            await social.refresh()
            if plan.shot == nil, let row = try? await PlacesAPI.live.get([plan.placeID]).first { picture = await Photos.fetch(Candidate(row), width: 1280) }
        }
        // Judged again for each hour the plan is at, and again once Pro is bought.
        .task(id: "\(plan.moment) \(store.pro)") { news = await alerts.news(plan, pro: store.pro) }
        .kitSheet(isPresented: $paywall) { Paywall(shot: plan.shot ?? picture) }
        .navigationDestination(isPresented: $invite) { WhosIn(plan: plan) }
        .navigationDestination(isPresented: $go) { TrackingView(plan: plan) }
        .sheet(isPresented: $everyone) { Composer(recipients: plan.crew.compactMap(\.phone), body: plan.message).ignoresSafeArea() }
        .sheet(isPresented: $calendar) { CalendarSheet(plan: plan).ignoresSafeArea() }
    }

    /// One calm line under the time: what changed, and with Pro what is better. Only the host can move a shared plan.
    private func change(_ news: TripWatch.News) -> some View {
        let pro = FreeTier.tripWatch(pro: store.pro)
        let better = !pro ? nil : news.time.map { "\(TripWatch.say($0, zone: .current)) looks better." } ?? news.place.map { "\($0) looks better at the same time." }
        return VStack(alignment: .leading, spacing: Spacing.x4) {
            Text([news.words, better].compactMap { $0 }.joined(separator: " "))
                .kitType(.text, 550).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("tripNews")
            if !pro {
                Button { paywall = true } label: {
                    Text("Get told, and see a better time, with Pro").kitType(.secondary).foregroundStyle(Kit.muted)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(Pressed())
            } else if let time = news.time, let moved = news.moved, social.mayMove(plan) {
                // The quiet button's look, with every line of it: at the largest text KitButton's two cut the time off.
                Button { move(moved) } label: {
                    Text(moving ? "One moment…" : "Move to \(TripWatch.say(time, zone: .current))")
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).modifier(PillLook(main: false))
                }
                .buttonStyle(Pressed()).disabled(moving)
            }
            if let problem { Text(problem).kitType(.secondary).foregroundStyle(Kit.ink) }
        }
    }

    private func move(_ to: Plan) {
        moving = true; problem = nil
        Task {
            defer { moving = false }
            do { try await social.move(to); news = nil; mine = to; alerts.tripsChanged() }
            catch { problem = (error as? SocialError ?? .server).words }
        }
    }

    private var shared: SharedPlan? { social.shared(plan) }
    /// The answer's own hour is the planned one (within the 90 minutes an hour's forecast covers).
    private var sameHour: Bool { plan.sky?.hour.map { abs($0.timeIntervalSince(plan.moment)) <= 5400 } ?? false }

    /// "Water, a warm layer".
    private var bring: String { let list = plan.bring.joined(separator: ", ").lowercased(); return list.prefix(1).uppercased() + list.dropFirst() }

    /// The day, and a summit's chance of clouds below, under the title.
    private var subtitle: String {
        let chance = plan.sky.flatMap { sky in news != nil ? .poor : plan.chance ?? (sameHour ? sky.chance : nil) }
        return [plan.moment.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()), chance?.cloudsBelow].compactMap { $0 }.joined(separator: " · ")
    }

    /// Time, dot and step side by side; at the accessibility sizes the time sits over its step, since a 72 pt column
    /// broke it by the letter ("1:1 / 7 P / M").
    private var timeline: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(plan.steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .top, spacing: 16) {
                    if !type.isAccessibilitySize {
                        Text(step.time.formatted(time)).font(Kit.inter(15, 600).monospacedDigit()).foregroundStyle(Kit.ink).frame(width: 72, alignment: .leading)
                    }
                    VStack(spacing: 0) {
                        Circle().fill(i == plan.steps.count - 1 ? Kit.ink : Kit.icon).frame(width: 7, height: 7).padding(.top, 8)
                        if i < plan.steps.count - 1 { Rectangle().fill(Kit.line).frame(width: 1).frame(maxHeight: .infinity) }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        if type.isAccessibilitySize { Text(step.time.formatted(time)).font(Kit.inter(15, 600).monospacedDigit()).foregroundStyle(Kit.ink) }
                        Text(step.title).font(Kit.inter(16, 500)).foregroundStyle(Kit.ink)
                        Text(step.detail).kitType(.secondary).foregroundStyle(Kit.muted)
                    }
                    .padding(.bottom, 16)
                }
            }
        }
    }
}

/// The edge of a ticket: a dashed line with a half notch at each end.
struct Perforation: View {
    var body: some View {
        HStack(spacing: 0) {
            Circle().fill(Kit.warm).frame(width: 18, height: 18).offset(x: -Kit.margin - 9)
            Line().stroke(Kit.line, style: StrokeStyle(lineWidth: 1, dash: [5, 5])).frame(height: 1)
            Circle().fill(Kit.warm).frame(width: 18, height: 18).offset(x: Kit.margin + 9)
        }
        .accessibilityHidden(true)
    }
    struct Line: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: 0, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } } }
}

/// The route on Cursive's 3D model of the mountain: the camera flies in from the start of the walk to the top, friends stand on the line.
/// Reduce Motion: it stays still.
struct RouteFlight: View {
    var plan: Plan
    @State private var fly = 0
    @State private var exploring = false

    /// The plan's hour: its sun. No cloud sea on the card: it would hide the land and the route under a pale wash.
    private var moment: SkyMoment {
        var m = SkyMoment.at(plan.moment, lat: plan.lat, lon: plan.lon, hours: [], relief: nil)
        m.verdict = plan.chance ?? plan.sky?.chance
        return m
    }

    var body: some View {
        let route = (plan.drive.suffix(60) + plan.walk).map { CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) }
        TerrainView(summit: .init(latitude: plan.lat, longitude: plan.lon), route: route, faces: plan.crew.map(\.initials), mode: .flight, moment: moment, skin: .navy, paperSky: true, replay: fly)
            // On the model only: on the whole card it hid the turn and fly buttons from VoiceOver.
            .accessibilityLabel("Route to \(plan.placeName) on a 3D model")
            // At the top: the bar's fade at the foot of the page never reaches them (coordinator, a97094c).
            .overlay(alignment: .topTrailing) {
                HStack(spacing: Spacing.x8) {
                    Button { exploring = true } label: { Image(systemName: "rotate.3d") }.buttonStyle(Circled()).accessibilityLabel("Turn the 3D model")
                    Button { fly += 1 } label: { Image(systemName: "play.fill") }.buttonStyle(Circled()).accessibilityLabel("Fly the route again")
                }
                .padding(Spacing.x12)
            }
            .fullScreenCover(isPresented: $exploring) {
                TerrainExplorer(title: plan.placeName, summit: .init(latitude: plan.lat, longitude: plan.lon), route: route, faces: plan.crew.map(\.initials), moment: moment, skin: .navy)
            }
    }

}

extension Plan {
    var gem: Gem { Gem(candidate: Candidate(id: placeID, name: placeName, kind: kind, metres: 0, latitude: lat, longitude: lon, ele: ele), shot: shot) }
    /// What goes in the message to friends. A join link comes with accounts.
    var message: String {
        let t = Date.FormatStyle(date: .omitted, time: .shortened)
        return "\(momentName) at \(placeName), \(moment.formatted(.dateTime.weekday(.wide).month().day())). "
            + (leave.map { "Leaving \($0.formatted(t)). " } ?? "") + "In or out? "
            + gem.mapsLink.absoluteString
    }
}
