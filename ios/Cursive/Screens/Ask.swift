import SwiftUI

struct AskView: View {
    @Environment(\.k) private var k
    @Environment(\.accessibilityReduceMotion) private var still
    var app: AppModel
    @State private var chosen = 0
    @State private var turns = 0

    private var modes: [Mode] { ([app.run] + app.preferences.modes.filter { $0 != "run" }.map(Mode.named)).prefix(3).map { $0 } }
    private var mode: Mode { modes[min(chosen, modes.count - 1)] }

    var body: some View {
        Page(paper: .paper) {
            ZStack(alignment: .topLeading) { ZStack(alignment: .topLeading) { face }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).id(mode.id).transition(still ? .identity : .opening()).zIndex(Double(turns)) }
            Inner(app: app, mode: mode, names: modes.map(\.name), chosen: Binding(get: { chosen }, set: { i in
                turns += 1
                withAnimation(still ? nil : Layout.it.motion.sweep.animation) { chosen = i }
            }))
        }
    }
    @ViewBuilder private var face: some View { mode.paper.padding(-300); AskWord(mode: mode) }
}

private struct AskWord: View {
    @Environment(\.k) var k
    var mode: Mode
    var body: some View {
        let size = min(170, 170 * 337 / (Face.width(mode.name, 170) + 170 * 0.222))
        HStack(alignment: .firstTextBaseline, spacing: size * 0.065 * k) {
            Text(mode.name).hero(size).foregroundStyle(mode.ink).fixedSize()
            Clock { OrbFace(material: mode.material, phase: drift($0)) }.frame(width: size * 0.157 * k, height: size * 0.157 * k)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(mode.name).accessibilityAddTraits(.isHeader)
        .at(0, 384, 393, 148, .center)
    }
}

private struct Inner: View {
    @Environment(\.k) private var k
    var app: AppModel, mode: Mode, names: [String]
    @Binding var chosen: Int
    @State private var pressed: Date?

    var body: some View {
        Clock { now in
            let t = drift(now)
            Art { c in c.glow(196.5, 218, 125, mode.accent) }
            Placed(x: 196.5, y: 218, w: 250, h: 250) { OrbFace(material: mode.material, phase: t) }
        }
        Color.clear.contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in if pressed == nil { pressed = .now } }.onEnded { _ in pressed = nil })
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.2).onEnded { _ in if app.demo == nil { app.go(.talk(held: true)) } })
            .simultaneousGesture(TapGesture().onEnded { if app.demo == nil { app.go(.talk(held: false)) } })
            .accessibilityElement().accessibilityLabel("Talk to Cursive").accessibilityAddTraits(.isButton).accessibilityAction { app.go(.talk(held: false)) }
            .at(71, 93, 250, 250)
        HStack {
            if app.demo == nil {
                Button("Settings") { app.go(.settings) }
                Spacer()
                Button("Demo") { app.openDemo() }
            } else {
                Text("Demo · sample data")
                Spacer()
                Button("Close") { app.closeDemo() }
            }
        }
        .text(16).foregroundStyle(mode.muted).buttonStyle(.plain).at(21, 53, 351, 44)

        Pills(names: names, chosen: $chosen, size: 19, padding: 21).at(0, 539, 393, 44, .center)
        if mode.ready {
            HStack(alignment: .top, spacing: 0) {
                ForEach(facts.indices, id: \.self) { i in Fact(value: facts[i].0, label: facts[i].1, centred: true).frame(maxWidth: .infinity) }
            }
            .at(12, 640, 369, 80, .top)
            Button { app.demo == nil ? app.showPlan(Request()) : app.showDemoPlan() } label: {
                HStack(spacing: 10 * k) {
                    Text(app.demo == nil ? "Find a \(app.units.distance(app.suggestion, 1)) \(app.units.short) route" : "Find route").text(23).lineLimit(1)
                    Arrow().stroke(lineWidth: 2.3 * k).frame(width: 24 * k, height: 18 * k)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundStyle(Color(hex: "#074b32")).at(40, 751, 313, 50)
        } else {
            Text("Coming soon").text(23).foregroundStyle(mode.muted).at(40, 660, 313, 50, .center)
        }
    }

    private var facts: [(String?, String)] {
        let u = app.units
        if let d = app.demo { return [("\(d.forecast.now)°F", d.forecast.description), ("\(d.recovery.score)%", "Recovery"), (String(d.week.miles), "This week · mi")] }
        return mode.ask.map { m in
            switch m {
            case .sleep: (app.today.sleep.map { clock(($0 * 60).rounded()) }, app.today.sleep == nil ? "No sleep yet" : "Sleep · h")
            case .resting: (app.today.resting.map { String(Int($0.rounded())) }, app.today.resting == nil ? "No heart rate yet" : "Resting · bpm")
            default: (u.distance(app.today.week, 1), "This week · \(u.short)")
            }
        }
    }
}
