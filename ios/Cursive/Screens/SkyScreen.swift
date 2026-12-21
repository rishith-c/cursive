import CoreLocation
import SwiftUI

/// Screen 09, Rishith's direction 3 (docs/gems.md, docs/sky-directions.png right): the place photo full-bleed, graded by
/// the hour; the time large on it with the verdict under it; three days as plain text; one strip of hourly sky colours
/// that is the scrubber; a real switch for the alert; Back and Use this time. Opens on the best time of the best day.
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
    /// Live frames in global points: the place line and the time with its verdict sit on the photo; the page turns to
    /// paper between the verdict and the days, so the controls are on white.
    @State private var place = CGRect(x: 0, y: 60, width: 300, height: 24)
    @State private var caption = CGRect(x: 0, y: 300, width: 300, height: 100)
    @State private var daysTop: CGFloat = 480
    @State private var screen = CGSize(width: 402, height: 874)
    @State private var glass: Frost?
    @AppStorage("skyAlert") private var alert = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still

    enum Weather { case loading, ready, unavailable }

    private var lat: Double { gem.candidate.latitude }
    private var lon: Double { gem.candidate.longitude }
    private var relief: Double? { sky != nil ? gem.candidate.ele : nil }
    private var days: [Date] { (0..<3).map { Calendar.current.date(byAdding: .day, value: $0, to: Calendar.current.startOfDay(for: .now))! } }
    private var time: Date { Calendar.current.date(byAdding: .minute, value: minute, to: days[day])! }
    private var moment: SkyMoment { SkyMoment.at(time, lat: lat, lon: lon, hours: weather == .ready ? hours : [], relief: relief) }

    var body: some View {
        let m = moment, grade = m.grade, on = onPhoto(grade.dim)
        let type = on.white ? Color.white : Kit.ink
        VStack(alignment: .leading, spacing: 0) {
            // On the sharp photo: the place, the time and the verdict, in ink or white, whichever the photo allows.
            VStack(alignment: .leading, spacing: Spacing.x8) {
                Text([gem.name, gem.area].compactMap { $0 }.joined(separator: " · "))
                    .font(Kit.headline).foregroundStyle(type).lineLimit(1)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place = $0 }
                    .accessibilityIdentifier("skyPlace")
                Spacer()
                VStack(alignment: .leading, spacing: Spacing.x8) {
                    Text(time.formatted(date: .omitted, time: .shortened)).font(Kit.number).foregroundStyle(type)
                        .contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6)
                        .accessibilityIdentifier("frostCaption")
                    Text(verdict(m)).kitType(.text).foregroundStyle(type).lineLimit(2)
                }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { caption = $0 }
            }
            .padding(.horizontal, Spacing.margin).padding(.top, Spacing.x16)
            .frame(maxHeight: .infinity, alignment: .top)

            VStack(alignment: .leading, spacing: Spacing.x24) {
                HStack(spacing: Spacing.x8) {
                    ForEach(days.indices, id: \.self) { i in
                        Button { day = i } label: {
                            Text(days[i].formatted(.dateTime.weekday(.abbreviated)))
                                .font(Kit.inter(17, i == day ? 700 : 400)).foregroundStyle(i == day ? Kit.accent : Kit.ink)
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(Pressed())
                        .accessibilityLabel("\(days[i].formatted(.dateTime.weekday(.wide))), \(bestWord(i))")
                        .accessibilityAddTraits(i == day ? .isSelected : [])
                        if i < days.count - 1 { Text("·").kitType(.text).foregroundStyle(Kit.ink).accessibilityHidden(true) }
                    }
                }
                SkyStrip(minute: $minute, hours: span, colour: stripColour, good: good, spoken: verdict(m))
                Toggle("Alert me if the sky changes", isOn: $alert)
                    .kitType(.text).foregroundStyle(Kit.ink).toggleStyle(KitSwitch())
            }
            .padding(.horizontal, Spacing.margin).padding(.top, Spacing.x48)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { daysTop = $0 }
        }
        .onGeometryChange(for: CGSize.self) { CGSize(width: $0.size.width, height: $0.frame(in: .global).maxY + $0.safeAreaInsets.bottom) } action: { screen = $0 }
        .background {
            // The graded photo to just below the verdict, then white paper by the strip (no grey anywhere).
            // The ramp ends at the strip: the days sit on about 60 % paper, where ink reads even at night.
            let sharp = caption.maxY + Spacing.x8, ramp = max(Spacing.x64, daysTop + 44 + Spacing.x24 - sharp)
            ZStack {
                PhotoFrostFade(shot: gem.shot, sharp: sharp, fade: ramp, ramp: ramp, tone: .init(colour: grade.colour, strength: grade.strength, dim: grade.dim))
                // Only when neither ink nor white reads on the photo: the least dimming that lets white read.
                Color.black.opacity(on.dim).mask(GlassLayers.ease(from: caption.maxY, length: sharp + ramp / 2 - caption.maxY, max(1, screen.height), rising: false))
            }
            .animation(still ? nil : .easeOut(duration: 0.25), value: minute)
            .ignoresSafeArea()
        }
        .task(id: gem.shot?.file) { glass = await Frost.load(gem.shot)?.glass }
        .toolbar(.hidden, for: .navigationBar)
        .actionBar {
            KitButton(text: "Back", style: .quiet) { dismiss() }
        } main: {
            KitButton(text: "Use this time") { chosen = true }
        }
        .onChange(of: day) { _, d in minute = best(in: d) }
        .navigationDestination(isPresented: $chosen) {
            PlanBuilder(gem: gem, sky: sky, wish: wish, finder: finder, moment: time, chance: m.verdict)
        }
        .task { await load() }
    }

    /// Ink or white for the type on the photo, from the photo's own rows behind the place line and the caption, as the
    /// hour dims them.
    private func onPhoto(_ dim: Double) -> OnPhoto.Choice {
        guard let glass else { return OnPhoto.Choice(white: false, dim: 0) }
        let rows = glass.ground(place.minY...place.maxY, in: screen) + glass.ground(caption.minY...caption.maxY, in: screen)
        return OnPhoto.pick(rows.map { OnPhoto.dimmed($0, dim) })
    }

    /// The hours on the strip: an hour before sunrise to an hour after sunset, or 5 am to 9 pm.
    private var span: ClosedRange<Int> { span(day) }
    private func span(_ i: Int) -> ClosedRange<Int> {
        let rise = Sun.rise(on: days[i], lat: lat, lon: lon).map { Calendar.current.component(.hour, from: $0) } ?? 6
        let set = Sun.set(on: days[i], lat: lat, lon: lon).map { Calendar.current.component(.hour, from: $0) } ?? 20
        return max(0, rise - 1)...min(23, set + 1)
    }

    private func stripColour(_ h: Int) -> Color {
        let d = Calendar.current.date(bySettingHour: h, minute: 30, second: 0, of: days[day])!
        // The real sky of that hour (Engine/SkyColour.swift): the sun's height and the forecast cloud.
        let f = weather == .ready ? hours.first { Calendar.current.isDate($0.date, equalTo: d, toGranularity: .hour) } : nil
        let c = SkyColour.at(lat: lat, lon: lon, date: d, low: f?.low ?? 0, mid: f?.mid ?? 0, high: f?.high ?? 0, rain: f?.rain ?? 0).zenith
        return Color(red: c.x, green: c.y, blue: c.z)
    }

    private var good: Set<Int> { Set(chances(for: day).filter { $0.value == .good }.map(\.key)) }

    private func verdict(_ m: SkyMoment) -> String {
        guard weather == .ready else { return weather == .loading ? "Reading the forecast…" : "No forecast right now" }
        guard let v = m.verdict else { return "No forecast for this hour" }
        let word = v == .good ? "Good" : v == .fair ? "Fair" : "Poor"
        return relief != nil ? "\(word) chance above the clouds" : "\(word) sky"
    }

    private func rank(_ c: SkyCall.Chance) -> Int { c == .good ? 2 : c == .fair ? 1 : 0 }
    private func bestWord(_ i: Int) -> String { chances(for: i).values.map(rank).max().map { ["poor sky", "fair sky", "good sky"][$0] } ?? "no forecast" }

    func chances(for i: Int) -> [Int: SkyCall.Chance] {
        var out: [Int: SkyCall.Chance] = [:]
        for h in hours where Calendar.current.isDate(h.date, inSameDayAs: days[i]) {
            out[Calendar.current.component(.hour, from: h.date)] = relief.map { Sky.chance(h, relief: $0) } ?? Sky.open(h)
        }
        return out
    }

    /// The best time of a day, in minutes: the best-rated hour nearest sunrise (summits) or the evening golden hour;
    /// sunrise itself to the five minutes when it falls in that hour.
    private func best(in i: Int) -> Int {
        let c = chances(for: i)
        let rise = Sun.rise(on: days[i], lat: lat, lon: lon), golden = Sun.golden(on: days[i], lat: lat, lon: lon).evening?.lowerBound
        let anchor = (relief != nil ? rise : golden) ?? rise
        let a = anchor.map { Calendar.current.dateComponents([.hour, .minute], from: $0) }
        let prefer = a?.hour ?? 7
        // Only hours on the strip, so the time, the marker and the strip always agree.
        let hours = span(i), shown = c.filter { hours.contains($0.key) }
        let top = shown.values.map(rank).max() ?? 0
        let candidates = top > 0 ? shown.filter { rank($0.value) == top }.map(\.key) : [prefer]
        let h = min(hours.upperBound, max(hours.lowerBound, candidates.min { abs($0 - prefer) < abs($1 - prefer) } ?? prefer))
        if let a, a.hour == h { return h * 60 + a.minute! / 5 * 5 }
        return h * 60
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
        // Today's best time may have passed: then tomorrow.
        if time < .now, day == 0 { day = 1; minute = best(in: 1) }
        #if DEBUG
        // After the day's onChange has set its best time.
        if let m = Dump.minute { try? await Task.sleep(for: .milliseconds(300)); minute = min(max(m, span.lowerBound * 60), span.upperBound * 60 + 55) }
        if ["builder", "ticket", "invite"].contains(Dump.screen) { chosen = true }
        #endif
    }
}
