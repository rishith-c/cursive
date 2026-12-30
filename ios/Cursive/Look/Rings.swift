import SwiftUI

/// One day of the week on the ring round somebody's face.
struct RingDay: Equatable, Sendable, Identifiable {
    var date: Date, out: Bool
    var id: Date { date }
}
extension [OutDay] {
    /// This week as its ring.
    var ring: [RingDay] { map { RingDay(date: $0.date, out: !$0.efforts.isEmpty) } }
}
extension [Date] {
    /// A friend's week, out of the days they shared something on, and nothing beyond them.
    func ring(now: Date, calendar: Calendar = .current) -> [RingDay] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return [] }
        return (0..<7).map { n in
            let day = calendar.startOfDay(for: calendar.date(byAdding: .day, value: n, to: week.start) ?? week.start)
            return RingDay(date: day, out: contains { calendar.isDate($0, inSameDayAs: day) })
        }
    }
}

/// The sizes of the ring, all from how large the whole is (designer, "Week"): his three are 120, 64 and 40.
struct RingMeasure: Equatable {
    var size: CGFloat
    /// Thinner on a small one, but never as thin as it would shrink to.
    var line: CGFloat { size >= 100 ? size * 0.05 : size <= 64 ? size / 15 : size * (1 / 15.0 + (0.05 - 1 / 15.0) * (size - 64) / 36) }
    /// To the middle of the line. A large one stands a hair inside its box.
    var radius: CGFloat { min(size * 56 / 120, (size - line) / 2) }
    var face: CGFloat { (size * (size >= 100 ? 0.8 : size <= 64 ? 0.77 : 0.77 + 0.03 * (size - 64) / 36)).rounded() }
    /// How far an arc goes, in degrees: the gaps grow on a small ring, or its round ends would touch.
    var span: Double { let s = Double(size); return 360 / 7 - (s >= 100 ? 10 : s >= 64 ? 13 - 3 * (s - 64) / 36 : s >= 40 ? 15 - 2 * (s - 40) / 24 : 15) }
    /// The middle of a day's arc, clockwise from the top.
    static func middle(_ day: Int) -> Double { Double(day) * 360 / 7 }
}

/// The week round a face: seven arcs, the first day of the week at the top, blue for each day somebody was out. It is made of
/// days and nothing else: no part of it fills up, and none is owed.
struct FaceRings<Face: View>: View {
    enum Ground { case sky, paper }
    /// nil draws the face alone, as large as the whole: nothing is known of the week, or it is nobody's business.
    var days: [RingDay]?
    /// How many days a week they want to be out, where they said so. It is only spoken.
    var goal: Int?
    var size: CGFloat
    var ground: Ground
    /// The face, at the size it is handed.
    @ViewBuilder var face: (CGFloat) -> Face
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityDifferentiateWithoutColor) private var plain

    init(days: [RingDay]?, goal: Int? = nil, size: CGFloat, ground: Ground = .paper, @ViewBuilder face: @escaping (CGFloat) -> Face) {
        self.days = days; self.goal = goal; self.size = size; self.ground = ground; self.face = face
    }

    var body: some View {
        let m = RingMeasure(size: size), week = days ?? []
        ZStack {
            face(week.isEmpty ? size : m.face)
            ForEach(Array(week.enumerated()), id: \.offset) { n, day in
                DayArc(day: n, radius: m.radius, span: m.span)
                    .stroke(day.out ? Kit.accent : ground == .sky ? .white : Color(hex: "#ADCAE2"), style: .init(lineWidth: plain && !day.out ? m.line * 0.4 : m.line, lineCap: .round))
            }
        }
        .frame(width: size, height: size)
        .animation(still ? nil : .easeOut(duration: 0.3), value: days)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(week.isEmpty ? "" : tr("This week")).accessibilityValue(Self.said(week, goal: goal)).accessibilityHidden(week.isEmpty)
    }

    /// "3 of 4 days. Monday, Wednesday, and Friday"
    static func said(_ week: [RingDay], goal: Int? = nil) -> String {
        guard !week.isEmpty else { return "" }
        let out = week.filter(\.out), done = "\(out.count)"
        guard !out.isEmpty else { return tr("No outings this week") }
        let names = out.map { $0.date.formatted(.dateTime.weekday(.wide).locale(Tongue.locale)) }.listed
        return goal.map { tr("\(done) of \($0) days") + ". " + names } ?? names
    }
}

/// One day's arc. In a language that reads from the right SwiftUI mirrors it: the week still begins at the top and goes the
/// other way round.
private struct DayArc: Shape {
    var day: Int, radius: CGFloat, span: Double
    func path(in r: CGRect) -> Path {
        let middle = RingMeasure.middle(day) - 90
        return Path { $0.addArc(center: CGPoint(x: r.midX, y: r.midY), radius: radius, startAngle: .degrees(middle - span / 2), endAngle: .degrees(middle + span / 2), clockwise: false) }
    }
}
