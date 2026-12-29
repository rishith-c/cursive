import SwiftData
import SwiftUI

/// One place: its photograph running up under the clock, its name, when to go with that hour's own small sky, and one button.
/// The weather, the walk, the drive and the light are a sign and a number each, and a page of their own.
struct PlaceView: SamePage {
    var gem: Gem
    var sky: SkyCall?
    /// The morning it was opened for: the page speaks of the same one.
    var aim: Aim?
    /// Just paid for: the evening message comes first.
    var welcome = false
    var wish = Wish()
    var finder: Finder
    /// The place with a photo that was looked up here, when it came without one.
    @State private var found: Candidate?
    @State private var asked = false
    /// The photo fills the screen.
    @State private var large = false
    /// The clock at the place, once Apple's maps have said it.
    @State private var zone: TimeZone?
    /// The photo at the width of the screen, once it is here.
    @State private var sharp: Shot?
    /// The drive there and the car park, once Apple Maps has answered.
    @State private var legs: Legs?
    @State private var trail = TrailModel()
    /// The forecast of the sky, for the light of a day.
    @State private var hours: [SkyHour] = []
    /// The time someone chose in Daylight; until then it is the page's own.
    @State private var own: Date?
    @State private var page: Page?
    @State private var lighting = false
    /// The sunrise or sunset whose sign was tapped.
    @State private var lit: Date?
    /// Which maps app shows the way there.
    @State private var leading = false
    @State private var building = false
    @State private var paywall = false
    /// The walk has been measured, or cannot be.
    @State private var walked = false
    @Environment(Store.self) private var store
    @Environment(SkyAlerts.self) private var alerts
    @Environment(\.displayScale) private var scale
    /// Read, so that "Tomorrow" is said anew when the app comes back to this page on another day.
    @Environment(\.scenePhase) private var phase
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var type
    /// Read for the bookmark, so it fills when the evening switch saves the place.
    @Query(filter: #Predicate<Place> { $0.saved }) private var saved: [Place]

    nonisolated static func == (a: Self, b: Self) -> Bool { a.gem == b.gem && a.sky == b.sky && a.aim == b.aim && a.welcome == b.welcome && a.wish == b.wish && a.finder === b.finder }

    private enum Page: Hashable { case weather, walk, drive }

    private var photo: Shot? { sharp ?? gem.shot }
    private var whole: Gem {
        var g = gem
        if let found { g.candidate = found }
        if let zone { g.candidate.zone = zone.identifier }
        g.shot = photo
        return g
    }
    /// How far, with the drive the sign below says: the list measured a far place's for no hour of its own.
    private var reach: String { var g = gem; g.drive = legs?.driveSeconds ?? g.drive; return g.reach }
    private var days: Calendar { whole.calendar }
    private var kept: Bool { saved.contains { $0.id == gem.id } }
    private var lat: Double { gem.candidate.latitude }
    private var lon: Double { gem.candidate.longitude }
    private var lead: TimeInterval { PlanMath.lead(legs, metres: gem.candidate.metres) }

    /// The time to be there for: the one chosen, the sky's best hour, the morning it was opened for, or what was asked for.
    private var goal: Date? {
        if let own { return own }
        if let t = sky.flatMap({ $0.chance == .poor ? nil : $0.hour }) ?? aim?.date, t > Clock.now, PlanMath.allows(wish, t, now: Clock.now, calendar: days) { return t }
        guard wish.mood != .none || wish.dated else { return nil }
        return fitting
    }
    /// The best time that fits what was asked for and can still be made.
    private var fitting: Date { PlanMath.fitting(wish, sky: sky, hours: hours, lat: lat, lon: lon, now: Clock.now, lead: lead, calendar: days) }
    private var verdict: Trail.Verdict? { trail.verdict(whole, for: goal) }
    /// What the light of the day opens on besides the sky's own hour: the time tapped or chosen, the morning this page was
    /// opened for, or the one it names. Never `moment`: that moves with the clock, and a page given another time at every
    /// look does not come to rest.
    private var lightAt: Date? {
        if let t = lit ?? own ?? aim?.date { return t }
        if hours.isEmpty || goal != nil && goal == sky?.hour { return nil }
        return goal ?? verdict.map { $0.window.start + (trail.hike?.seconds ?? 0) / 2 }
    }
    private func shine(_ t: Date? = nil) { lit = t; lighting = true }
    /// Without a time of its own, the middle of the best walk: that is when someone stands there.
    private var moment: Date {
        let first = PlanMath.earliest(now: Clock.now, lead: lead)
        if let goal { return own == nil && goal < first ? fitting : goal }
        guard let v = verdict else { return fitting }
        return max(first, v.window.start + (trail.hike?.seconds ?? 0) / 2)
    }

    var body: some View {
        ScenePage(tall: 492, words: 312) {
            Melt { Scenery(gem: whole, at: goal ?? verdict?.window.start) }.overlay(alignment: .top) { opener }
        } signs: {
            BackSign()
            Spacer(minLength: 0)
            RoundSign(kept ? "bookmark.fill" : "bookmark", kept ? tr("Saved") : tr("Save"), action: keep)
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom, spacing: Spacing.x8) {
                    Whole(gem.name).kitType(.title).lineHeight(.title).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    CreditMark(shot: photo, place: gem).padding(.trailing, -CreditMark.room)
                }
                (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x8)) : AnyLayout(HStackLayout(spacing: Spacing.x8))) {
                    if !reach.isEmpty {
                        Label { Text(reach).kitType(.text) } icon: { Image(systemName: "mappin.and.ellipse").font(.system(size: 15, weight: .medium)) }.labelStyle(Tight())
                        if !type.isAccessibilitySize { Spacer(minLength: 0) }
                    }
                    PaperPill(icon: "arrow.triangle.turn.up.right.diamond", text: tr("Directions")) { leading = true }.accessibilityIdentifier("directions").directions($leading, to: whole, finder)
                }
                when.padding(.top, Spacing.x16)
                if let local = whole.localTime { Text(local).kitType(.fine).foregroundStyle(Kit.muted).accessibilityIdentifier("localTime") }
                if welcome { SkySwitch(gem: whole).padding(.top, Spacing.x16) }
                if !warnings.isEmpty { WarningLines(all: warnings).padding(.top, Spacing.x16) }
                facts.padding(.top, Spacing.x24)
                Hairline().padding(.vertical, Spacing.x12)
                if !welcome { SkySwitch(gem: whole) }
                if let place = context.existing(gem), let last = place.lastVisit {
                    SignRow(icon: "flag", text: place.visits.count == 1 ? tr("Been here once") : tr("Been here \(place.visits.count) times"), under: tr("Last on \(last.formatted(date: .abbreviated, time: .omitted))"), leads: false)
                }
                Sources()
            }
            .foregroundStyle(Kit.ink).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
        }
        .actionBar { EmptyView() } main: {
            if verdict?.level == .stop { KitButton(text: tr("Choose another time")) { shine() } } else { KitButton(text: tr("Plan it")) { planIt() } }
        }
        .navigationDestination(item: $page) { p in
            switch p {
            case .weather: WeatherPage(gem: whole, trail: trail, verdict: verdict, about: hour?.date)
            case .walk: if let hike = trail.hike { WalkPage(gem: whole, hike: hike, way: (legs?.walk ?? []).points, verdict: verdict, weather: trail.weather) }
            case .drive: DrivePage(gem: whole, legs: legs, warnings: trail.warnings(for: about, onTheWayOnly: true), finder: finder)
            }
        }
        .navigationDestination(isPresented: $lighting) { SkyScreen(gem: whole, sky: sky, at: lightAt, wish: wish) { own = $0 } }
        .navigationDestination(isPresented: $building) {
            let at = moment
            PlanBuilder(gem: whole, sky: sky, wish: wish, finder: finder, moment: at, chance: SkyMoment.at(at, lat: lat, lon: lon, hours: hours, relief: sky.map { $0.relief ?? gem.candidate.ele ?? 0 }).verdict,
                        chose: own != nil, legs: legs, hours: hours)
        }
        .kitSheet(isPresented: $paywall) { Paywall(shot: photo) }
        .fullScreenCover(isPresented: $large) { if let photo { LargePhoto(gem: whole, shot: photo) } }
        // The photo on the way in may be a row's: this page asks for one as wide as the screen.
        .task {
            var place = found ?? gem.candidate
            if place.photoFile == nil, photo == nil, !asked {
                let lead = await Photos.lead(place)
                // Left before the answer: it is asked for again next time.
                if Task.isCancelled { return }
                asked = true
                if let lead { place.show(lead); found = place }
            }
            if let s = await Photos.fetch(place, width: Photos.width(filling: CGSize(width: 402, height: 520), scale: scale, shot: gem.shot), ahead: true) { sharp = s }
        }
        .task { await light() }
        .task { await trail.load(gem.coordinate) }
        .onChange(of: phase) { if phase == .active { again() } }
        .task { if gem.candidate.zone == nil { zone = await Zones.learn(lat, lon) } }
        .task { await way() }
        .task {
            #if DEBUG
            // Once: this runs again when one comes back from the page it opened.
            guard !Dump.jumped, ["sky", "builder", "ticket", "invite", "weather", "walk", "drive"].contains(Dump.screen) else { return }
            // Not while this page is still growing out of its row: a page pushed then never comes.
            try? await Task.sleep(for: .seconds(Dump.screen == "walk" ? 4 : 1))
            if Task.isCancelled { return }
            Dump.jumped = true
            switch Dump.screen { case "sky": shine(); case "weather": page = .weather; case "walk": page = .walk; case "drive": page = .drive; default: building = true }
            #endif
        }
    }

    /// The forecast of the sky. Not again at every way back from a page further in; and what is there stays when the new one
    /// does not come.
    private func light() async {
        if hours.isEmpty || !trail.fresh, let new = try? await Sky.live.hours(at: gem.coordinate, reaching: goal) { hours = new }
    }
    /// The drive, the walk and the car park.
    private func way() async {
        // Not known where from: then nothing is said about the way there, instead of waiting for it.
        guard let here = await Here.now() else { legs = Legs(); walked = true; return }
        var found = await Planner.travel(to: gem, from: here, leaving: await trail.leaving(for: gem, goal: goal))
        legs = found
        let way = found
        async let walk: Void = trail.measure(way)
        found.parkingName = await Planner.parking(for: gem, found)
        legs = found
        await walk
        walked = true
    }
    /// What did not come, or is too old by now, is asked for again.
    private func again() {
        Task { await light() }
        Task { await trail.load(gem.coordinate) }
        if legs?.driveSeconds == nil { Task { await way() } }
    }

    private func keep() {
        let p = context.place(for: whole)
        p.saved.toggle(); p.savedAt = p.saved ? .now : nil
        Haptics.play(.click)
        // A place that is not kept is not watched: its switch could not be found again.
        if !p.saved { alerts.unwatch(gem.id, pro: store.pro) }
    }

    /// A tap on the picture, above the words, opens it large. A land drawn from its heights is no photo.
    @ViewBuilder private var opener: some View {
        if let photo, photo.source != .terrain {
            GeometryReader { g in
                Button { large = true } label: { Color.clear.frame(width: g.size.width, height: g.size.height * 0.62).contentShape(.rect) }
                    .buttonStyle(.plain).accessibilityLabel(gem.name).accessibilityAddTraits(.isImage).accessibilityIdentifier("photo")
            }
        }
    }

    // MARK: When

    /// When to go and what it will be like, beside the sky of that hour; a danger is said instead. It opens the light of the day.
    private var when: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { shine() } label: {
                HStack(spacing: Spacing.x16) {
                    if !type.isAccessibilitySize { SkyDisc(look: look, size: 60) }
                    VStack(alignment: .leading, spacing: Spacing.x4) {
                        if let t = stop?.title ?? title { Whole(t).font(Kit.font("Manrope", 20, 720, .title3)).tracking(-0.8).accessibilityIdentifier("trailWhen") }
                        if !(stop?.line ?? line).isEmpty { Whole(stop?.line ?? line).kitType(.secondary).foregroundStyle(Kit.muted).accessibilityIdentifier("trailVerdict") }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward").font(.system(size: 14, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
                }
                .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 72, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(Pressed()).accessibilityElement(children: .combine).accessibilityHint(tr("Opens the light of the day")).accessibilityIdentifier("daylight")
            if trail.forecast == .none { KitButton(text: tr("Try again"), style: .quiet, action: again) }
        }
    }
    /// The time the page speaks of.
    private var about: Date? { goal ?? verdict?.window.start }
    private var warnings: [TrailWarning] { trail.warnings(for: about) }
    /// A danger, unless an official warning says it in its own line below.
    private var stop: (title: String?, line: String)? {
        guard let v = verdict, v.level == .stop else { return nil }
        return (warnings.contains { $0.title == v.title } ? title : v.title, v.line)
    }
    private var title: String? { goal.map { BestMornings.when($0, now: Clock.now, zone: whole.zone) } ?? verdict?.title }
    /// The fog below at the time the page speaks of: as it was found, and for a time of one's own by the same rule.
    private var chance: SkyCall.Chance? {
        guard let sky, let goal else { return nil }
        if goal == sky.hour { return sky.chance }
        return own == nil ? nil : SkyMoment.at(goal, lat: lat, lon: lon, hours: hours, relief: sky.relief ?? gem.candidate.ele ?? 0).verdict
    }
    private var line: String {
        let weather = switch trail.forecast { case .waiting: tr("Checking forecast…"); case .none: tr("No forecast right now"); case .ready: verdict?.line ?? tr("No forecast for this time yet") }
        return chance?.fog ?? weather
    }
    /// The hour of the forecast the page speaks of.
    private var hour: TrailHour? {
        guard let hours = trail.weather?.hours, let at = goal ?? verdict?.window.start else { return nil }
        return hours.min { abs($0.date.timeIntervalSince(at)) < abs($1.date.timeIntervalSince(at)) }.flatMap { abs($0.date.timeIntervalSince(at)) <= 5_400 ? $0 : nil }
    }
    private var look: SkyLook {
        // The page says thunder: no gentler sky beside it.
        if let v = verdict, v.level == .stop, trail.weather?.hours.contains(where: { $0.thunder && $0.date > v.window.start - 3_600 && $0.date < v.window.end }) == true { return .storm }
        if chance == .good { return .fog }
        return hour?.look(lat: lat, lon: lon) ?? .clear
    }

    // MARK: The rest, a sign and a number each

    private var facts: some View {
        let rise = sun
        return (type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(alignment: .top, spacing: 0))) {
            IconFact(icon: "thermometer.medium", name: tr("Weather"), value: hour.map { Trail.degrees($0.temp) } ?? (trail.forecast == .waiting ? nil : "–")) { page = .weather }
            if trail.hike != nil || !walked { IconFact(icon: "figure.walk", name: tr("Walk##the way on foot"), value: trail.hike.map { Say.distance($0.metres) }) { if trail.hike != nil { page = .walk } } }
            // Without a road there, nothing is said about one.
            if legs == nil || legs?.driveSeconds != nil { IconFact(icon: "car", name: tr("Drive"), value: legs?.driveSeconds.map(DrivePage.length)) { page = .drive } }
            if let rise { IconFact(icon: rise.up ? "sunrise" : "sunset", name: rise.up ? tr("Sunrise") : tr("Sunset"), value: Say.time(rise.at, whole.zone)) { shine(rise.at) } }
        }
        .animation(.easeOut(duration: 0.26), value: trail.hike == nil && walked)
    }
    /// The sun's own hour nearest to the time to go.
    private var sun: (at: Date, up: Bool)? {
        let at = goal ?? verdict?.window.start ?? Clock.now, c = Sun.crossings(-0.833, on: at, lat: lat, lon: lon, calendar: days)
        let both = [c.rise.map { ($0, true) }, c.set.map { ($0, false) }].compactMap { $0 }
        return both.min { abs($0.0.timeIntervalSince(at)) < abs($1.0.timeIntervalSince(at)) }.map { (at: $0.0, up: $0.1) }
    }

    /// Someone whose membership has ended can still make one plan a week; the next one shows the prices.
    private func planIt() {
        guard FreeTier.canPlan(pro: store.pro, plansThisWeek: Planned.thisWeek()) else { paywall = true; return }
        building = true
    }
}

/// A photo as large as the phone, whole: two fingers or a double tap bring it nearer, a pull down closes it. Who took it and
/// under which licence stands small in the corner.
private struct LargePhoto: View {
    var gem: Gem
    var shot: Shot
    @State private var image: UIImage?
    /// How far it is pulled down.
    @State private var pulled = 0.0
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Kit.ink.opacity(1 - min(0.7, pulled / 200))
            if let image { ZoomedPhoto(image: image, name: gem.name, pulled: { pulled = $0 }, close: { dismiss() }) }
        }
        .ignoresSafeArea()
        .overlay(alignment: .topLeading) { BackSign(closes: true).padding(.horizontal, Kit.margin).padding(.top, Spacing.x8) }
        .overlay(alignment: .bottomLeading) { credit.opacity(1 - min(1, pulled / 60)) }
        .presentationBackground(.clear)
        .accessibilityAction(.escape) { dismiss() }
        // The clock is white on the dark ground; what is made of paper stays light.
        .environment(\.colorScheme, .light).preferredColorScheme(.dark)
        .task {
            image = UIImage(contentsOfFile: Photos.widest(shot).path)
            // Sharp enough to be looked at from close by.
            if let s = await Photos.fetch(gem.candidate, width: Photos.widths.last!, ahead: true), let sharp = UIImage(contentsOfFile: s.path) { image = sharp }
        }
    }

    @ViewBuilder private var credit: some View {
        if let credit = Credit(shot) {
            let words = Text([credit.author, credit.licence].compactMap { $0 }.joined(separator: " · ")).kitType(.fine).foregroundStyle(.white).multilineTextAlignment(.leading)
                .shadow(color: .black.opacity(0.6), radius: 3).frame(minHeight: 44).contentShape([.interaction, .accessibility], .rect)
            Group { if let original = credit.original { Link(destination: original) { words } } else { words } }.padding(.horizontal, Kit.margin)
        }
    }
}

/// The photo under the fingers: the phone's own scroll view keeps the spot between them where it is.
private struct ZoomedPhoto: UIViewRepresentable {
    var image: UIImage, name: String
    var pulled: (Double) -> Void
    var close: () -> Void

    func makeUIView(context: Context) -> Sheet { Sheet() }
    func updateUIView(_ v: Sheet, context: Context) {
        v.pulled = pulled; v.close = close; v.picture.accessibilityLabel = name
        if v.picture.image !== image { v.picture.image = image; v.setNeedsLayout() }
    }

    final class Sheet: UIScrollView, UIScrollViewDelegate {
        let picture = UIImageView()
        var pulled: (Double) -> Void = { _ in }, close: () -> Void = {}
        private var laid = CGSize.zero

        init() {
            super.init(frame: .zero)
            delegate = self; minimumZoomScale = 1; maximumZoomScale = 5; alwaysBounceVertical = true
            showsVerticalScrollIndicator = false; showsHorizontalScrollIndicator = false; contentInsetAdjustmentBehavior = .never
            picture.isAccessibilityElement = true; picture.accessibilityTraits = .image; picture.isUserInteractionEnabled = true
            addSubview(picture)
            let twice = UITapGestureRecognizer(target: self, action: #selector(tapped)); twice.numberOfTapsRequired = 2
            addGestureRecognizer(twice)
        }
        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            // Laid out once for a size: the sharper copy of the same photo takes the place of the first one, however near it is.
            guard bounds.size != laid, let s = picture.image?.size, s.width > 0, s.height > 0, bounds.width > 0 else { return }
            laid = bounds.size; zoomScale = 1
            let k = min(bounds.width / s.width, bounds.height / s.height)
            picture.frame = CGRect(x: 0, y: 0, width: s.width * k, height: s.height * k); contentSize = picture.frame.size
            centre(); contentOffset = CGPoint(x: -contentInset.left, y: -contentInset.top)
        }
        private func centre() {
            let x = max(0, (bounds.width - contentSize.width) / 2), y = max(0, (bounds.height - contentSize.height) / 2)
            contentInset = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
        }
        private var whole: Bool { zoomScale < 1.01 }
        private var pull: CGFloat { whole ? max(0, -(contentOffset.y + contentInset.top)) : 0 }

        @objc private func tapped(_ tap: UITapGestureRecognizer) {
            let slow = !UIAccessibility.isReduceMotionEnabled
            guard whole else { return setZoomScale(1, animated: slow) }
            let p = tap.location(in: picture), side = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
            zoom(to: CGRect(x: p.x - side.width / 2, y: p.y - side.height / 2, width: side.width, height: side.height), animated: slow)
        }
        func viewForZooming(in scrollView: UIScrollView) -> UIView? { picture }
        func scrollViewDidZoom(_ scrollView: UIScrollView) { centre() }
        func scrollViewDidScroll(_ scrollView: UIScrollView) { if isDragging || isDecelerating { pulled(pull) } }
        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { pulled(0) }
        func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
            // The scroll view gives way less and less: this is a finger's way of about 130 points, or a quick flick.
            if pull > 64 || pull > 16 && velocity.y < -0.8 { close() }
        }
        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate: Bool) { if !willDecelerate, pull < 1 { pulled(0) } }
    }
}

/// A small sign close to its words.
struct Tight: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { HStack(spacing: Spacing.x4) { configuration.icon; configuration.title } }
}
