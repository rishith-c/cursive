import CoreLocation
import SwiftUI

/// Screen 09, A11 option 2 "Sun path" (docs/gems.md, Rishith 2026-12-20): at the top the place photo when it shows the
/// chosen hour's light (sunrise or sunset, day, night), else one of the app's own sky photos when it shows the hour's
/// sky (above the clouds at a good sunrise, a clear sunset, overcast, night), else the computed sky as a clean vertical
/// gradient; each fades to paper above the time. Then the time large in ink, the verdict, three days with a word for each, the sun-path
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
    /// The minute to open a day on, when the answer's hour picks the day (else the day's best time).
    @State private var opening: Int?
    @State private var chosen = false
    /// Three days from the first you can be there in time; kept up by `tick`.
    @State private var days = (0..<3).map { Calendar.current.date(byAdding: .day, value: $0, to: Calendar.current.startOfDay(for: Clock.now))! }
    @State private var now = Clock.now
    /// The drive and walk, once Apple Maps has answered.
    @State private var legs: Legs?
    /// The person moved the time: it is theirs, no longer the page's best time.
    @State private var own = false
    /// Live frames in global points: the place line on the photo or sky, and the time, above which the top fades out.
    @State private var place = CGRect(x: 0, y: 60, width: 300, height: 24)
    @State private var caption = CGRect(x: 0, y: 280, width: 300, height: 64)
    @State private var screen = CGSize(width: 402, height: 874)
    /// Where the scroll view ends (above the bar: the bar is a safe-area inset), and the height of everything from the time down.
    @State private var visibleBottom: CGFloat = 760
    @State private var lower: CGFloat = 420
    /// The blurred copies of the place photo and the sky photos, by file, once loaded.
    @State private var frosts: [String: Frost] = [:]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type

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
    /// The relief the answer judged with, so this screen's verdict is the answer's (audit 1).
    private var relief: Double? { sky.map { $0.relief ?? gem.candidate.ele ?? 0 } }
    private var lead: TimeInterval { PlanMath.lead(legs, metres: gem.candidate.metres) }
    /// The first time you can be there and set up.
    private var first: Date { PlanMath.earliest(now: now, lead: lead) }
    private var next: Date { PlanMath.reachable(now: now, lead: lead, lat: lat, lon: lon) }
    private var late: Bool { time < first }
    private func date(_ m: Int, _ i: Int) -> Date { Calendar.current.date(byAdding: .minute, value: m, to: days[i])! }
    private var time: Date { date(minute, day) }
    private var moment: SkyMoment { SkyMoment.at(time, lat: lat, lon: lon, hours: weather == .ready ? hours : [], relief: relief) }

    var body: some View {
        let m = moment, top = self.top
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text([gem.name, gem.area].compactMap { $0 }.joined(separator: " · "))
                    .font(Kit.inter(17, 570)).foregroundStyle(top.white ? Color.white : Kit.ink).lineLimit(type.isAccessibilitySize ? nil : 2).fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place = $0 }
                    .accessibilityIdentifier("skyPlace")
                    .padding(.top, Spacing.x16)
                // The photo or the sky shows here, as on the sheet: the time starts at 36% of the screen, or higher where
                // that would push the window line under the bar (the free space goes to the top, not above Back).
                // Never less than the fade and 24 pt, so the top fades into paper below the place line's last line.
                Color.clear.frame(height: max(Self.fade + Spacing.x24, min(screen.height * 0.36 - place.maxY, visibleBottom - place.maxY - lower)))
                VStack(alignment: .leading, spacing: 0) {
                    Text(time.formatted(date: .omitted, time: .shortened).replacingOccurrences(of: "\u{202F}", with: " ")).font(Kit.display).tracking(56 * -0.055).monospacedDigit()
                        .foregroundStyle(Kit.ink).lineLimit(1).minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { caption = $0 }
                        .accessibilityIdentifier("frostCaption")
                    Text(verdict(m)).kitType(.text, 480).foregroundStyle(Kit.ink).padding(.top, Spacing.x8)
                    dayRow.padding(.top, Spacing.x24)
                    SunPath(minute: Binding(get: { minute }, set: { minute = $0; own = true }), span: span(of: days[day]), earliest: earliest(day), elevation: { Sun.altitude(at: days[day].addingTimeInterval($0 * 60), lat: lat, lon: lon) },
                            cover: { [covers = covers(day)] in SunPanel.spread(covers, at: $0) }, snaps: snaps, window: overcastAllDay ? nil : window(day)?.minutes, spoken: "\(time.formatted(date: .omitted, time: .shortened)), \(verdict(m))", held: held)
                        .padding(.top, Spacing.x16)
                    Text(late && own ? PlanMath.lateLine(time, next: next, legs: legs, now: now) : windowLine).kitType(.secondary, 550).foregroundStyle(Kit.ink)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity).padding(.top, Spacing.x12)
                    // The photo's credit while one shows; its line is kept so the top does not jump.
                    Text(top.shot?.shortCredit ?? " ").kitType(.fine).foregroundStyle(Kit.muted).frame(maxWidth: .infinity).padding(.top, Spacing.x8)
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { lower = $0 }
            }
            .padding(.horizontal, Spacing.margin).padding(.bottom, Spacing.x24)
            .fadesUnderBar()
        }
        .scrollBounceBehavior(.basedOnSize)
        .onGeometryChange(for: CGSize.self) { CGSize(width: $0.size.width, height: $0.frame(in: .global).maxY + $0.safeAreaInsets.bottom) } action: { screen = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { visibleBottom = $0 }
        .background { background(top).ignoresSafeArea() }
        .task(id: gem.shot?.file) {
            for s in [gem.shot].compactMap({ $0 }) + SkyPhotos.all where frosts[s.file] == nil { frosts[s.file] = await Frost.load(s)?.glass }
        }
        .toolbar(.hidden, for: .navigationBar)
        .stackedActionBar(fade: Spacing.x32) {
            KitButton(text: "Back", style: .quiet) { dismiss() }
        } main: {
            // No plan for a time too dark to see the view, nor for one you cannot get there by (audit 6).
            let e = m.sunAltitude
            if late { KitButton(text: "Change to \(PlanMath.say(next, now: now))") { own = false; go(to: next) } }
            else { KitButton(text: e >= -6 ? "Use this time" : minute < 720 ? "Before first light" : "After last light", enabled: e >= -6) { chosen = true } }
        }
        .onChange(of: day) { _, d in minute = opening ?? best(in: d); opening = nil }
        .navigationDestination(isPresented: $chosen) {
            PlanBuilder(gem: gem, sky: sky, wish: wish, finder: finder, moment: time, chance: m.verdict, chose: own, legs: legs, hours: hours)
        }
        .task { await load() }
        // The page can stay open while the clock runs.
        .task { while !Task.isCancelled { tick(); try? await Task.sleep(for: .seconds(2)) } }
    }

    /// Keeps the clock, the days and the time in step: a best time that can no longer be made moves forward by itself; a
    /// time the person chose stays, and the page says it cannot be made.
    private func tick() {
        let cal = Calendar.current, old = time
        let minuteNow = Date(timeIntervalSinceReferenceDate: (Clock.now.timeIntervalSinceReferenceDate / 60).rounded(.up) * 60)
        if now != minuteNow { now = minuteNow }
        // A day counts while you can be there before its last light.
        var fresh = (0..<4).map { cal.date(byAdding: .day, value: $0, to: cal.startOfDay(for: now))! }
            .filter { first < Sun.crossings(-6, on: $0, lat: lat, lon: lon).set ?? cal.date(byAdding: .day, value: 1, to: $0)! }
        if own, !fresh.contains(cal.startOfDay(for: old)) { fresh.insert(cal.startOfDay(for: old), at: 0) }
        if fresh.isEmpty { return }
        if days != Array(fresh.prefix(3)) { days = Array(fresh.prefix(3)); day = min(day, days.count - 1); go(to: old) }
        if late, !own { opening = nil; if day == 0 { minute = best(in: 0) } else { day = 0 } }
    }

    /// Shows a time, on the first day when its own day is no longer offered.
    private func go(to t: Date) {
        let c = Calendar.current.dateComponents([.hour, .minute], from: t), m = c.hour! * 60 + c.minute!
        guard let i = days.firstIndex(where: { Calendar.current.isDate($0, inSameDayAs: t) }) else { day = 0; minute = best(in: 0); return }
        if day != i { opening = m; day = i }
        minute = m
    }

    // MARK: The top: the place photo when it fits the hour, else a sky photo that fits, else the computed sky.

    struct Top {
        /// The photo shown, if any, and whether it starts below the place line (its top is not plain sky).
        var shot: Shot?; var below = false
        var zenith: SIMD3<Double>; var horizon: SIMD3<Double>; var white: Bool; var dim: Double
        /// White over a photo under ink, at most `photoCap`.
        var lift = 0.0
    }

    /// Type on the top aims for 7:1 and never goes under 4.5:1 (the sheet's place line sits on sky); chosen at 7.5 and
    /// 5, since a row's mean hides its darker and brighter parts.
    static let placeTarget = 7.5, placeFloor = 5.0
    /// The most a photo is lightened (under ink) or dimmed (under white) for the place line.
    static let photoCap = 0.10
    /// Mean luminance step between neighbouring pixels above which rows are not plain sky.
    static let busy = 0.02

    private var top: Top {
        let e = Sun.altitude(at: time, lat: lat, lon: lon), c = cloud(at: Double(minute), day)
        let s = SkyColour.at(lat: lat, lon: lon, date: time, low: c.low, mid: c.mid, high: c.high, rain: c.rain)
        // The photo goes by the hour the sentence speaks of; only the drawn sky blends between hours.
        let hour = weather == .ready ? Sky.hour(near: time, in: hours) : nil
        let now = hour.map { Sky.light($0, elevation: e, summit: relief != nil) } ?? SkyColour.light(elevation: e)
        let own = gem.shot.flatMap { $0.source == .terrain ? nil : SkyColour.light(of: $0.colours.map(Self.rgb)) }
        let chance = weather == .ready ? moment.verdict : nil
        let shot: Shot? = if own == now, let g = gem.shot { g } else {
            switch now {
            case .golden where chance == .good && relief != nil: SkyPhotos.aboveCloud
            // A ridge is wrong behind a sea horizon.
            case .golden where minute >= 720 && hour.map { $0.low < 0.3 && $0.cover < 0.3 } ?? true && !seaHorizon: SkyPhotos.sunset
            case .overcast: SkyPhotos.overcast
            case .night: SkyPhotos.night
            default: nil
            }
        }
        // On a photo (its top edge at the top of the screen), on plain sky: ink or white at 7:1, lightened or dimmed by
        // at most 0.10 to get there, and never under 4.5:1.
        let size = CGSize(width: screen.width, height: topHeight)
        // Plain sky over the top fifth; the type judged against the darkest and the lightest of the photo behind the
        // whole place line (both lines at the largest text, and any land under the second).
        if let shot, let f = frosts[shot.file], f.busy(0...topHeight * 0.22, in: size, anchorTop: true) <= Self.busy,
           let fit = OnPhoto.fit(f.extremes(place, in: size, anchorTop: true), cap: Self.photoCap, target: Self.placeTarget, floor: Self.placeFloor) {
            return Top(shot: shot, zenith: s.zenith, horizon: s.horizon, white: fit.white, dim: fit.white ? fit.amount : 0, lift: fit.white ? 0 : fit.amount)
        }
        // On the computed sky (alone, or above a photo that starts below the place line): ink where the sky is light
        // enough or can be made so by lightening it; white on a dark sky.
        var z = s.zenith, h = s.horizon
        let sharp = max(1, caption.minY - Spacing.x8 - Self.fade)
        func grounds() -> [Double] { [place.minY, place.maxY].map { y in Frost.luminance(z + (h - z) * Double(min(1, max(0, y / sharp)))) } }
        var pick = OnPhoto.pick(grounds(), maxDim: 0.6, target: Self.placeTarget)
        if pick.dim > 0, (grounds().max() ?? 0) > 0.1 {
            var lz = OKLab.from(z), lh = OKLab.from(h)
            while !OnPhoto.reaches(grounds(), white: false, target: Self.placeTarget), lz.x < 1 {
                lz.x += 0.01; lh.x = max(lh.x, lz.x); z = OKLab.to(lz); h = OKLab.to(lh)
            }
            pick = OnPhoto.Choice(white: false, dim: 0)
        }
        let below = shot != nil && frosts[shot!.file] != nil
        return Top(shot: below ? shot : nil, below: below, zenith: z, horizon: h, white: pick.white, dim: pick.dim)
    }

    /// A beach or a lighthouse looks out over the sea: no ridge photo at its sunset.
    private var seaHorizon: Bool { gem.kind == .beach || gem.name.localizedCaseInsensitiveContains("lighthouse") }

    /// The photo's frame: from the top of the screen to where it has faded into paper, just above the time.
    private var topHeight: CGFloat { max(1, caption.minY - Spacing.x8) }

    @ViewBuilder private func background(_ t: Top) -> some View {
        let sharp = caption.minY - Spacing.x8 - Self.fade, h = max(1, screen.height)
        // A photo below the place line starts here, fading in from the sky over 24 pt.
        let start = t.below ? place.maxY + Spacing.x16 : 0
        ZStack(alignment: .top) {
            Kit.paper
            if t.shot == nil || t.below {
                let ramp = SkyColour.ramp(t.zenith, t.horizon), end = max(0.01, sharp / h)
                LinearGradient(stops: ramp.indices.map { .init(color: Self.colour(ramp[$0]), location: end * Double($0) / Double(ramp.count - 1)) }, startPoint: .top, endPoint: .bottom)
                    .mask(GlassLayers.ease(from: sharp, length: Self.fade, h, rising: false))
                    .transition(.opacity)
            }
            if let shot = t.shot {
                // The photo fills only the top, its top edge first, so its sky (not its middle) sits under the status bar.
                PhotoFrostFade(shot: shot, sharp: sharp - start, fade: Self.fade, ramp: Self.fade, anchorTop: true)
                    .frame(height: max(1, topHeight - start))
                    .mask(GlassLayers.ease(from: 0, length: t.below ? Spacing.x24 : 0.01, max(1, topHeight - start), rising: true))
                    .padding(.top, start)
                    .id(shot.file)
                    .transition(.opacity)
            }
            // Behind the place line only: the least dimming (under white) or lightening (under ink) that lets it read;
            // on a photo at most 0.10.
            Color.black.opacity(t.dim).mask(GlassLayers.ease(from: place.maxY + Spacing.x16, length: Spacing.x64, h, rising: false))
            Color.white.opacity(t.lift).mask(GlassLayers.ease(from: place.maxY + Spacing.x16, length: Spacing.x64, h, rising: false))
        }
        .animation(still ? nil : .easeOut(duration: 0.25), value: t.shot?.file)
    }

    // MARK: Days, the panel and the window.

    /// The three days side by side, closer at large text, stacked at the largest; a word never breaks.
    private var dayRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Spacing.x32) { dayButtons }
            HStack(alignment: .top, spacing: Spacing.x16) { dayButtons }
            VStack(alignment: .leading, spacing: 0) { dayButtons }
        }
    }

    @ViewBuilder private var dayButtons: some View {
        ForEach(days.indices, id: \.self) { i in
            Button { own = false; day = i } label: {
                VStack(alignment: .leading, spacing: 0) {
                    Text(days[i].formatted(.dateTime.weekday(.abbreviated))).font(Kit.inter(17, i == day ? 700 : 400))
                    Text(dayWord(i)).font(Kit.inter(13, i == day ? 600 : 400))
                }
                .foregroundStyle(Kit.ink).fixedSize()
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(Pressed())
            .accessibilityLabel("\(days[i].formatted(.dateTime.weekday(.wide))), \(dayWord(i))")
            .accessibilityAddTraits(i == day ? .isSelected : [])
        }
    }

    /// The minutes on the panel: from an hour before civil dawn to an hour after civil dusk.
    private func span(of d: Date) -> ClosedRange<Int> {
        let civil = Sun.crossings(-6, on: d, lat: lat, lon: lon)
        let dawn = civil.rise.map { Int($0.timeIntervalSince(d) / 60) - 60 } ?? 360, dusk = civil.set.map { Int($0.timeIntervalSince(d) / 60) + 60 } ?? 1080
        return max(0, dawn)...min(1440, max(dusk, dawn + 1))
    }
    /// The first minute that may be chosen: the first you can be there and set up, on the day that falls on.
    private func earliest(_ i: Int) -> Int {
        let s = span(of: days[i]), f = first
        guard f > days[i] else { return s.lowerBound }
        guard Calendar.current.isDate(f, inSameDayAs: days[i]) else { return s.upperBound }
        let c = Calendar.current.dateComponents([.hour, .minute], from: f)
        return min(s.upperBound, max(s.lowerBound, c.hour! * 60 + c.minute!))
    }

    private var snaps: [Int] {
        [Sun.rise(on: days[day], lat: lat, lon: lon), Sun.set(on: days[day], lat: lat, lon: lon)].compactMap { $0 }.map {
            Int($0.timeIntervalSince(days[day]) / 60)
        }
    }

    /// The forecast cloud at a minute, between the hours on either side.
    private func cloud(at m: Double, _ i: Int) -> (low: Double, mid: Double, high: Double, rain: Double) {
        guard weather == .ready else { return (0, 0, 0, 0) }
        let d = days[i].addingTimeInterval(m * 60), cal = Calendar.current
        let a = hours.last { $0.date <= d }, b = hours.first { $0.date > d }
        guard let a else { return b.map { ($0.low, $0.mid, $0.high, $0.rain) } ?? (0, 0, 0, 0) }
        guard let b, cal.dateComponents([.hour], from: a.date, to: b.date).hour ?? 2 <= 1 else { return (a.low, a.mid, a.high, a.rain) }
        let f = d.timeIntervalSince(a.date) / b.date.timeIntervalSince(a.date)
        func mix(_ x: Double, _ y: Double) -> Double { x + (y - x) * f }
        return (mix(a.low, b.low), mix(a.mid, b.mid), mix(a.high, b.high), mix(a.rain, b.rain))
    }

    /// The cover of each forecast hour of a day and the four hours either side, by minute of the day.
    private func covers(_ i: Int) -> [(minute: Double, cover: Double)] {
        guard weather == .ready else { return [] }
        return hours.map { ($0.date.timeIntervalSince(days[i]) / 60, $0.cover) }.filter { (-240...1680).contains($0.0) }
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
        // Every kind needs light to see by: a window never runs into the dark.
        let lo = max(run.first! * 60, earliest(i), light.lowerBound), hi = min((run.last! + 1) * 60, s.upperBound, light.upperBound)
        guard lo < hi else { return nil }
        return (topRank == 2 ? "Good" : "Fair", lo...hi)
    }

    /// Thick cloud over the summit in every daylight hour of the day.
    private var overcastAllDay: Bool {
        let light = hours.filter { Calendar.current.isDate($0.date, inSameDayAs: days[day]) && $0.daylight }
        return weather == .ready && !light.isEmpty && light.allSatisfy { $0.cover > SkyColour.overcast }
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
        guard relief != nil else { return Self.openVerdict(v, h, sunAltitude: m.sunAltitude, morning: minute < 720, place: gem.name) }
        return Self.summitVerdict(v, h, sunAltitude: m.sunAltitude, morning: minute < 720, window: window(day) != nil, place: gem.name)
    }

    /// A summit's: the chance of standing above the clouds, and why when it is poor. `window`: the day has a good one.
    static func summitVerdict(_ v: SkyCall.Chance, _ h: SkyHour, sunAltitude: Double, morning: Bool, window: Bool, place: String) -> String {
        if v != .poor { return "\(v == .good ? "Good" : "Fair") chance above the clouds" }
        if h.cover > SkyColour.overcast { return "Overcast at the summit" }
        if h.low < 0.3, h.cover < 0.5 {
            if abs(sunAltitude) < 6 { return morning ? "Clear skies at sunrise" : "Clear skies at sunset" }
            return window ? "Mostly clear over \(place)" : "Clear, with no fog below the peak"
        }
        return "Poor chance above the clouds"
    }

    /// A place without a summit, in the peaks' voice: what you will see, from the same hour and verdict.
    static func openVerdict(_ v: SkyCall.Chance, _ h: SkyHour, sunAltitude: Double, morning: Bool, place: String) -> String {
        let cover = h.cover
        let at = morning ? "at sunrise" : "at sunset"
        if h.rain >= 0.4 { return "Rain likely over \(place)" }
        if abs(sunAltitude) < 6 {
            // Poor may only mean that the hour itself falls just into the night: that is not cloud.
            if Sky.light(h, elevation: 0, summit: false) == .overcast { return cover > SkyColour.overcast ? "Overcast \(at)" : "Cloudy \(at)" }
            if h.low >= 0.3 { return "Low cloud on the horizon" }
            return v == .good || max(h.low, h.mid, h.high) < 0.4 ? "Clear \(at)" : "Some cloud \(at)"
        }
        switch v {
        case .good: return "Mostly clear over \(place)"
        case .fair: return "Some cloud over \(place)"
        case .poor: return cover > SkyColour.overcast ? "Overcast over \(place)" : "Cloudy over \(place)"
        }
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
            out[hour] = relief.map { Sky.chance(h, relief: $0) } ?? Sky.open(h, lat: lat, lon: lon)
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
        // Coming back from the plan keeps the time.
        guard weather != .ready else { return }
        Task { if legs == nil, let here = await Here.now() { legs = await Planner.travel(to: gem, from: here); tick() } }
        tick()
        do { hours = try await Sky.live.hours(at: gem.coordinate); weather = .ready } catch { weather = .unavailable }
        if let h = sky?.hour, let i = days.firstIndex(where: { Calendar.current.isDate($0, inSameDayAs: h) }) {
            // Open on the answer's own hour, so its verdict is the one shown here.
            let m = Calendar.current.component(.hour, from: h) * 60 + Calendar.current.component(.minute, from: h)
            let at = min(span(of: days[i]).upperBound, max(earliest(i), m))
            if day != i { opening = at }
            day = i; minute = at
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
}
