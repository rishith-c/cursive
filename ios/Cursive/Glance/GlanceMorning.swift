import SwiftUI
import WidgetKit

/// When to go: the time large, where it is and what the sky will do. The photo stands above it, or beside it on the wide one.
struct GlanceMorning: View {
    var face: Glances.MorningFace, size: Glances.Size, now: Date
    var picture: GlancePicture?
    @Environment(\.glanceWay) private var way
    @Environment(\.glanceLook) private var look
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        switch face {
        case .blank(let why): GlanceBlank(kind: .morning, why: why, size: size)
        case .one(let m, let on, let ahead):
            switch size {
            case .line: Label { Text(verbatim: line(m, on)) } icon: { Image(systemName: m.sky.sign) }.accessibilityLabel(said(m, on))
            case .large: large(m, on, ahead)
            default: one(m, on).accessibilityElement(children: .ignore).accessibilityLabel(said(m, on))
            }
        }
    }

    // MARK: Words

    private var ink: GlanceInk { GlanceInk(look, way) }
    private var big: Bool { type.isAccessibilitySize }
    /// At the largest letters the time has the room to itself.
    private var photo: GlancePicture? { !big && size.home && way != .stand ? picture : nil }
    private func time(_ m: Glances.Morning) -> Glances.Time { Glances.time(m.light, Glances.zone(m.zone)) }
    private func day(_ m: Glances.Morning, _ on: Bool, _ width: Glances.Width) -> String { on ? tr("Now") : Glances.weekday(m.light, from: now, Glances.zone(m.zone), width) }
    /// Beside the date of today a weekday says nothing new.
    private func line(_ m: Glances.Morning, _ on: Bool) -> String {
        let today = Glances.distance(m.light, from: now, Glances.zone(m.zone)) == .today
        return on ? tr("Now") : (today ? "" : day(m, on, .short) + Tongue.beforeTime) + time(m).said
    }
    private func said(_ m: Glances.Morning, _ on: Bool) -> String { Glances.said([day(m, on, .wide) + Tongue.beforeTime + time(m).said, m.place, m.sky.words]) }

    // MARK: Faces

    private func one(_ m: Glances.Morning, _ on: Bool) -> some View {
        GeometryReader { g in
            ZStack {
                if let photo { GlancePhoto(picture: photo, about: .morning, size: size) }
                switch (size, big) {
                case (.small, false): small(m, on, g.size)
                case (.small, true): GlanceBigTime(word: day(m, on, .short), time: time(m), of: g.size)
                case (.medium, false): medium(m, on, g.size)
                case (.medium, true): GlanceBigTime(word: day(m, on, .wide), time: time(m), wide: true, of: g.size)
                case (.disc, _): disc(m, on, g.size)
                default: bar(m, on, g.size)
                }
            }
        }
    }
    private func small(_ m: Glances.Morning, _ on: Bool, _ s: CGSize) -> some View {
        let day = day(m, on, .short)
        return GlanceSpots {
            GlanceTimeRow(time: time(m), size: 36, half: 14) { Image(systemName: m.sky.sign).glanceSign(18).foregroundStyle(ink.blue).widgetAccentable() }
                .put(16, s.height - 62, room: s.width - 32)
            GlanceFit(names: m.names.map { $0.map { "\(day) · \($0)" } } + [[day]]) { Text(verbatim: $0).glanceText(14, 610).foregroundStyle(ink.ink) }
                .put(16, s.height - 27, room: s.width - 32)
        }
    }
    private func medium(_ m: Glances.Morning, _ on: Bool, _ s: CGSize) -> some View {
        let room = photo == nil ? s.width - 32 : 0.55 * s.width - 16
        return GlanceSpots {
            Text(verbatim: day(m, on, .wide)).glanceText(14, 650).foregroundStyle(photo == nil ? ink.ink : ink.blue).lineLimit(1).widgetAccentable().put(16, 26, room: room)
            GlanceClock(time: time(m), size: 50, half: 14).put(16, s.height / 2 - 15)
            GlanceFit(names: m.names) { Text(verbatim: $0).glanceNumber(17, 750).foregroundStyle(ink.ink) }.put(16, s.height - 52, room: room)
            Text(verbatim: m.sky.words).glanceText(14, 520).foregroundStyle(ink.soft).lineLimit(1).minimumScaleFactor(0.8).put(16, s.height - 27, room: room)
        }
    }
    private func bar(_ m: Glances.Morning, _ on: Bool, _ s: CGSize) -> some View {
        let y = s.height / 2
        return GlanceSpots {
            if big {
                Text(verbatim: time(m).digits).glanceNumber(46).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.7).put(0, y, room: s.width - 46)
                Image(systemName: m.sky.sign).glanceSign(32).foregroundStyle(ink.ink).put(s.width - 22, y, .center)
            } else {
                Text(verbatim: day(m, on, .wide)).glanceText(13, 600).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.8).put(1, 11, room: s.width - 2)
                GlanceClock(time: time(m), size: 28, half: 13).put(0, y)
                Image(systemName: m.sky.sign).glanceSign(20).foregroundStyle(ink.ink).put(s.width - 13, y, .center)
                GlanceFit(names: m.names) { Text(verbatim: $0).glanceText(13, 550).foregroundStyle(ink.soft) }.put(1, s.height - 11, room: s.width - 2)
            }
        }
    }
    private func disc(_ m: Glances.Morning, _ on: Bool, _ s: CGSize) -> some View {
        let digits = time(m).digits, long = digits.count > 4, x = s.width / 2, y = s.height / 2
        return GlanceSpots {
            if big { Text(verbatim: digits).glanceNumber(long ? 24 : 29).foregroundStyle(ink.ink).fixedSize().put(x, y, .center) } else {
                Image(systemName: m.sky.sign).glanceSign(15).foregroundStyle(ink.ink).put(x, y - 20, .center)
                Text(verbatim: digits).glanceNumber(long ? 20 : 24).foregroundStyle(ink.ink).fixedSize().put(x, y + 1, .center)
                Text(verbatim: day(m, on, .short)).glanceText(11, 650).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.8).put(x, y + 20, .center, room: 50)
            }
        }
    }

    // MARK: Large

    /// The best one, and under it the ten days it was chosen from. Two places to tap: the morning, and the days.
    private func large(_ m: Glances.Morning, _ on: Bool, _ ahead: [Glances.Look]) -> some View {
        GeometryReader { g in
            let s = g.size
            ZStack(alignment: .bottom) {
                Group {
                    if let photo { GlancePhoto(picture: photo, about: .morning, size: size) }
                    if big { GlanceBigPlace(word: day(m, on, .wide), time: time(m), name: m.place, line: m.sky.words, of: s) } else { largeWords(m, on, s) }
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(said(m, on))
                if !big { Link(destination: Glances.Link.mornings.url) { days(ahead, Glances.Day(m.light, Glances.zone(m.zone)), s.width).frame(height: 82).contentShape(.rect) } }
            }
        }
    }
    private func largeWords(_ m: Glances.Morning, _ on: Bool, _ s: CGSize) -> some View {
        GlanceSpots {
            GlanceClock(time: time(m), size: 52, half: 14).put(16, s.height - 175)
            GlanceFit(names: [[day(m, on, .wide), day(m, on, .short)]]) { Text(verbatim: $0).glanceNumber(19, 750).foregroundStyle(ink.ink) }
                .put(s.width - 16, s.height - 164, .trailing, room: s.width / 2 - 12)
            GlanceFit(names: m.names) { Text(verbatim: $0).glanceNumber(19, 750).foregroundStyle(ink.ink) }.put(16, s.height - 128, room: s.width - 32)
            Text(verbatim: m.sky.words).glanceText(14, 520).foregroundStyle(ink.soft).lineLimit(1).put(16, s.height - 103, room: s.width - 32)
        }
    }
    private func days(_ ahead: [Glances.Look], _ chosen: Glances.Day, _ width: CGFloat) -> some View {
        let step = (width - 32) / CGFloat(max(1, ahead.count)), names = Glances.names(ahead.map(\.day), .short)
        // Measured from the foot of the widget; this part of it is 82 high.
        return GlanceSpots {
            ForEach(Array(ahead.enumerated()), id: \.element.day.number) { j, one in
                let x = 16 + (CGFloat(j) + 0.5) * step, is_ = one.day == chosen
                Text(verbatim: names[j]).glanceText(14, is_ ? 740 : 540).foregroundStyle(is_ ? ink.blue : ink.soft).lineLimit(1).minimumScaleFactor(0.6).widgetAccentable(is_).put(x, 17, .center, room: step - 2)
                if let sky = one.sky { Image(systemName: sky.sign).glanceSign(19).foregroundStyle(is_ ? ink.blue : ink.ink).widgetAccentable(is_).put(x, 44, .center) }
                else { Capsule().fill(ink.idle).frame(width: 10, height: 2).put(x, 44, .center) }
                if is_ { Capsule().fill(ink.blue).frame(width: 15, height: 3).widgetAccentable().put(x, 64, .center) }
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(tr("Best mornings"))
        .accessibilityValue(Glances.said(ahead.map { one in one.sky.map { Glances.date(one.day) + Tongue.comma + $0.words } }))
    }
}

/// The time with a sign at the other end. A time that needs the room has it alone, and without its half of the day at last.
struct GlanceTimeRow<Sign: View>: View {
    var time: Glances.Time, size: CGFloat, half: CGFloat
    @ViewBuilder var sign: Sign
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { GlanceClock(time: time, size: size, half: half); Spacer(minLength: 8); sign.offset(y: 1) }
            HStack(spacing: 0) { GlanceClock(time: time, size: size, half: half); Spacer(minLength: 0) }
            HStack(spacing: 0) { GlanceClock(time: .init(digits: time.digits, half: nil), size: size, half: half); Spacer(minLength: 0) }
        }
    }
}

/// For the largest letters: one word and the time. A long word is set smaller rather than cut off.
struct GlanceBigTime: View {
    var word: String, time: Glances.Time, wide = false, of: CGSize
    @Environment(\.glanceWay) private var way
    @Environment(\.glanceLook) private var look
    var body: some View {
        let ink = GlanceInk(look, way)
        GlanceSpots {
            Text(verbatim: word).glanceText(40, 600).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(wide ? 0.5 : 0.38).put(16, wide ? 44 : 42, room: of.width - 32)
            if wide { ViewThatFits(in: .horizontal) { GlanceClock(time: time, size: 60, half: 24); GlanceClock(time: .init(digits: time.digits, half: nil), size: 60, half: 24) }.put(16, of.height - 53, room: of.width - 32) }
            else { Text(verbatim: time.digits).glanceNumber(54).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.6).widgetAccentable().put(16, of.height - 50, room: of.width - 32) }
        }
    }
}
/// The same on the large one, with the place on two lines and one line more.
struct GlanceBigPlace: View {
    var word: String, time: Glances.Time, name: String, line: String, of: CGSize
    @Environment(\.glanceWay) private var way
    @Environment(\.glanceLook) private var look
    var body: some View {
        let ink = GlanceInk(look, way)
        GlanceSpots {
            Text(verbatim: word).glanceText(40, 600).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.5).put(16, 49, room: of.width - 32)
            GlanceClock(time: time, size: 60, half: 24).put(16, 121)
            Text(verbatim: name).glanceNumber(40, 750).foregroundStyle(ink.ink).lineLimit(2).minimumScaleFactor(0.6).frame(height: 104, alignment: .leading).put(16, of.height - 137, room: of.width - 32)
            Text(verbatim: line).glanceText(40, 500).foregroundStyle(ink.soft).lineLimit(1).minimumScaleFactor(0.45).put(16, of.height - 48, room: of.width - 32)
        }
    }
}
