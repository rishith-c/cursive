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
        let m = moment, grade = m.grade
        VStack(alignment: .leading, spacing: 0) {
            // The photo, graded by the hour, with the place, the time and the verdict on it.
            ZStack(alignment: .bottomLeading) {
                PhotoFrostFade(shot: gem.shot, height: Kit.frost)
                    .overlay {
                        // The hour's grade, kept off the frosted foot so the page below stays warm white.
                        ZStack {
                            grade.colour.opacity(grade.strength).blendMode(.softLight)
                            Color.black.opacity(grade.dim)
                            LinearGradient(colors: [.black.opacity(0.28), .clear, .black.opacity(0.18)], startPoint: .top, endPoint: .bottom)
                        }
                        .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.7), .init(color: .clear, location: 0.88)], startPoint: .top, endPoint: .bottom))
                    }
                    .animation(still ? nil : .easeOut(duration: 0.25), value: minute)
                VStack(alignment: .leading, spacing: Spacing.x8) {
                    Text([gem.name, gem.area].compactMap { $0 }.joined(separator: " · "))
                        .font(Kit.headline).foregroundStyle(Kit.onPhoto).lineLimit(1)
                    Spacer()
                    Text(time.formatted(date: .omitted, time: .shortened)).font(Kit.number).foregroundStyle(Kit.onPhoto)
                        .contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6)
                    Text(verdict(m)).font(Kit.body).foregroundStyle(Kit.onPhoto).lineLimit(2)
                }
                .shadow(color: .black.opacity(0.3), radius: 8, y: 1)
                .padding(.horizontal, Spacing.margin).padding(.top, Spacing.x64).padding(.bottom, Spacing.aboveFrost(Kit.frost))
            }
            .frame(maxHeight: .infinity)
            .clipped()
            .ignoresSafeArea(edges: .top)
            .padding(.bottom, -Spacing.underFrost(Kit.frost))

            VStack(alignment: .leading, spacing: Spacing.x24) {
                HStack(spacing: Spacing.x8) {
                    ForEach(days.indices, id: \.self) { i in
                        Button { day = i } label: {
                            Text(days[i].formatted(.dateTime.weekday(.abbreviated)))
                                .font(Kit.inter(17, i == day ? 700 : 400)).foregroundStyle(i == day ? Kit.accent : Kit.muted)
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(Pressed())
                        .accessibilityLabel("\(days[i].formatted(.dateTime.weekday(.wide))), \(bestWord(i))")
                        .accessibilityAddTraits(i == day ? .isSelected : [])
                        if i < days.count - 1 { Text("·").font(Kit.body).foregroundStyle(Kit.muted).accessibilityHidden(true) }
                    }
                }
                SkyStrip(minute: $minute, hours: span, colour: stripColour, good: good)
                Toggle("Alert me if the sky changes", isOn: $alert)
                    .font(Kit.body).foregroundStyle(Kit.ink).tint(Kit.accent).frame(minHeight: 44)
            }
            .padding(.horizontal, Spacing.margin).padding(.top, Spacing.x16)
        }
        .background(Kit.paper)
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

    /// The hours on the strip: an hour before sunrise to an hour after sunset, or 5 am to 9 pm.
    private var span: ClosedRange<Int> {
        let rise = Sun.rise(on: days[day], lat: lat, lon: lon).map { Calendar.current.component(.hour, from: $0) } ?? 6
        let set = Sun.set(on: days[day], lat: lat, lon: lon).map { Calendar.current.component(.hour, from: $0) } ?? 20
        return max(0, rise - 1)...min(23, set + 1)
    }

    private func stripColour(_ h: Int) -> Color {
        let d = Calendar.current.date(bySettingHour: h, minute: 30, second: 0, of: days[day])!
        let c = SkyMoment.stripColour(altitude: Sun.altitude(at: d, lat: lat, lon: lon))
        return Color(red: Double(c.x), green: Double(c.y), blue: Double(c.z))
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
        let top = c.values.map(rank).max() ?? 0
        let candidates = top > 0 ? c.filter { rank($0.value) == top }.map(\.key) : [prefer]
        let h = candidates.min { abs($0 - prefer) < abs($1 - prefer) } ?? prefer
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
        if ["builder", "ticket", "invite"].contains(Dump.screen) { chosen = true }
        #endif
    }
}
