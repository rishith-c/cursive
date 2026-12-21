import SwiftUI

/// Ride together (Rishith kept the drawn car: "This is chill, just fix the font and colour"; docs/gems.md "Seats").
/// Each car drawn from above: paper-white body with an ink outline, windows a pale navy tint, four seats with the
/// rider's face and name or an open seat to take. On the paper base, the app's normal type.
struct Seats: View {
    var plan: Plan
    @Environment(\.dismiss) private var dismiss
    /// Who sits where, by seat (car × 4 + seat): a person's id, or "" when open. Kept on this phone per plan.
    @AppStorage private var stored: String

    init(plan: Plan) {
        self.plan = plan
        _stored = AppStorage(wrappedValue: "", "seats-\(plan.id.uuidString)")
    }

    private var riders: [Person] {
        var crew = plan.crew
        #if DEBUG
        if crew.isEmpty, Dump.screen == "seats" { crew = [Person(id: "a", name: "Maya Lin"), Person(id: "b", name: "Eli Park")] }
        #endif
        return [Person(id: "you", name: "You")] + crew
    }
    private var count: Int { max(1, plan.cars) * 4 }
    private var seats: [String] {
        let saved = stored.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        if saved.count == count { return saved }
        // First time: everyone in order, you driving the first car.
        return (0..<count).map { $0 < riders.count ? riders[$0].id : "" }
    }

    var body: some View {
        HeroPage(shot: plan.shot, title: "Ride together", subtitle: "\(plan.placeName) · \(plan.moment.formatted(.dateTime.weekday(.wide).hour().minute()))", height: 340) {
            VStack(alignment: .leading, spacing: Spacing.section) {
                ForEach(0..<max(1, plan.cars), id: \.self) { car in
                    VStack(alignment: .leading, spacing: Spacing.heading) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(driver(car).map { $0 == "Your" ? "Your car" : "\($0)'s car" } ?? "Car \(car + 1)").font(Kit.heading()).foregroundStyle(Kit.ink)
                            Spacer()
                            let open = (0..<4).filter { seats[car * 4 + $0].isEmpty }.count
                            Text("\(open) seat\(open == 1 ? "" : "s") open").font(Kit.inter(15, 500)).foregroundStyle(Kit.muted)
                        }
                        CarDrawing { i in seat(car * 4 + i, driver: i == 0) }
                            .frame(maxWidth: .infinity)
                    }
                }
                Text("Choose an open seat for the drive up.").font(Kit.small).foregroundStyle(Kit.muted)
            }
        }
        .actionBar {
            KitButton(text: "Back", style: .quiet) { dismiss() }
        } main: {
            KitButton(text: "Save seat") { dismiss() }
        }
    }

    private func driver(_ car: Int) -> String? {
        riders.first { $0.id == seats[car * 4] }.map { $0.id == "you" ? "Your" : String($0.name.split(separator: " ").first ?? "") }
    }

    /// One seat: the rider's face and name, or an open seat that you take by tapping.
    @ViewBuilder private func seat(_ i: Int, driver: Bool) -> some View {
        let who = riders.first { $0.id == seats[i] }
        Button {
            guard who == nil, let from = seats.firstIndex(of: "you") else { return }
            var s = seats; s[from] = ""; s[i] = "you"; stored = s.joined(separator: ",")
        } label: {
            VStack(spacing: Spacing.x8) {
                if let who {
                    Text(who.initials.isEmpty ? "?" : who.initials).font(Kit.inter(15, 600)).foregroundStyle(who.id == "you" ? Kit.onAccent : Kit.ink)
                        .frame(width: 44, height: 44)
                        .background(who.id == "you" ? Kit.accent : Kit.paper, in: .circle)
                        .overlay(Circle().strokeBorder(who.id == "you" ? .clear : Kit.line))
                    Text(who.id == "you" ? (driver ? "You · Driver" : "You") : (who.name.split(separator: " ").first.map(String.init) ?? who.name) + (driver ? " · Driver" : ""))
                        .font(Kit.inter(15, 500)).foregroundStyle(Kit.ink).lineLimit(1).minimumScaleFactor(0.8)
                } else {
                    Image(systemName: "plus").font(.system(size: 17, weight: .regular)).foregroundStyle(Kit.ink).frame(width: 44, height: 44)
                    Text("Open").font(Kit.inter(15, 500)).foregroundStyle(Kit.ink)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 88)
            .contentShape(.rect)
        }
        .buttonStyle(Pressed())
        .accessibilityLabel(who.map { "\($0.name)\(driver ? ", driver" : "")" } ?? "Open seat")
        .sensoryFeedback(.selection, trigger: stored)
    }
}

/// A car from above: paper-white body with an ink outline, front and rear windows in a pale navy tint, mirrors,
/// and a 2 × 2 grid of seats split by hairlines.
struct CarDrawing<Seat: View>: View {
    @ViewBuilder var seat: (Int) -> Seat
    var body: some View {
        let w: CGFloat = 176, h: CGFloat = 288
        ZStack {
            // Mirrors, under the body.
            HStack { RoundedRectangle(cornerRadius: 3).fill(Kit.ink).frame(width: 14, height: 8); Spacer(); RoundedRectangle(cornerRadius: 3).fill(Kit.ink).frame(width: 14, height: 8) }
                .frame(width: w + 20).offset(y: -h * 0.2)
            RoundedRectangle(cornerRadius: Kit.radius, style: .continuous).fill(Kit.paper)
                .overlay(RoundedRectangle(cornerRadius: Kit.radius, style: .continuous).strokeBorder(Kit.ink, lineWidth: 1.5))
                .frame(width: w, height: h)
            VStack(spacing: 0) {
                Window(front: true).frame(width: w - 36, height: 34)
                Spacer(minLength: 0)
                Window(front: false).frame(width: w - 44, height: 26)
            }
            .frame(height: h - 32)
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow { seat(0); seat(1) }
                GridRow { seat(2); seat(3) }
            }
            .frame(width: w - 20, height: h - 120)
            .overlay { Rectangle().fill(Kit.line).frame(width: 1) }
            .overlay { Rectangle().fill(Kit.line).frame(height: 1) }
        }
        .frame(width: w + 20, height: h)
    }

    private struct Window: View {
        var front: Bool
        var body: some View {
            let shape = Trapezoid(inset: front ? 0.12 : 0.1, wideTop: !front)
            shape.fill(Kit.accent.opacity(0.12)).overlay(shape.stroke(Kit.ink, lineWidth: 1.5))
        }
    }

    private struct Trapezoid: Shape {
        var inset: CGFloat, wideTop: Bool
        func path(in r: CGRect) -> Path {
            let d = r.width * inset
            var p = Path()
            if wideTop {
                p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
                p.addLine(to: CGPoint(x: r.maxX - d, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX + d, y: r.maxY))
            } else {
                p.move(to: CGPoint(x: r.minX + d, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX - d, y: r.minY))
                p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            }
            p.closeSubpath()
            return p
        }
    }
}
