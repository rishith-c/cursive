import MapKit
import SwiftUI

// What a place's page leaves out: the weather, the walk and the drive, each a page of its own.

/// The weather where the walk is, under the sky of the hour looked at: that hour large, the line of the day under the finger,
/// what to expect, and the days ahead, each as its own small sky.
struct WeatherPage: View {
    var gem: Gem
    var trail: TrailModel
    var verdict: Trail.Verdict?
    /// The hour the place's page speaks of: this one opens on it.
    var about: Date?
    /// The day looked at; nil is the next 24 hours, or the day of `about` when that is further ahead.
    @State private var day: Date?
    @State private var at: Int?
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still

    private var lat: Double { gem.candidate.latitude }
    private var lon: Double { gem.candidate.longitude }
    private var hours: [TrailHour] {
        guard let w = trail.weather else { return [] }
        let next = Array(w.hours.filter { $0.date > Clock.now - 3_600 }.prefix(24))
        guard let d = day ?? about.flatMap({ t in next.contains { $0.date == t } ? nil : t }) else { return next }
        return w.hours.filter { gem.calendar.isDate($0.date, inSameDayAs: d) }
    }
    private var i: Int { min(at ?? hours.firstIndex { $0.date == about } ?? (day == nil ? 0 : 9), max(0, hours.count - 1)) }

    var body: some View {
        let next = hours, h = next.isEmpty ? nil : next[i], look = h?.look(lat: lat, lon: lon) ?? .clear
        ScenePage(tall: 480) { SkyGround(look: look).id(look).transition(.opacity).animation(still ? nil : .easeOut(duration: 0.3), value: look) } signs: { BackSign(); Spacer(minLength: 0) } content: {
            VStack(alignment: .leading, spacing: 0) {
                if let h {
                    now(h)
                    if next.count > 1 { line(next).padding(.top, Spacing.x8) }
                    facts(h).padding(.top, Spacing.x16)
                    if let v = verdict { best(v).padding(.top, Spacing.x16) }
                    days.padding(.top, Spacing.x24)
                } else {
                    PageTitle(tr("Weather")).accessibilityAddTraits(.isHeader)
                    Text(trail.forecast == .waiting ? tr("Checking the forecast…") : tr("No forecast right now")).kitType(.text).padding(.top, Spacing.x8)
                    if trail.forecast == .none { KitButton(text: tr("Try again"), style: .quiet) { Task { await trail.load(gem.coordinate) } } }
                }
                if h != nil, let local = gem.localTime { Text(local).kitType(.fine).foregroundStyle(Kit.muted).padding(.top, Spacing.x16).accessibilityIdentifier("localTime") }
                WeatherMark(named: true).padding(.top, Spacing.x16)
            }
            .foregroundStyle(Kit.ink).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
        }
    }

    private func now(_ h: TrailHour) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: "\(name(h.date)), \(hour(h.date))").font(Kit.font("Manrope", 20, 720, .title3)).tracking(-0.8).accessibilityAddTraits(.isHeader)
            Reading(value: Trail.degrees(h.temp), size: 84)
            Text(Self.words(h)).kitType(.text, 600)
        }
        .contentTransition(.numericText()).animation(still ? nil : .easeOut(duration: 0.15), value: h.date)
    }

    /// The warmth of the day, from the cold end into the warm one, with the hour looked at. The finger moves it.
    private func line(_ next: [TrailHour]) -> some View {
        let low = next.map(\.temp).min()!, span = max(6, next.map(\.temp).max()! - low), last = Double(next.count - 1)
        let y = next.map { ($0.temp - low) / span }
        return VStack(spacing: Spacing.x8) {
            GeometryReader { g in
                let p = y.enumerated().map { CGPoint(x: Double($0) / last * g.size.width, y: g.size.height - 12 - $1 * (g.size.height - 24)) }
                Canvas { ctx, size in
                    var path = Path(); path.move(to: p[0])
                    for k in 1..<p.count { path.addQuadCurve(to: CGPoint(x: (p[k - 1].x + p[k].x) / 2, y: (p[k - 1].y + p[k].y) / 2), control: p[k - 1]) }
                    path.addLine(to: p[p.count - 1])
                    ctx.stroke(path, with: .linearGradient(Gradient(colors: [Color(hex: "#0045A8"), Color(hex: "#3D97FF")]), startPoint: CGPoint(x: 0, y: size.height), endPoint: CGPoint(x: 0, y: 0)), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    let on = CGPoint(x: min(max(p[i].x, 10), size.width - 10), y: p[i].y)
                    ctx.stroke(Path { $0.move(to: CGPoint(x: on.x, y: 0)); $0.addLine(to: CGPoint(x: on.x, y: size.height)) }, with: .color(Kit.ink.opacity(0.35)), style: StrokeStyle(lineWidth: 1.5, dash: [2, 4]))
                    ctx.fill(Path(ellipseIn: CGRect(x: on.x - 10, y: on.y - 10, width: 20, height: 20)), with: .color(Kit.paper))
                    ctx.fill(Path(ellipseIn: CGRect(x: on.x - 7, y: on.y - 7, width: 14, height: 14)), with: .color(Kit.accent))
                }
                .contentShape(.rect)
                .gesture(Sideways(on: { pick(Int(($0.x / g.size.width * last).rounded()), next.count) }))
                .onTapGesture { pick(Int(($0.x / g.size.width * last).rounded()), next.count) }
            }
            .frame(height: 104)
            // Each hour under its own place on the line. Large words: fewer hours, and all of each.
            let marks = Self.marks(next.count, few: type.isAccessibilitySize)
            Under(places: marks.map { Double($0) / last }) { ForEach(marks, id: \.self) { Text(hour(next[$0].date)) } }
                .kitType(.fine).foregroundStyle(Kit.muted).lineLimit(1).dynamicTypeSize(...DynamicTypeSize.accessibility2)
        }
        // Time runs from left to right in every language, for the line, the finger and the hours under it.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore).accessibilityLabel(tr("The day hour by hour")).accessibilityValue("\(hour(next[i].date)), \(Trail.degrees(next[i].temp))")
        .accessibilityAdjustableAction { pick(i + ($0 == .increment ? 1 : -1), next.count) }.accessibilityIdentifier("hours")
    }
    /// The hours named under the line: every quarter of it from the first, and the last where it has room.
    static func marks(_ count: Int, few: Bool) -> [Int] {
        let step = max(1, Int((Double(count) / (few ? 2 : 4)).rounded())), all = Array(stride(from: 0, to: count, by: step)), last = count - 1
        guard let end = all.last, end < last else { return all }
        return Double(last - end) >= Double(step) * 0.6 ? all + [last] : all
    }
    private func pick(_ k: Int, _ count: Int) {
        let new = min(max(0, k), count - 1)
        if new != i { at = new; Haptics.play(.tick) }
    }

    /// Only what is known.
    private func facts(_ h: TrailHour) -> some View {
        VStack(spacing: 0) {
            ValueRow(icon: "thermometer.medium", name: tr("Feels like"), value: Trail.degrees(h.feels)); Hairline()
            ValueRow(icon: "wind", name: tr("Wind"), value: Trail.speed(h.wind), more: h.gust.map { tr("gusts \(Trail.speed($0))") }); Hairline()
            ValueRow(icon: "cloud.rain", name: tr("Rain"), value: tr("\(Int((h.rain * 100).rounded()))%")); Hairline()
            ValueRow(icon: "humidity", name: tr("Humidity"), value: tr("\(Int((h.humidity * 100).rounded()))%"))
            if h.uv > 0 { Hairline(); ValueRow(icon: "sun.max", name: tr("UV"), value: h.uv.formatted()) }
        }
    }

    /// The time to go, with what matters then: rain after it, mud, coming back in the dark.
    private func best(_ v: Trail.Verdict) -> some View {
        HStack(alignment: .top, spacing: Spacing.x12) {
            Image(systemName: v.level == .stop ? "exclamationmark.triangle" : "clock").font(.system(size: 19, weight: .regular)).frame(width: 28, height: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Text(v.title).kitType(.text, 700)
                ForEach([v.line] + v.details.dropFirst(), id: \.self) { Text($0).kitType(.secondary).foregroundStyle(Kit.soft) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(Spacing.x16).background(Kit.track.opacity(0.6), in: .rect(cornerRadius: Kit.radiusSmall, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var days: some View {
        if let weather = trail.weather {
            let list = Trail.days(weather.hours, lasting: trail.hours, now: Clock.now, lat: lat, lon: lon, calendar: gem.calendar).prefix(10)
            PartHead(list.count == 1 ? tr("Next day") : tr("Next \(list.count) days"))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: Spacing.x8) {
                    ForEach(Array(list)) { d in
                        let on = gem.calendar.isDate(hours[i].date, inSameDayAs: d.date), look = Self.hour(of: d, weather)?.look(lat: lat, lon: lon) ?? .cloud
                        Button { day = d.date; at = nil; Haptics.play(.tick) } label: {
                            VStack(spacing: Spacing.x4) {
                                SkyDisc(look: look, size: 44).padding(Spacing.x4).overlay(Circle().strokeBorder(on ? Kit.ink : .clear, lineWidth: 2))
                                Text(BestMornings.weekday(d.date, now: Clock.now, zone: gem.zone)).kitType(.fine, on ? 700 : 500)
                                Text(Trail.degrees(d.high)).kitType(.fine, 700)
                                Text(Trail.degrees(d.low)).kitType(.fine).foregroundStyle(Kit.muted)
                            }
                            .frame(minWidth: 60).contentShape(.rect)
                        }
                        .buttonStyle(Pressed()).accessibilityElement(children: .ignore)
                        .accessibilityLabel([name(d.date), d.window.why ?? d.window.level.word, tr("\(Trail.degrees(d.low)) to \(Trail.degrees(d.high))")].joined(separator: ", "))
                        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("trailDay")
                    }
                }
                .padding(.horizontal, Spacing.x16)
            }
            .padding(.horizontal, -Kit.margin).padding(.top, Spacing.x8)
        }
    }
    /// The middle of a day's best stretch.
    private static func hour(of d: Trail.Day, _ w: TrailWeather) -> TrailHour? {
        let mid = d.window.start + d.window.end.timeIntervalSince(d.window.start) / 2
        return w.hours.last { $0.date <= mid }
    }

    private func hour(_ d: Date) -> String { d.formatted(.dateTime.hour().at(gem.zone)) }
    private func name(_ d: Date) -> String {
        let days = gem.calendar
        return days.isDate(d, inSameDayAs: Clock.now) ? tr("Today") : days.isDate(d, inSameDayAs: Clock.now + 86_400) ? tr("Tomorrow") : Plan.day(d, calendar: days)
    }
    static func words(_ h: TrailHour) -> String { Trail.judge(h).said }
}

/// The walk in from the road: on the real land, turned by hand, and in the numbers someone packs by. The finger on the height
/// line moves the mark on the land.
struct WalkPage: View {
    var gem: Gem
    var hike: Hike
    var verdict: Trail.Verdict?
    var weather: TrailWeather?
    /// The way from where the road ends, with a place for each height.
    private let trace: Trace
    @State private var picked: Int?
    @State private var eye = WorldEye()
    @State private var whole = false
    /// Half way before anybody has looked: a mark at an end would lie under the start or the flag.
    private var at: Int { min(picked ?? hike.heights.count / 2, hike.heights.count - 1) }

    init(gem: Gem, hike: Hike, way: [Point], verdict: Trail.Verdict?, weather: TrailWeather?) {
        self.gem = gem; self.hike = hike; self.verdict = verdict; self.weather = weather
        let line = Measured(way), last = Double(max(1, hike.heights.count - 1))
        trace = Trace(points: hike.heights.indices.map { line.at(line.length * Double($0) / last) }, heights: hike.heights)
    }

    var body: some View {
        ScenePage(tall: 470, words: 392) {
            Melt(from: 0.74, soft: false) { GeometryReader { land(foot: $0.size.height * 0.26) } }
        } signs: {
            BackSign()
            Spacer(minLength: 0)
            if eye.held { WorldSign(eye: eye) }
            WholeSign(open: $whole)
        } content: {
            VStack(alignment: .leading, spacing: 0) { words }.foregroundStyle(Kit.ink).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
        }
        .fullScreenCover(isPresented: $whole) { WholeWorld { land(foot: 0).whole($0, foot: $1) } foot: { WholeWords(name: gem.name, there: there, eye: $0) } }
    }

    private func land(foot: CGFloat) -> World {
        let i = Double(at)
        return World(eye: eye, ahead: trace.points, place: Point(gem.coordinate), you: trace.at(i), going: trace.heading(i), heights: trace.heights,
                     pull: .init(at: { i }, to: { picked = Int($0.rounded()) }, done: {}), kind: .hike, room: CGRect(x: 0.16, y: 0.3, width: 0.68, height: 0.34), foot: foot, words: there)
    }

    @ViewBuilder private var words: some View {
        Text(tr("Walk##the way on foot")).font(Kit.font("Manrope", 20, 720, .title3)).tracking(-0.8).accessibilityAddTraits(.isHeader)
        Reading(value: Say.units.distance(hike.metres), unit: Say.units == .miles ? tr("mi each way") : tr("km each way"), size: 72).accessibilityIdentifier("walkLine")
        Text(effort).kitType(.text, 600).fixedSize(horizontal: false, vertical: true)
        HeightLine(points: points, at: Binding { at } set: { picked = $0 }, words: there, tall: 140).padding(.top, Spacing.x24)
        Text(there).kitType(.secondary, 550).monospacedDigit().foregroundStyle(Kit.muted).padding(.top, Spacing.x8).padding(.bottom, Spacing.x16)
        ForEach(Array(facts.enumerated()), id: \.offset) { i, f in
            if i > 0 { Hairline() }
            ValueRow(icon: f.icon, name: f.name, value: f.value)
        }
    }

    private var effort: String {
        let t = Self.time(hike.seconds)
        return switch hike.effort {
        case .easy: tr("Easy, about \(t) there and back")
        case .moderate: tr("Moderate, about \(t) there and back")
        case .hard: tr("Hard, about \(t) there and back")
        case .veryHard: tr("Very hard, about \(t) there and back")
        }
    }
    private static func word(_ g: Trail.Ground) -> String {
        switch g { case .dry: tr("Dry"); case .damp: tr("Damp"); case .muddy: tr("Muddy"); case .snowy: tr("Snowy"); case .icy: tr("Icy") }
    }

    private var mid: TrailHour? { verdict.flatMap { v in weather?.hours.last { $0.date <= v.window.start + v.window.end.timeIntervalSince(v.window.start) / 2 } } }
    /// Nobody has looked at the ground: it is worked out from two days' rain and cold, and its row says so.
    private var ground: Trail.Ground? { weather.flatMap { verdict.map { Trail.soon($0.window.start, now: Clock.now) } == false ? nil : Trail.ground($0.past, ahead: mid) } }

    private var facts: [(icon: String, name: String, value: String)] {
        let us = Locale.current.measurementSystem == .us
        var f = [("arrow.up.right", tr("Steepest"), tr("\(Int((hike.steepest * 100).rounded()))%")), ("mountain.2", tr("Highest point"), Say.height(hike.top)), ("arrow.up.to.line", tr("Total climb"), Say.height(hike.climb)),
                 ("drop", tr("Water to bring"), us ? tr("\(Int((hike.water(feels: mid?.feels) * 33.814 / 4).rounded()) * 4) oz") : tr("\(hike.water(feels: mid?.feels).formatted()) L")),
                 // The phone does not know anyone's weight, so the row says whose energy it is.
                 ("flame", us ? tr("Energy at 155 lb") : tr("Energy at 70 kg"), tr("\(Int((hike.energy() / 10).rounded()) * 10) kcal"))]
        if let ground { f.append(("leaf", tr("Ground, estimated"), Self.word(ground))) }
        if let v = verdict, let set = Sun.set(on: v.window.start, lat: gem.candidate.latitude, lon: gem.candidate.longitude, calendar: gem.calendar) {
            let left = set.timeIntervalSince(v.window.end)
            f.append(("sun.horizon", tr("Daylight left after"), left > 0 ? Self.time(left) : tr("None")))
        }
        return f.map { (icon: $0.0, name: $0.1, value: $0.2) }
    }

    /// Heights along the way there; a nearly flat walk is drawn nearly flat.
    private var points: [(index: Int, x: Double, y: Double)] {
        let h = hike.heights, low = h.min() ?? 0, span = max(40, (h.max() ?? 0) - low)
        return h.indices.map { ($0, Double($0) / Double(h.count - 1), (h[$0] - low) / span) }
    }
    private var there: String {
        tr("\(Say.distance(hike.metres * Double(at) / Double(hike.heights.count - 1))) in, \(Say.height(hike.heights[at])) high")
    }
    /// To five minutes: "1 hr 20 min".
    static func time(_ s: Double) -> String {
        let m = max(5, Int((s / 300).rounded()) * 5)
        return m < 60 ? tr("\(m) min") : m % 60 == 0 ? tr("\(m / 60) hr") : tr("\(m / 60) hr \(m % 60) min")
    }
}

/// The way there: how long, on the real land, and where to leave the car. Only what Apple Maps has measured.
struct DrivePage: View {
    var gem: Gem
    var legs: Legs?
    var warnings: [TrailWarning]
    var finder: Finder
    @AppStorage(World.named) private var names = false
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var leading = false
    @State private var camera = MapCameraPosition.automatic
    /// The view that has all of the way in it.
    @State private var all: MapCamera?

    var body: some View {
        ScenePage(tall: 470, words: 392) { Melt(from: 0.74, soft: false) { map } } signs: {
            BackSign()
            Spacer(minLength: 0)
            if camera.positionedByUser, let all { RoundSign("arrow.down.left.and.arrow.up.right", tr("Show all of the route")) { withAnimation(still ? nil : .easeInOut(duration: 0.6)) { camera = .camera(all) } } }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                Text(tr("Drive")).font(Kit.font("Manrope", 20, 720, .title3)).tracking(-0.8).accessibilityAddTraits(.isHeader)
                if let s = legs?.driveSeconds { Reading(value: Self.clock(s).0, unit: Self.clock(s).1, size: 72) }
                if !far.isEmpty { Text(far).kitType(.text, 600) }
                WarningLines(all: warnings)
                if let park = legs?.parkingName { ValueRow(icon: "parkingsign", name: tr("Parking"), value: park).padding(.top, Spacing.x16) }
            }
            .foregroundStyle(Kit.ink).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
        }
        .actionBar { EmptyView() } main: { KitButton(text: tr("Directions"), icon: "arrow.triangle.turn.up.right.diamond") { leading = true }.directions($leading, to: gem, finder) }
    }

    /// The length of the drive; "away" is said only of the straight line, as on the place's page.
    private var far: String { legs?.driveMetres.map(Gem.distance) ?? (gem.distance.isEmpty ? "" : tr("\(gem.distance) away")) }

    private struct Frame: Equatable { var way: [Point], size: CGSize }
    private var map: some View {
        let way = (legs?.drive ?? []).points, line = way.map(\.coordinate), place = Point(gem.coordinate)
        return GeometryReader { g in
            Map(position: $camera) {
                if line.count > 1 {
                    MapPolyline(coordinates: line).stroke(.white, style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                    MapPolyline(coordinates: line).stroke(Kit.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                    Annotation("", coordinate: line[0]) { end }
                    // Where the road ends and the walk begins.
                    if way[way.count - 1].distance(to: place) > 120 { Annotation("", coordinate: line[line.count - 1]) { end } }
                }
                Annotation("", coordinate: gem.coordinate) {
                    Image(systemName: "flag.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(Kit.onAccent).frame(width: 32, height: 32)
                        .background(Circle().fill(Kit.accent)).overlay(Circle().strokeBorder(.white, lineWidth: 2))
                }
            }
            .mapStyle(.earth(names)).mapControls {}
            // Apple's name stands above the words, and as much is left free under the clock: the middle stays the middle.
            .safeAreaPadding(.vertical, g.size.height * 0.24)
            .onChange(of: Frame(way: way, size: g.size), initial: true) { _, now in
                guard now.size.height > 0 else { return }
                let view = MapCamera(Gaze.whole(now.way + [place], turn: 0, tilt: 35, aspect: now.size.width / now.size.height, room: CGRect(x: 0.16, y: 0.28, width: 0.68, height: 0.4), nearest: 4_000).camera())
                all = view
                if !camera.positionedByUser { camera = .camera(view) }
            }
        }
        .accessibilityLabel(tr("The way to \(gem.name)"))
    }
    private var end: some View { Circle().fill(Kit.paper).stroke(Kit.ink, lineWidth: 2).frame(width: 18, height: 18).overlay { Circle().fill(Kit.ink).frame(width: 8, height: 8) } }

    /// 53 min, or 1:20 h.
    static func clock(_ seconds: Double) -> (String, String) {
        let m = Int((seconds / 60).rounded(.up))
        return m < 60 ? ("\(m)", tr("min")) : ("\(m / 60):" + String(format: "%02d", m % 60), tr("h"))
    }
    /// The same in one text.
    static func length(_ seconds: Double) -> String {
        let m = Int((seconds / 60).rounded(.up))
        return m < 60 ? tr("\(m) min") : tr("\(clock(seconds).0) h")
    }
}

/// Official warnings, one under the other. An office that gives several is named once, under its last.
struct WarningLines: View {
    var all: [TrailWarning]
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(all.enumerated()), id: \.offset) { i, w in WarningLine(warning: w, named: i + 1 == all.count || all[i + 1].source != w.source) }
        }
    }
}

/// An official warning in its own words, with its office; the whole text is a tap away when there is a link to it.
private struct WarningLine: View {
    var warning: TrailWarning, named: Bool
    var body: some View {
        let words = HStack(spacing: Spacing.x12) {
            Image(systemName: "exclamationmark.triangle").font(.system(size: 19, weight: .regular)).foregroundStyle(Kit.ink).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(warning.title).kitType(.text, 600).foregroundStyle(Kit.ink)
                if named { Text(warning.source).kitType(.secondary).foregroundStyle(Kit.muted) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if warning.link != nil { Image(systemName: "arrow.up.forward").font(Kit.inter(15, 500)).foregroundStyle(Kit.icon).accessibilityHidden(true) }
        }
        .frame(minHeight: named ? 56 : 44).contentShape([.interaction, .accessibility], .rect).accessibilityElement(children: .combine).accessibilityIdentifier("warning")
        if let link = warning.link { Link(destination: link) { words }.buttonStyle(Pressed()) } else { words }
    }
}

/// Words under a line, each with its middle at its own part of the width; the first and the last stay inside.
private struct Under: Layout {
    var places: [Double]
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        return CGSize(width: proposal.width ?? sizes.map(\.width).reduce(0, +), height: sizes.map(\.height).max() ?? 0)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (word, place) in zip(subviews, places) {
            let w = word.sizeThatFits(.unspecified).width
            word.place(at: CGPoint(x: max(b.minX, min(b.maxX - w, b.minX + place * b.width - w / 2)), y: b.minY), proposal: .unspecified)
        }
    }
}
