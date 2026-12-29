import CoreLocation
import SwiftUI

/// Daylight: the land of a place, and the time to be there. Slide along the day and the real sun moves over the real
/// ground; the hour, what the sky will do and the good stretch change with it. Opens on the best time of the best day,
/// never on a past minute, and hands the one chosen back to the page it was opened from.
///
/// Apple's map cannot show an hour: its pictures were taken in the middle of some day, with the shadows of then, and
/// it has no sun to set. So the light is shown on our own land, made from measured heights around the place alone, and the
/// real pictures are a tap away while the sun is up, with a sun that stands where it will be. In the dark there is only our land.
struct SkyScreen: SamePage {
    var gem: Gem
    var sky: SkyCall?
    /// The time it was opened for, when the answer names no hour.
    var at: Date?
    var wish: Wish
    /// Given the time chosen; the page then closes.
    var use: (Date) -> Void
    /// The days and the hours of the place, not the phone's.
    private let cal: Calendar
    @State private var hours: [SkyHour] = []
    @State private var weather = Weather.loading
    @State private var day = 0
    @State private var minute = 7 * 60
    /// The days of the forecast from the first you can be there in time, the last of them the one it was opened for when
    /// that is further ahead; kept up by `tick`.
    @State private var days: [Date]
    private static let ahead = 7
    /// How good each of them is, in a word: judged by `tick`, not again at every step of the sun.
    @State private var words: [String] = []
    @State private var now = Clock.now
    /// The drive and walk, once Apple Maps has answered.
    @State private var legs: Legs?
    /// The person moved the time: it is theirs, no longer the page's best time.
    @State private var own = false
    /// Apple's pictures of the place instead of its light.
    @State private var real = false
    @State private var eye = WorldEye()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still

    nonisolated static func == (a: Self, b: Self) -> Bool { a.gem == b.gem && a.sky == b.sky && a.at == b.at && a.wish == b.wish }

    enum Weather { case loading, ready, unavailable }

    init(gem: Gem, sky: SkyCall? = nil, at: Date? = nil, wish: Wish, use: @escaping (Date) -> Void) {
        let cal = gem.calendar, today = cal.startOfDay(for: Clock.now)
        self.gem = gem; self.sky = sky; self.at = at; self.wish = wish; self.use = use; self.cal = cal
        _days = State(initialValue: (0..<Self.ahead).map { cal.date(byAdding: .day, value: $0, to: today)! })
    }

    #if DEBUG
    private let held = Dump.dragging
    #else
    private let held = false
    #endif

    private var lat: Double { gem.candidate.latitude }
    private var lon: Double { gem.candidate.longitude }
    /// The time it opens on: the one it was opened for, else the answer's own hour.
    private var aim: Date? { at ?? sky?.hour }
    /// The relief the answer judged with, so this screen's verdict is the answer's (audit 1).
    private var relief: Double? { sky.map { $0.relief ?? gem.candidate.ele ?? 0 } }
    private var lead: TimeInterval { PlanMath.lead(legs, metres: gem.candidate.metres) }
    /// The first time you can be there and set up.
    private var first: Date { PlanMath.earliest(now: now, lead: lead) }
    private var next: Date { PlanMath.reachable(now: now, lead: lead, lat: lat, lon: lon, calendar: cal) }
    private var late: Bool { time < first }
    /// Where the page's own time goes when it can no longer be made, and where it opens before the forecast: the best
    /// time that still fits the wish.
    private var fitting: Date { PlanMath.fitting(wish, sky: sky, hours: weather == .ready ? hours : [], lat: lat, lon: lon, now: now, lead: lead, calendar: cal) }
    private func date(_ m: Int, _ i: Int) -> Date { cal.date(byAdding: .minute, value: m, to: days[i])! }
    private var time: Date { date(minute, day) }
    private var moment: SkyMoment { SkyMoment.at(time, lat: lat, lon: lon, hours: weather == .ready ? hours : [], relief: relief) }

    var body: some View {
        let m = moment, clock = Say.time(time, cal.timeZone).replacingOccurrences(of: "\u{202F}", with: " ")
        ScenePage(tall: 470, words: type.isAccessibilitySize ? 260 : 368) {
            // At the largest text the clock stands higher: the land has gone into paper there too.
            Melt(from: type.isAccessibilitySize ? 0.36 : 0.62, soft: false) { land(shown: real && m.sunAltitude > 0, clock) }
        } signs: {
            BackSign()
            Spacer(minLength: 0)
            if m.sunAltitude > 0 { RoundSign(real ? "map.fill" : "map", tr("Map")) { real.toggle(); Haptics.play(.tick) }.accessibilityAddTraits(real ? .isSelected : []).accessibilityIdentifier("realLand") }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .lastTextBaseline, spacing: Spacing.x12) {
                    Text(clock).font(Kit.display).tracking(56 * -0.055).monospacedDigit().foregroundStyle(Kit.ink).lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText()).accessibilityIdentifier("frostCaption")
                    Spacer(minLength: 0)
                    WeatherMark()
                }
                Text(verdict(m)).kitType(.text, 600).foregroundStyle(Kit.ink).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("skyVerdict")
                SunPath(minute: Binding(get: { minute }, set: { minute = $0; own = true }), span: sky(on: day).span, earliest: earliest(day), elevation: { Sun.altitude(at: days[day].addingTimeInterval($0 * 60), lat: lat, lon: lon) },
                        cover: { [covers = covers(day)] in SunPanel.spread(covers, at: $0) }, clock: { reads($0) }, snaps: snaps, window: overcastAllDay ? nil : sky(on: day).window?.minutes, spoken: "\(clock), \(verdict(m))", held: held)
                    .padding(.top, Spacing.x16)
                Text(late && own ? PlanMath.lateLine(time, next: next, legs: legs, now: now, calendar: cal) : windowLine).kitType(.secondary).foregroundStyle(late && own ? Kit.ink : Kit.muted).fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Spacing.x8)
                dayRow.padding(.top, Spacing.x16)
                if let local = gem.localTime { Text(local).kitType(.fine).foregroundStyle(Kit.muted).padding(.top, Spacing.x8).accessibilityIdentifier("localTime") }
            }
            .padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
        }
        .actionBar { EmptyView() } main: {
            // No plan for a time too dark to see the view, nor for one you cannot get there by (audit 6).
            let e = m.sunAltitude
            if late { KitButton(text: tr("Change to \(PlanMath.say(next, now: now, calendar: cal))")) { own = false; go(to: next) } }
            else { KitButton(text: e >= -6 ? tr("Use this time") : minute < 720 ? tr("Before first light") : tr("After last light"), enabled: e >= -6) { use(time); dismiss() } }
        }
        .task { await load() }
        // The page can stay open while the clock runs.
        .task { while !Task.isCancelled { tick(); try? await Task.sleep(for: .seconds(2)) } }
    }

    /// The place under the light of the hour, or as Apple's pictures have it.
    private func land(shown: Bool, _ clock: String) -> some View {
        let place = Point(lat: lat, lon: lon)
        return ZStack {
            DayLand(place: place, light: DayLand.Day(place: place, opens: time, hours: weather == .ready ? hours : [], calendar: cal).light(minute), time: clock).accessibilityHidden(shown)
            if real {
                GeometryReader { g in
                    World(eye: eye, place: place, foot: g.size.height * 0.345, words: clock)
                        .overlay { if !eye.failed { SunMark(from: Sun.position(at: time, lat: lat, lon: lon).azimuth, eye: eye) } }
                        // After the map has looked for itself: from further away, and towards the sun.
                        .onGeometryChange(for: CGSize.self) { $0.size } action: { size in Task { look(size) } }
                }
                .opacity(shown ? 1 : 0).allowsHitTesting(shown).accessibilityHidden(!shown).transition(.opacity)
            }
        }
        .animation(still ? nil : .easeInOut(duration: 0.3), value: shown)
    }
    private func look(_ size: CGSize) {
        guard size.height > 0 else { return }
        eye.look(Gaze.whole([Point(lat: lat, lon: lon)], turn: Sun.position(at: time, lat: lat, lon: lon).azimuth, tilt: 60, aspect: size.width / size.height,
                            room: CGRect(x: 0.3, y: 0.34, width: 0.4, height: 0.2), nearest: 2_600))
    }

    /// Keeps the clock, the days and the time in step: a best time that can no longer be made moves forward by itself; a
    /// time the person chose stays, and the page says it cannot be made.
    private func tick() {
        let old = time
        let minuteNow = Date(timeIntervalSinceReferenceDate: (Clock.now.timeIntervalSinceReferenceDate / 60).rounded(.up) * 60)
        if now != minuteNow { now = minuteNow }
        // A day counts while you can be there before its last light, and as far as the forecast goes.
        let end = weather == .ready ? hours.last?.date ?? .distantFuture : .distantFuture
        var fresh = (0...Self.ahead).map { cal.date(byAdding: .day, value: $0, to: cal.startOfDay(for: now))! }
            .filter { $0 + 12 * 3_600 < end && first < SkyDay.civil(on: $0, lat: lat, lon: lon, calendar: cal).set ?? cal.date(byAdding: .day, value: 1, to: $0)! }
        let far = aim.map { cal.startOfDay(for: $0) }.flatMap { a in fresh.prefix(Self.ahead).allSatisfy { $0 < a } ? a : nil }, mine = cal.startOfDay(for: old)
        if own, mine != far, !fresh.contains(mine) { fresh.insert(mine, at: 0) }
        if fresh.isEmpty { return }
        fresh = Array(fresh.prefix(far == nil ? Self.ahead : Self.ahead - 1)) + [far].compactMap { $0 }
        if days != fresh { days = fresh; day = min(day, days.count - 1); go(to: old) }
        if late, !own { go(to: fitting) }
        let said = weather == .ready ? days.indices.map { sky(on: $0).chances.values.max().map(\.name) ?? tr("No data") } : []
        if words != said { words = said }
    }

    /// Shows a time, on the first day when its own day is no longer offered.
    private func go(to t: Date) {
        guard let i = days.firstIndex(where: { cal.isDate($0, inSameDayAs: t) }) else { day = 0; minute = sky(on: 0).best; return }
        day = i; minute = sky(on: i).minute(t)
    }

    // MARK: Days, the panel and the window.

    /// The days side by side, from edge to edge; the one shown is kept in sight. A word never breaks.
    private var dayRow: some View {
        ScrollViewReader { row in
            ScrollView(.horizontal, showsIndicators: false) { HStack(alignment: .top, spacing: Spacing.x24) { dayButtons }.padding(.horizontal, Kit.margin) }
                .onChange(of: day, initial: true) { old, new in withAnimation(still || old == new ? nil : .easeInOut(duration: 0.25)) { row.scrollTo(new, anchor: old == new ? nil : .center) } }
        }
        .padding(.horizontal, -Kit.margin)
    }

    @ViewBuilder private var dayButtons: some View {
        ForEach(days.indices, id: \.self) { i in
            Button { own = true; if day != i { day = i; minute = sky(on: i).best } } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(BestMornings.weekday(days[i], now: now, zone: cal.timeZone)).font(Kit.inter(17, i == day ? 700 : 400))
                    Text(dayWord(i)).font(Kit.inter(13, i == day ? 600 : 400))
                }
                .foregroundStyle(Kit.ink).fixedSize()
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(Pressed())
            .accessibilityLabel("\(Plan.day(days[i], calendar: cal)), \(dayWord(i))")
            .accessibilityAddTraits(i == day ? .isSelected : []).accessibilityIdentifier("lightDay")
        }
    }

    /// A day of this place's forecast, judged by the one rule (Engine/SkyDay.swift).
    private func sky(on i: Int) -> SkyDay { SkyDay(start: days[i], lat: lat, lon: lon, relief: relief, hours: hours, first: first, calendar: cal) }
    private func earliest(_ i: Int) -> Int { sky(on: i).earliest }
    /// The minute of the day shown at which its clock reads an hour.
    private func reads(_ h: Int) -> Int? {
        let from = days[day], t = h == 24 ? cal.date(byAdding: .day, value: 1, to: from) : cal.date(bySettingHour: h, minute: 0, second: 0, of: from)
        return t.map { Int($0.timeIntervalSince(from) / 60) }
    }

    private var snaps: [Int] {
        [Sun.rise(on: days[day], lat: lat, lon: lon, calendar: cal), Sun.set(on: days[day], lat: lat, lon: lon, calendar: cal)].compactMap { $0 }.map {
            Int($0.timeIntervalSince(days[day]) / 60)
        }
    }

    /// The cover of each forecast hour of a day and the four hours either side, by minute of the day.
    private func covers(_ i: Int) -> [(minute: Double, cover: Double)] {
        guard weather == .ready else { return [] }
        return hours.map { ($0.date.timeIntervalSince(days[i]) / 60, $0.cover) }.filter { (-240...1680).contains($0.0) }
    }

    /// Thick cloud over the summit in every daylight hour of the day.
    private var overcastAllDay: Bool {
        let light = hours.filter { cal.isDate($0.date, inSameDayAs: days[day]) && $0.daylight }
        return weather == .ready && !light.isEmpty && light.allSatisfy { $0.cover > SkyColour.overcast }
    }

    private var windowLine: String {
        guard weather == .ready else { return weather == .loading ? " " : tr("No forecast for these days") }
        if overcastAllDay { return tr("Cloud cover all day") }
        guard let w = sky(on: day).window else {
            let d = days[day]
            return cal.isDateInToday(d) ? tr("No good window today") : cal.isDateInTomorrow(d) ? tr("No good window tomorrow") : tr("No good window on \(Plan.day(d, calendar: cal))")
        }
        let a = date(w.minutes.lowerBound, day), b = date(w.minutes.upperBound, day)
        // Only English is sure to write AM and PM after the time, where one can serve both.
        let sameHalf = Tongue.code.hasPrefix("en") && (w.minutes.lowerBound < 720) == (w.minutes.upperBound < 720)
        let first = sameHalf ? a.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute().at(cal.timeZone)) : Say.time(a, cal.timeZone)
        let name = w.minutes.contains(minute) ? (w.chance == .good ? tr("Good window") : tr("Fair window")) : tr("Day’s best window")
        return "\(name) · \(first) – \(Say.time(b, cal.timeZone))"
    }

    /// The verdict for the moment, with the reason when the chance is poor (A14).
    private func verdict(_ m: SkyMoment) -> String {
        guard weather == .ready else { return weather == .loading ? tr("Reading the forecast…") : tr("No forecast right now") }
        if m.sunAltitude < -6 { return tr("Too dark to see the view") }
        guard let v = m.verdict, let h = Sky.hour(near: time, in: hours) else { return tr("No forecast for this hour") }
        guard relief != nil else { return Sky.openVerdict(v, h, sunAltitude: m.sunAltitude, morning: minute < 720, place: gem.name) }
        return Sky.summitVerdict(v, h, sunAltitude: m.sunAltitude, morning: minute < 720, window: sky(on: day).window != nil, place: gem.name)
    }

    private func dayWord(_ i: Int) -> String { words.indices.contains(i) ? words[i] : " " }

    private func load() async {
        // Coming back from the plan keeps the time.
        guard weather != .ready else { return }
        Task { if legs == nil, let here = await Here.now() { legs = await Planner.travel(to: gem, from: here); tick() } }
        tick()
        // Before the forecast: its own morning or the wish's time, so a tap now still plans for it.
        if !own { go(to: aim.flatMap { $0 > first ? $0 : nil } ?? fitting) }
        do { hours = try await Sky.live.hours(at: gem.coordinate, reaching: aim); weather = .ready; tick() } catch { weather = .unavailable }
        // Moved by the person while the forecast was on its way: it stays theirs.
        if own { return }
        if let h = aim, let i = days.firstIndex(where: { cal.isDate($0, inSameDayAs: h) }) {
            // Open on that very hour, so what was said of it is what is shown here.
            day = i; minute = min(sky(on: i).span.upperBound, max(earliest(i), sky(on: i).minute(h)))
        } else {
            let ranks = days.indices.map { i in sky(on: i).chances.values.max()?.rank ?? -1 }
            day = days.indices.max { ranks[$0] < ranks[$1] || (ranks[$0] == ranks[$1] && $0 > $1) } ?? 0
            minute = sky(on: day).best
        }
        #if DEBUG
        // A fixed minute is shown on tomorrow, so every hour of the panel can be chosen.
        if let m = Dump.minute { day = min(1, days.count - 1); minute = min(max(m, earliest(day)), sky(on: day).span.upperBound) }
        #endif
    }

    static func colour(_ c: SIMD3<Double>) -> Color { Color(red: c.x, green: c.y, blue: c.z) }
    static func rgb(_ hex: String) -> SIMD3<Double> {
        let v = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        return SIMD3(Double((v >> 16) & 255), Double((v >> 8) & 255), Double(v & 255)) / 255
    }
}

/// Where the sun stands, seen from the middle of the land: it goes round as the land is turned and as the hour moves.
private struct SunMark: View {
    /// Degrees clockwise from north.
    var from: Double
    var eye: WorldEye
    var body: some View {
        GeometryReader { g in
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !eye.moves)) { _ in
                let now = eye.gaze, a = (from - now.turn) * .pi / 180, r = g.size.width * 0.36
                Image(systemName: "sun.max.fill").font(.system(size: 17, weight: .medium)).foregroundStyle(Kit.ink).frame(width: 32, height: 32).background(Circle().fill(Kit.paper))
                    .position(x: g.size.width / 2 + sin(a) * r, y: g.size.height * 0.44 - cos(a) * r * max(0.3, cos(now.tilt * .pi / 180)))
            }
        }
        .environment(\.layoutDirection, .leftToRight).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The app's own sky photos (Unsplash License, docs/media.md), cropped to sky and cloud so they stand for any place.
enum SkyPhotos {
    private static func shot(_ name: String, _ author: String, _ id: String) -> Shot {
        Shot(file: "sky-\(name).jpg", source: .bundled, credit: "Photo: \(author), Unsplash", page: URL(string: "https://unsplash.com/photos/\(id)"), colours: [], quality: 1)
    }
    /// The sun rising over a sea of fog: only with a good above-the-clouds verdict.
    static let aboveCloud = shot("fog", "Cedric Letsch", "mkL577yq8h4")
    /// A clear orange sunset sky.
    static let sunset = shot("sun", "Ronan Furuta", "n0PX6aAPDNs")
    static let overcast = shot("walk", "Kevin Wolf", "x-2VGzBYL74")
    static let night = shot("mist", "Karthik Sreenivas", "yClh_CmtLNg")
    static let all = [aboveCloud, sunset, overcast, night]
    /// The same photo's whole frame, for the look at the weekend page (Dump.weekend).
    static let message = shot("message", "Karthik Sreenivas", "yClh_CmtLNg")
}
