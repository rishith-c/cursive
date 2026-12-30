import SwiftUI

// What the log, the weeks, the snapshot and the records say in numbers, short enough for one glance.

extension Say {
    /// Heights in feet, or in metres.
    static var feet: Bool { units == .miles }

    /// How long, to the minute: "42 min", "1 h 37 min", "3 h".
    static func long(_ seconds: Double) -> String {
        let all = Snapshot.minutes(seconds), h = all / 60, m = all % 60
        return h == 0 ? tr("\(m) min") : m == 0 ? hours(h) : tr("\(h) h \(m) min")
    }
    private static func hours(_ n: Int) -> String { tr("\("\(n)") h") }
    /// A time to beat: to the second under an hour, "24:18", and to the minute from there on, "1 h 4 min". One beaten by less than
    /// a minute is to the second as well.
    static func best(_ seconds: Double, by gain: Double? = nil) -> String { seconds.rounded() < 3_600 || gain ?? 60 < 60 ? clock(seconds) : long(seconds) }
    /// By how much: "42 s", "2 min 5 s", "13 min", "1 h 56 min".
    static func ahead(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        return s < 60 ? tr("\(s) s") : s < 600 && s % 60 > 0 ? tr("\(s / 60) min") + " " + tr("\(s % 60) s") : long(seconds)
    }

    /// How far, at a glance: "3.1 mi", "10 mi".
    static func far(_ metres: Double, places: Int = 1) -> String { measured(metres / units.metres, units == .miles ? .miles : .kilometers, 0...places) }
    /// A length that has a name: "5 km", "1 mi", "2,000 ft".
    static func length(_ s: Stretch) -> String {
        switch s {
        case .mile, .mile10: measured(s.length / Units.miles.metres, .miles, 0...0)
        case .km, .km5, .km10, .km20: measured(s.length / 1_000, .kilometers, 0...0)
        case .ft500, .ft1000, .ft2000, .ft3000: measured(s.length / 0.3048, .feet, 0...0)
        case .m150, .m300, .m600, .m1000: measured(s.length, .meters, 0...0)
        }
    }
    private static func measured(_ value: Double, _ unit: UnitLength, _ places: ClosedRange<Int>, _ width: Measurement<UnitLength>.FormatStyle.UnitWidth = .abbreviated) -> String {
        Measurement(value: value, unit: unit).formatted(.measurement(width: width, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(places))))
    }

    /// "42 min · 3.1 mi": how long and how far. Without GPS only how long.
    static func done(_ t: Totals) -> String { long(t.moving) + (t.metres > 0 ? " · " + far(t.metres) : "") }
    /// What many months came to, without the digits nobody asks for: "130 h · 588 mi".
    static func total(_ t: Totals) -> String {
        let h = (t.moving / 3_600).rounded(), far = far(t.metres, places: t.metres >= 100 * units.metres ? 0 : 1)
        return (h >= 10 ? hours(Int(h)) : long(t.moving)) + (t.metres > 0 ? " · " + far : "")
    }
    /// The same to be heard: "42 minutes, 3.1 miles".
    static func heard(_ t: Totals) -> String {
        guard t.outings > 0 else { return tr("No outing") }
        let time = Duration.seconds(Snapshot.minutes(t.moving) * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide))
        return t.metres > 0 ? time + Tongue.comma + measured(t.metres / units.metres, units == .miles ? .miles : .kilometers, 0...1, .wide) : time
    }
    static func activities(_ n: Int) -> String { n == 1 ? tr("1 activity") : tr("\(n) activities") }
    static func outings(_ n: Int) -> String { n == 1 ? tr("1 outing") : tr("\(n) outings") }
    static func days(_ n: Int) -> String { n == 1 ? tr("1 day") : tr("\(n) days") }

    /// "Tue, Dec 29", with the year when it is not this one.
    static func date(_ d: Date, now: Date = Clock.now) -> String {
        let f = Date.FormatStyle.dateTime.weekday(.abbreviated).month(.abbreviated).day()
        return d.formatted(Calendar.current.isDate(d, equalTo: now, toGranularity: .year) ? f : f.year())
    }
    /// From one day to another as the language writes it: "Dec 21 – 27", "Dec 28 – Jan 3".
    static func span(_ first: Date, _ last: Date, year: Bool = false) -> String {
        let f = Date.IntervalFormatStyle.interval.month(.abbreviated).day()
        // Over the New Year the years come with it, asked for or not.
        guard year || Calendar.current.isDate(first, equalTo: last, toGranularity: .year) else {
            let d = Date.FormatStyle.dateTime.month(.abbreviated).day()
            return first.formatted(d) + " – " + last.formatted(d)
        }
        return (first..<max(first, last)).formatted(year ? f.year() : f)
    }
}

extension View {
    /// A number on a line of words, in the letters of the headings.
    func figures(_ size: TextStyle = .text, _ weight: CGFloat = 650) -> some View {
        font(Kit.font("Manrope", size.size, weight, size.scales)).tracking(Tongue.latin ? size.size * -0.03 : 0).monospacedDigit()
    }
}

/// A part of a page with a page of its own behind it: its name, and the arrow that leads there.
struct PartLink<Page: View>: View {
    var title: String
    var more: String?
    @ViewBuilder var page: () -> Page
    var body: some View {
        NavigationLink { page() } label: {
            HStack(spacing: Spacing.x8) {
                Whole(title).kitType(.heading, 700).foregroundStyle(Kit.ink)
                Spacer(minLength: Spacing.x8)
                if let more { Text(more).kitType(.secondary, 500).foregroundStyle(Kit.muted) }
                Image(systemName: "chevron.forward").font(.system(size: 14, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading).frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(Pressed()).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }
}

/// A stretch of time by its name, and the way to the one before and the one after it.
struct Turner: View {
    var name: String
    /// Nil where there is none.
    var before: (() -> Void)?, after: (() -> Void)?
    var body: some View {
        HStack(spacing: 0) {
            Whole(name).kitType(.heading, 700).foregroundStyle(Kit.ink).contentTransition(.numericText()).accessibilityAddTraits(.isHeader).accessibilityIdentifier("turner")
            Spacer(minLength: Spacing.x8)
            // With only one of its kind there is nothing to turn to.
            if before != nil || after != nil {
                sign("chevron.backward", tr("Previous"), before).accessibilityIdentifier("before")
                sign("chevron.forward", tr("Next"), after).padding(.trailing, -Spacing.x12).accessibilityIdentifier("after")
            }
        }
        .frame(minHeight: 44)
    }
    private func sign(_ icon: String, _ words: String, _ go: (() -> Void)?) -> some View {
        Sign(icon, words) { Haptics.play(.tick); go?() }.disabled(go == nil).opacity(go == nil ? 0.3 : 1)
    }
}
