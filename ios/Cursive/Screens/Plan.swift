import MapKit
import SwiftUI

struct PlanView: View {
    var app: AppModel
    var body: some View { Page { if let plan = app.plan { Inner(app: app, plan: plan) } } }

    private struct Inner: View {
        @Environment(\.k) private var k
        @Environment(\.openURL) private var open
        var app: AppModel, plan: Plan
        @State private var tab = 0
        @State private var map = false

        var body: some View {
            BackButton { app.go(.ask) }.foregroundStyle(Color.ink)
            HStack {
                Text(app.demo == nil ? plan.header : "Demo · \(plan.header)").foregroundStyle(Color.ink)
                Spacer()
                if plan.route != nil || plan.map != nil { Button("Map") { if let u = plan.map { open(u) } else { map = true } }.foregroundStyle(Color.forest) }
            }
            .text(18).lineLimit(1).buttonStyle(.plain).at(68, 55, 304, 44, .leading)

            headline
            if let heights = plan.heights {
                Trace(values: heights, height: 100, colour: Color(hex: "#096840")).equatable().drawn().at(0, 305, 393, 148)
            } else if let route = plan.route {
                Loop(points: route.points, box: CGRect(x: 60, y: 318, width: 273, height: 122)).drawn()
            }
            HStack(alignment: .top) {
                ForEach(plan.facts.indices, id: \.self) { i in
                    Fact(value: plan.facts[i].value, label: plan.facts[i].label)
                    if i < plan.facts.count - 1 { Spacer(minLength: 4) }
                }
            }
            .at(20, 457, 353, 70, .top)
            if !plan.others.isEmpty || !plan.otherLines.isEmpty { Pills(names: ["Details", "Other routes"], chosen: $tab).at(20, 548, 353, 44, .leading) }
            VStack(alignment: .leading, spacing: 9 * k) {
                if tab == 0 { ForEach(plan.details.indices, id: \.self) { line(plan.details[$0]) } }
                else if !plan.otherLines.isEmpty { ForEach(plan.otherLines.indices, id: \.self) { line(plan.otherLines[$0]) } }
                else {
                    ForEach(plan.others.indices, id: \.self) { i in
                        Button { app.choose(i); tab = 0 } label: {
                            line((plan.others[i].name, "\(app.units.distance(plan.others[i].metres, 1)) \(app.units.short) · \(plan.others[i].turns.count) turns"))
                                .frame(maxWidth: .infinity, minHeight: 30 * k, alignment: .leading).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .at(22, 608, 350, 130)
            Button { app.startRun() } label: {
                HStack {
                    Text("Start run").hero(40).foregroundStyle(Color.ink)
                    Spacer()
                    Circle().fill(Color.ink).frame(width: 66 * k, height: 66 * k).overlay {
                        Play().fill(.white).frame(width: 20 * k, height: 24 * k).offset(x: 2.5 * k)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(plan.finding).opacity(plan.finding ? 0.35 : 1).at(21, 744, 351, 66)
            .sheet(isPresented: $map) { RouteMap(route: plan.route!) }
        }

        private var headline: some View {
            let rows = rows(plan.name), size = Face.fit(rows.joined(separator: "\n"), 104, in: 345)
            return VStack(alignment: .leading, spacing: 0) {
                ForEach(rows.indices, id: \.self) { i in
                    HStack(alignment: .firstTextBaseline, spacing: size * 0.068 * k) {
                        Letters(text: rows[i], size: size, delay: 0.14 + 0.12 * Double(i)).foregroundStyle(Color.ink).id(rows[i])
                        if i == rows.count - 1 { Stop(size: size) }
                    }
                    .frame(height: size * 0.895 * k)
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(plan.name.replacing("\n", with: " ")).accessibilityAddTraits(.isHeader)
            .at(15, 108, 363, 190)
        }
        /// Two lines: a name breaks at its last space.
        private func rows(_ name: String) -> [String] {
            if name.contains("\n") { return name.split(separator: "\n").map(String.init) }
            guard let i = name.lastIndex(of: " ") else { return [name] }
            return [String(name[..<i]), String(name[name.index(after: i)...])]
        }
        private func line(_ l: (String, String)) -> some View {
            Text("\(Text(l.0).foregroundStyle(Color.ink))\(Text(l.1.isEmpty ? "" : "  ·  " + l.1).foregroundStyle(Color(hex: "#464548")))").text(16, 500).lineLimit(2)
        }
    }
}

struct Play: Shape {
    func path(in r: CGRect) -> Path { Path { $0.addLines([r.origin, CGPoint(x: r.maxX, y: r.midY), CGPoint(x: r.minX, y: r.maxY)]); $0.closeSubpath() } }
}

struct RouteMap: View {
    @Environment(\.dismiss) private var dismiss
    var route: Route
    var body: some View {
        Map { MapPolyline(coordinates: route.points.map(\.coordinate)).stroke(Color(hex: "#0b6b45"), lineWidth: 5); UserAnnotation() }
            .mapStyle(.standard(elevation: .realistic))
            .overlay(alignment: .bottom) {
                Button { dismiss() } label: { Text("Done").text(22).foregroundStyle(Color.ink).padding(.horizontal, 34).frame(height: 56).background(.regularMaterial, in: Capsule()) }.padding(24)
            }
    }
}
