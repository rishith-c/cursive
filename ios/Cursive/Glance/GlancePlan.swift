import SwiftUI
import WidgetKit

/// The next plan: when to leave, large, and where to. The place and who comes along are for the person alone: on a locked phone
/// that hides such things it says "Your plan".
struct GlancePlan: View {
    var face: Glances.PlanFace, size: Glances.Size, now: Date
    var picture: GlancePicture?
    @Environment(\.glanceWay) private var way
    @Environment(\.glanceLook) private var look
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.redactionReasons) private var hides

    var body: some View {
        switch face {
        case .blank(let why): GlanceBlank(kind: .plan, why: why, size: size)
        case .one(let p, let phase):
            switch size {
            // One line, and iOS cuts off what is too long: then only the day and the time, whose end must not be missing.
            case .line: ViewThatFits(in: .horizontal) { inline(line(p, phase)); inline(line(p, phase, brief: true)) }.accessibilityLabel(said(p, phase))
            case .large: large(p, phase)
            default: one(p, phase).accessibilityElement(children: .ignore).accessibilityLabel(said(p, phase))
            }
        }
    }

    // MARK: Words

    private var ink: GlanceInk { GlanceInk(look, way) }
    private var big: Bool { type.isAccessibilitySize }
    private var secret: Bool { hides.contains(.privacy) }
    private var photo: GlancePicture? { !big && !secret && size.home && way != .stand ? picture : nil }
    private func name(_ p: Glances.Plan) -> String { secret ? tr("Your plan##an outing") : p.place }
    private func names(_ p: Glances.Plan) -> [[String]] { secret ? [[name(p)]] : p.names }
    /// "Leave now" from the departure on, "Light now" when it is there: they stand where the time stood.
    private func call(_ p: Glances.Plan, _ phase: Glances.PlanFace.Phase) -> String? {
        switch phase { case .ahead: nil; case .leave: tr("Leave now"); case .light: p.lit ? tr("Light now") : tr("Now") }
    }
    private func line(_ p: Glances.Plan, _ phase: Glances.PlanFace.Phase, brief: Bool = false) -> String { call(p, phase) ?? (brief ? p.day(at: now, .short) : p.heading(at: now, .short)).map { $0 + " " + p.time.said } ?? p.time.said }
    private func inline(_ words: String) -> some View { Label { Text(verbatim: words) } icon: { Image(systemName: "location.fill") } }
    private func said(_ p: Glances.Plan, _ phase: Glances.PlanFace.Phase) -> String {
        Glances.said([name(p), call(p, phase) ?? p.heading(at: now, .wide) + " " + p.time.said, phase == .light || p.leave == nil ? nil : p.lightLine, secret ? nil : p.company])
    }

    // MARK: Faces

    private func one(_ p: Glances.Plan, _ phase: Glances.PlanFace.Phase) -> some View {
        GeometryReader { g in
            ZStack {
                if let photo { GlancePhoto(picture: photo, about: .plan, size: size) }
                switch (size, big) {
                case (.small, false): small(p, phase, g.size)
                case (.small, true): GlanceBigTime(word: call(p, phase) ?? p.heading(at: now, .short), time: p.time, of: g.size)
                case (.medium, false): medium(p, phase, g.size)
                case (.medium, true): GlanceBigTime(word: call(p, phase) ?? p.heading(at: now, .short), time: p.time, wide: true, of: g.size)
                default: bar(p, phase, g.size)
                }
            }
        }
    }
    /// The time, or the call that takes its place.
    @ViewBuilder private func slot(_ p: Glances.Plan, _ phase: Glances.PlanFace.Phase, _ size: CGFloat, _ half: CGFloat, _ call: CGFloat) -> some View {
        if let words = self.call(p, phase) { Text(verbatim: words).glanceNumber(call).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.6).widgetAccentable() }
        else {
            ViewThatFits(in: .horizontal) {
                GlanceClock(time: p.time, size: size, half: half)
                GlanceClock(time: .init(digits: p.time.digits, half: nil), size: size, half: half)
            }
        }
    }
    @ViewBuilder private func heading(_ p: Glances.Plan, _ phase: Glances.PlanFace.Phase, _ size: CGFloat, _ weight: CGFloat, _ width: Glances.Width, _ colour: Color) -> some View {
        if phase == .ahead { Text(verbatim: p.heading(at: now, width)).glanceText(size, weight).foregroundStyle(colour).lineLimit(1).minimumScaleFactor(0.75).widgetAccentable() }
    }
    private var tint: Color { photo == nil ? ink.ink : ink.blue }

    private func small(_ p: Glances.Plan, _ phase: Glances.PlanFace.Phase, _ s: CGSize) -> some View {
        GlanceSpots {
            heading(p, phase, 14, 650, .short, tint).put(16, s.height - 87, room: s.width - 32)
            slot(p, phase, 36, 14, 25).put(16, s.height - 59, room: s.width - 32)
            GlanceFit(names: names(p)) { Text(verbatim: $0).glanceNumber(16, 700).foregroundStyle(ink.ink) }.put(16, s.height - 26, room: s.width - 32)
        }
    }
    private func medium(_ p: Glances.Plan, _ phase: Glances.PlanFace.Phase, _ s: CGSize) -> some View {
        let room = photo == nil ? s.width - 32 : 0.61 * s.width - 16
        return GlanceSpots {
            heading(p, phase, 14, 650, .wide, tint).put(16, 26, room: room)
            slot(p, phase, 50, 14, 32).put(16, s.height / 2 - 15, room: room)
            GlanceFit(names: names(p)) { Text(verbatim: $0).glanceNumber(17, 750).foregroundStyle(ink.ink) }.put(16, s.height - 52, room: room)
            if phase != .light, p.leave != nil { Text(verbatim: p.lightLine).glanceText(14, 520).foregroundStyle(ink.soft).lineLimit(1).minimumScaleFactor(0.8).put(16, s.height - 27, room: room) }
        }
    }
    private func bar(_ p: Glances.Plan, _ phase: Glances.PlanFace.Phase, _ s: CGSize) -> some View {
        let y = s.height / 2
        return GlanceSpots {
            if big {
                Text(verbatim: p.time.digits).glanceNumber(46).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.7).put(0, y, room: s.width - 46)
                Image(systemName: "location.fill").glanceSign(32).foregroundStyle(ink.ink).put(s.width - 22, y, .center)
            } else {
                heading(p, phase, 13, 600, .wide, ink.ink).put(1, 11, room: s.width - 2)
                slot(p, phase, 28, 13, 24).put(0, y, room: s.width)
                GlanceFit(names: names(p)) { Text(verbatim: $0).glanceText(13, 550).foregroundStyle(ink.soft) }.put(1, s.height - 11, room: s.width - 2)
            }
        }
    }

    // MARK: Large

    /// Two places to tap: the plan, and at the foot who comes along.
    private func large(_ p: Glances.Plan, _ phase: Glances.PlanFace.Phase) -> some View {
        GeometryReader { g in
            let s = g.size
            ZStack(alignment: .bottom) {
                Group {
                    if let photo { GlancePhoto(picture: photo, about: .plan, size: size) }
                    if big { GlanceBigPlace(word: call(p, phase) ?? p.heading(at: now, .short), time: p.time, name: name(p), line: p.leave == nil ? "" : p.lightLine, of: s) } else { largeWords(p, phase, s) }
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(said(p, phase))
                if !big, !secret, let company = p.company {
                    Link(destination: Glances.Link.people(p.id).url) {
                        GlanceSpots {
                            Image(systemName: "person.2.fill").glanceSign(20).foregroundStyle(ink.ink).put(26, 25, .center)
                            Text(verbatim: company).glanceText(16, 570).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.7).put(43, 25, room: s.width - 59)
                        }
                        .frame(height: 56).contentShape(.rect)
                    }
                    .accessibilityLabel(company)
                }
            }
        }
    }
    private func largeWords(_ p: Glances.Plan, _ phase: Glances.PlanFace.Phase, _ s: CGSize) -> some View {
        GlanceSpots {
            heading(p, phase, 16, 650, .wide, tint).put(16, s.height - 202, room: s.width - 32)
            slot(p, phase, 52, 16, 40).put(16, s.height - 158, room: s.width - 32)
            GlanceFit(names: names(p)) { Text(verbatim: $0).glanceNumber(21, 750).foregroundStyle(ink.ink) }.put(16, s.height - 108, room: s.width - 32)
            if phase != .light, p.leave != nil { Text(verbatim: p.lightLine).glanceText(16, 540).foregroundStyle(ink.soft).lineLimit(1).minimumScaleFactor(0.8).put(16, s.height - 78, room: s.width - 32) }
        }
    }
}
