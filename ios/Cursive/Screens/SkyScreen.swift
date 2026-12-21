import CoreLocation
import SwiftUI

/// Screen 09, A11 option 2 "Sun path" (docs/gems.md, Rishith 2026-12-20): at the top the place photo when it shows the
/// chosen hour's light (sunrise or sunset, day, night), otherwise the computed sky as a clean vertical gradient; either
/// fades to paper above the time. Then the time large in ink, the verdict, three days with a word for each, the sun-path
/// panel in the day's real sky colours, and the good window. Back and Use this time. No colour wash over a photo.
/// Opens on the best time of the best day; never on a past minute.
struct SkyScreen: View {
    var gem: Gem
    var sky: SkyCall?
    var wish: Wish
    var finder: Finder
    @State private var hours: [SkyHour] = []
    @State private var weather = Weather.loading
    @State private var day = 0
    @State private var minute = 7 * 60
    @State private var chosen = false
    /// Live frames in global points: the place line on the photo or sky, and the time, above which the top fades out.
    @State private var place = CGRect(x: 0, y: 60, width: 300, height: 24)
    @State private var caption = CGRect(x: 0, y: 280, width: 300, height: 64)
    @State private var screen = CGSize(width: 402, height: 874)
    @State private var glass: Frost?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still

    enum Weather { case loading, ready, unavailable }

    /// How long the top takes to fade into paper, ending just above the time.
    static let fade: CGFloat = 80
    #if DEBUG
    private let held = Dump.dragging
    #else
    private let held = false
    #endif

    private var lat: Double { gem.candidate.latitude }
    private var lon: Double { gem.candidate.longitude }
    private var relief: Double? { sky != nil ? gem.candidate.ele : nil }
    /// Three days from today; today only while some of its span is still ahead.
    private var days: [Date] {
        let cal = Calendar.current, today = cal.startOfDay(for: .now)
        let all = (0..<4).map { cal.date(byAdding: .day, value: $0, to: today)! }
        return Array((Self.minuteNow() < span(of: today).upperBound ? all : Array(all.dropFirst())).prefix(3))
    }
    private func date(_ m: Int, _ i: Int) -> Date { Calendar.current.date(byAdding: .minute, value: m, to: days[i])! }
    private var time: Date { date(minute, day) }
    private var moment: SkyMoment { SkyMoment.at(time, lat: lat, lon: lon, hours: weather == .ready ? hours : [], relief: relief) }

    var body: some View {
        let m = moment, top = self.top
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text([gem.name, gem.area].compactMap { $0 }.joined(separator: " · "))
                    .font(Kit.headline).foregroundStyle(top.white ? Color.white : Kit.ink).lineLimit(1)
                    // White on a photo: a soft shadow close around the letters, never a wash over the photo.
                    .shadow(color: .black.opacity(top.white && top.photo ? 0.6 : 0), radius: 8)
                    .shadow(color: .black.opacity(top.white && top.photo ? 0.45 : 0), radius: 2)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place = $0 }
                    .accessibilityIdentifier("skyPlace")
                    .padding(.top, Spacing.x16)
                // The photo or the sky shows here.
                Color.clear.frame(height: max(Spacing.x64, screen.height * 0.2))
                Text(time.formatted(date: .omitted, time: .shortened)).font(Kit.display).tracking(Kit.displayTracking)
                    .foregroundStyle(Kit.ink).lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { caption = $0 }
                    .accessibilityIdentifier("frostCaption")
                Text(verdict(m)).kitType(.text).foregroundStyle(Kit.ink).padding(.top, Spacing.x8)
                dayRow.padding(.top, Spacing.x24)
                SunPath(minute: $minute, span: span(of: days[day]), earliest: earliest(day), elevation: { Sun.altitude(at: date($0, day), lat: lat, lon: lon) },
                        colour: panelColour, snaps: snaps, window: overcastAllDay ? nil : window(day)?.minutes, spoken: "\(time.formatted(date: .omitted, time: .shortened)), \(verdict(m))", held: held)
                    .padding(.top, Spacing.x16)
                Text(windowLine).kitType(.secondary, 500).foregroundStyle(Kit.ink)
                    .frame(maxWidth: .infinity).padding(.top, Spacing.x12)
            }
            .padding(.horizontal, Spacing.margin).padding(.bottom, Spacing.x24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onGeometryChange(for: CGSize.self) { CGSize(width: $0.size.width, height: $0.frame(in: .global).maxY + $0.safeAreaInsets.bottom) } action: { screen = $0 }
        .background { background(top).ignoresSafeArea() }
        .task(id: gem.shot?.file) { glass = await Frost.load(gem.shot)?.glass }
        .toolbar(.hidden, for: .navigationBar)
        .stackedActionBar {
            KitButton(text: "Back", style: .quiet) { dismiss() }
        } main: {
            // No plan for a time too dark to see the view.
            let e = m.sunAltitude
            KitButton(text: e >= -6 ? "Use this time" : minute < 720 ? "Before first light" : "After last light", style: .black, enabled: e >= -6) { chosen = true }
        }
        .onChange(of: day) { _, d in minute = best(in: d) }
        .navigationDestination(isPresented: $chosen) {
            PlanBuilder(gem: gem, sky: sky, wish: wish, finder: finder, moment: time, chance: m.verdict)
        }
        .task { await load() }
    }

    // MARK: The top: the photo when it fits the hour, else the computed sky.

    struct Top { var photo: Bool; var zenith: SIMD3<Double>; var horizon: SIMD3<Double>; var white: Bool; var dim: Double }

    private var top: Top {
        let e = Sun.altitude(at: time, lat: lat, lon: lon), c = cloud(at: minute, day)
        let s = SkyColour.at(lat: lat, lon: lon, date: time, low: c.low, mid: c.mid, high: c.high, rain: c.rain)
        let light = gem.shot.flatMap { $0.source == .terrain ? nil : SkyColour.light(of: $0.colours.map(Self.rgb)) }
        let photo = light == SkyColour.light(elevation: e, cover: SkyColour.cover(low: c.low, mid: c.mid, high: c.high)) && glass != nil
        // The place line: ink or white, with at most 0.15 dimming over a photo (no wash), more over the drawn sky.
        // On the drawn sky, the gradient's own colour at the line's top and bottom rows (sRGB, as the gradient blends).
        let sharp = max(1, caption.minY - Spacing.x8 - Self.fade)
        let drawn = [place.minY, place.maxY].map { y in Frost.luminance(s.zenith + (s.horizon - s.zenith) * Double(min(1, max(0, y / sharp)))) }
        let grounds = photo ? glass!.ground(place.minY...place.maxY, in: CGSize(width: screen.width, height: topHeight)) : drawn
        let pick = OnPhoto.pick(grounds, maxDim: photo ? 0.15 : 0.6)
        return Top(photo: photo, zenith: s.zenith, horizon: s.horizon, white: pick.white, dim: pick.dim)
    }

    /// The photo's frame: from the top of the screen to where it has faded into paper, just above the time.
    private var topHeight: CGFloat { max(1, caption.minY - Spacing.x8) }

    @ViewBuilder private func background(_ t: Top) -> some View {
        let sharp = caption.minY - Spacing.x8 - Self.fade, h = max(1, screen.height)
        ZStack {
            Kit.paper
            if t.photo {
                // The photo fills only the top, so its view (not just its sky) shows above the time.
                PhotoFrostFade(shot: gem.shot, sharp: sharp, fade: Self.fade, ramp: Self.fade)
                    .frame(height: topHeight).frame(maxHeight: .infinity, alignment: .top)
                    .transition(.opacity)
            } else {
                LinearGradient(stops: [.init(color: Self.colour(t.zenith), location: 0), .init(color: Self.colour(t.horizon), location: max(0.01, sharp / h))], startPoint: .top, endPoint: .bottom)
                    .mask(GlassLayers.ease(from: sharp, length: Self.fade, h, rising: false))
                    .transition(.opacity)
            }
            // Only when neither ink nor white reads behind the place line: the least dimming that lets white read.
            Color.black.opacity(t.dim).mask(GlassLayers.ease(from: place.maxY + Spacing.x16, length: Spacing.x64, h, rising: false))
        }
        .animation(still ? nil : .easeOut(duration: 0.25), value: t.photo)
    }

    // MARK: Days, the panel and the window.

    private var dayRow: some View {
        HStack(alignment: .top, spacing: Spacing.x32) {
            ForEach(days.indices, id: \.self) { i in
                Button { day = i } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(days[i].formatted(.dateTime.weekday(.abbreviated))).font(Kit.inter(17, i == day ? 700 : 400))
                        Text(dayWord(i)).font(Kit.inter(13, i == day ? 600 : 400))
                    }
                    .foregroundStyle(i == day ? Kit.accent : Kit.ink)
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(Pressed())
                .accessibilityLabel("\(days[i].formatted(.dateTime.weekday(.wide))), \(dayWord(i))")
                .accessibilityAddTraits(i == day ? .isSelected : [])
            }
        }
    }

    /// The minutes on the panel: 6 am to 6 pm, widened to an hour around civil dawn and dusk when they fall outside.
    private func span(of d: Date) -> ClosedRange<Int> {
        let civil = Sun.crossings(-6, on: d, lat: lat, lon: lon), cal = Calendar.current
        let dawn = civil.rise.map { cal.component(.hour, from: $0) } ?? 6, dusk = civil.set.map { cal.component(.hour, from: $0) + 1 } ?? 18
        return min(6, dawn) * 60...max(18, min(24, dusk)) * 60
    }
    /// The first minute that may be chosen: on today, now rounded up to five minutes.
    private func earliest(_ i: Int) -> Int {
        let s = span(of: days[i])
        guard Calendar.current.isDateInToday(days[i]) else { return s.lowerBound }
        return min(s.upperBound, max(s.lowerBound, (Self.minuteNow() + 4) / 5 * 5))
    }
    private static func minuteNow() -> Int { let c = Calendar.current.dateComponents([.hour, .minute], from: .now); return c.hour! * 60 + c.minute! }

    private var snaps: [Int] {
        [Sun.rise(on: days[day], lat: lat, lon: lon), Sun.set(on: days[day], lat: lat, lon: lon)].compactMap { $0 }.map {
            Int($0.timeIntervalSince(days[day]) / 60)
        }
    }

    /// The forecast cloud at a minute, between the hours on either side.
    private func cloud(at m: Int, _ i: Int) -> (low: Double, mid: Double, high: Double, rain: Double) {
        guard weather == .ready else { return (0, 0, 0, 0) }
        let d = date(m, i), cal = Calendar.current
        let a = hours.last { $0.date <= d }, b = hours.first { $0.date > d }
        guard let a else { return b.map { ($0.low, $0.mid, $0.high, $0.rain) } ?? (0, 0, 0, 0) }
        guard let b, cal.dateComponents([.hour], from: a.date, to: b.date).hour ?? 2 <= 1 else { return (a.low, a.mid, a.high, a.rain) }
        let f = d.timeIntervalSince(a.date) / b.date.timeIntervalSince(a.date)
        func mix(_ x: Double, _ y: Double) -> Double { x + (y - x) * f }
        return (mix(a.low, b.low), mix(a.mid, b.mid), mix(a.high, b.high), mix(a.rain, b.rain))
    }

    private func panelColour(_ m: Int) -> Color {
        let d = date(m, day), c = cloud(at: m, day), e = Sun.altitude(at: d, lat: lat, lon: lon)
        return Self.colour(SkyColour.band(SkyColour.at(lat: lat, lon: lon, date: d, low: c.low, mid: c.mid, high: c.high, rain: c.rain), elevation: e))
    }

    /// The best-rated run of hours on a day, as minutes, cut to daylight (a summit needs light) and to what is ahead.
    private func window(_ i: Int) -> (word: String, minutes: ClosedRange<Int>)? {
        let c = chances(for: i), s = span(of: days[i])
        let shown = c.filter { s.contains($0.key * 60) }
        guard let topRank = shown.values.map(rank).max(), topRank > 0 else { return nil }
        let good = shown.filter { rank($0.value) == topRank }.map(\.key).sorted()
        var runs: [[Int]] = []
        for h in good { if let l = runs.last?.last, l == h - 1 { runs[runs.count - 1].append(h) } else { runs.append([h]) } }
        let around = best(in: i) / 60
        guard let run = runs.first(where: { $0.contains(around) }) ?? runs.first else { return nil }
        let civil = Sun.crossings(-6, on: days[i], lat: lat, lon: lon)
        let light = (civil.rise.map { Int($0.timeIntervalSince(days[i]) / 60) } ?? 0)...(civil.set.map { Int($0.timeIntervalSince(days[i]) / 60) } ?? 1440)
        let lo = max(run.first! * 60, earliest(i), relief != nil ? light.lowerBound : 0), hi = min((run.last! + 1) * 60, s.upperBound, relief != nil ? light.upperBound : 1440)
        guard lo < hi else { return nil }
        return (topRank == 2 ? "Good" : "Fair", lo...hi)
    }

    /// Thick cloud over the summit in every daylight hour of the day.
    private var overcastAllDay: Bool {
        let light = hours.filter { Calendar.current.isDate($0.date, inSameDayAs: days[day]) && $0.daylight }
        return weather == .ready && !light.isEmpty && light.allSatisfy { SkyColour.cover(low: $0.low, mid: $0.mid, high: $0.high) > 0.7 }
    }

    private var windowLine: String {
        guard weather == .ready else { return weather == .loading ? " " : "No forecast for these days" }
        if overcastAllDay { return "Cloud cover all day" }
        guard let w = window(day) else {
            let cal = Calendar.current, d = days[day]
            return "No good window " + (cal.isDateInToday(d) ? "today" : cal.isDateInTomorrow(d) ? "tomorrow" : "on \(d.formatted(.dateTime.weekday(.wide)))")
        }
        let a = date(w.minutes.lowerBound, day), b = date(w.minutes.upperBound, day)
        let sameHalf = (w.minutes.lowerBound < 720) == (w.minutes.upperBound < 720)
        let first = sameHalf ? a.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()) : a.formatted(date: .omitted, time: .shortened)
        let name = w.minutes.contains(minute) ? "\(w.word) window" : "Day’s best window"
        return "\(name) · \(first) – \(b.formatted(date: .omitted, time: .shortened))"
    }

    /// The verdict for the moment, with the reason when the chance is poor (A14).
    private func verdict(_ m: SkyMoment) -> String {
        guard weather == .ready else { return weather == .loading ? "Reading the forecast…" : "No forecast right now" }
        if m.sunAltitude < -6 { return "Too dark to see the view" }
        guard let v = m.verdict, let h = Sky.hour(near: time, in: hours) else { return "No forecast for this hour" }
        let word = v == .good ? "Good" : v == .fair ? "Fair" : "Poor"
        guard relief != nil else { return "\(word) sky" }
        if v != .poor { return "\(word) chance above the clouds" }
        if SkyColour.cover(low: h.low, mid: h.mid, high: h.high) > 0.7 { return "Overcast at the summit" }
        if h.low < 0.3 {
            if abs(m.sunAltitude) < 6 { return minute < 720 ? "Clear skies at sunrise" : "Clear skies at sunset" }
            return window(day) == nil ? "Clear, with no fog below the peak" : "Mostly clear over \(gem.name)"
        }
        return "Poor chance above the clouds"
    }

    private func rank(_ c: SkyCall.Chance) -> Int { c == .good ? 2 : c == .fair ? 1 : 0 }
    private func dayWord(_ i: Int) -> String {
        guard weather == .ready else { return " " }
        return chances(for: i).values.map(rank).max().map { ["Poor", "Fair", "Good"][$0] } ?? "No data"
    }

    func chances(for i: Int) -> [Int: SkyCall.Chance] {
        var out: [Int: SkyCall.Chance] = [:]
        let first = earliest(i) / 60
        for h in hours where Calendar.current.isDate(h.date, inSameDayAs: days[i]) {
            let hour = Calendar.current.component(.hour, from: h.date)
            guard hour >= first else { continue }
            out[hour] = relief.map { Sky.chance(h, relief: $0) } ?? Sky.open(h)
        }
        return out
    }

    /// The best time of a day, in minutes: the best-rated hour nearest sunrise (summits) or the evening golden hour;
    /// sunrise itself when it falls in that hour. Never before `earliest`.
    private func best(in i: Int) -> Int {
        let c = chances(for: i)
        let rise = Sun.rise(on: days[i], lat: lat, lon: lon), golden = Sun.golden(on: days[i], lat: lat, lon: lon).evening?.lowerBound
        let anchor = (relief != nil ? rise : golden) ?? rise
        let a = anchor.map { Calendar.current.dateComponents([.hour, .minute], from: $0) }
        let prefer = a?.hour ?? 7
        let s = span(of: days[i]), shown = c.filter { s.contains($0.key * 60) }
        let topRank = shown.values.map(rank).max() ?? 0
        let candidates = topRank > 0 ? shown.filter { rank($0.value) == topRank }.map(\.key) : [prefer]
        let h = candidates.min { abs($0 - prefer) < abs($1 - prefer) } ?? prefer
        let m = a?.hour == h ? h * 60 + a!.minute! : h * 60
        return min(s.upperBound, max(earliest(i), m))
    }

    private func load() async {
        do { hours = try await Sky.live.hours(at: gem.coordinate); weather = .ready } catch { weather = .unavailable }
        if let h = sky?.hour, let i = days.firstIndex(where: { Calendar.current.isDate($0, inSameDayAs: h) }) {
            day = i; minute = best(in: i)
        } else {
            let ranks = days.indices.map { i in chances(for: i).values.map(rank).max() ?? 0 }
            day = days.indices.max { ranks[$0] < ranks[$1] || (ranks[$0] == ranks[$1] && $0 > $1) } ?? 0
            minute = best(in: day)
        }
        #if DEBUG
        // After the day's onChange has set its best time.
        // A fixed minute is shown on tomorrow, so every hour of the panel can be chosen.
        if let m = Dump.minute { day = min(1, days.count - 1); try? await Task.sleep(for: .milliseconds(300)); minute = min(max(m, earliest(day)), span(of: days[day]).upperBound) }
        if ["builder", "ticket", "invite"].contains(Dump.screen) { chosen = true }
        #endif
    }

    static func colour(_ c: SIMD3<Double>) -> Color { Color(red: c.x, green: c.y, blue: c.z) }
    static func rgb(_ hex: String) -> SIMD3<Double> {
        let v = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        return SIMD3(Double((v >> 16) & 255), Double((v >> 8) & 255), Double(v & 255)) / 255
    }
}
