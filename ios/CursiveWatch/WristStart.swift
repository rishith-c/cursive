import SwiftUI

/// What can be started from the wrist: the next plan, the four sports, then the person's own workouts. One tap starts it.
struct WristStart: View {
    var run: WristRun
    var body: some View {
        let shelf = run.shelves.shelf
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x8) {
                if let going = shelf.plan(at: .now) {
                    StartRow(icon: "sun.horizon", sky: Self.dawn, title: going.name, note: going.date.formatted(.dateTime.weekday(.abbreviated).hour().minute())) { run.start(going) }
                }
                ForEach(OutingKind.allCases, id: \.self) { kind in
                    StartRow(icon: kind.icon, sky: kind.sky, title: kind.name) { run.start(Workout(kind: kind)) }
                }
                // An open one is a sport from above.
                ForEach(Array(shelf.workouts.filter { $0.aim != .open || $0.loop != nil }.enumerated()), id: \.offset) { _, w in
                    StartRow(icon: w.kind.icon, sky: w.kind.sky, title: w.title(shelf.units), note: w.name == nil ? nil : w.whole?.written(shelf.units)) { run.start(w) }
                }
            }
            .padding(.horizontal, Spacing.x8)
        }
        .top(Text(tr("Start")))
    }
    private static let dawn = [0x38698E, 0x7FA8BD, 0xDDB9BC].map(Wrist.colour)
}

struct StartRow: View {
    var icon: String, sky: [Color], title: String
    var note: String?
    var start: () -> Void
    var body: some View {
        Button(action: start) {
            HStack(spacing: Spacing.x12) {
                Image(systemName: icon).font(.system(size: 23 * Wrist.scale, weight: .medium)).foregroundStyle(.white)
                    .frame(width: 49 * Wrist.scale, height: 49 * Wrist.scale)
                    .background(LinearGradient(colors: sky, startPoint: .top, endPoint: .bottom), in: .circle).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: title).font(Wrist.words(note == nil ? 22 : 18)).lineLimit(2).minimumScaleFactor(0.7)
                    if let note { Text(verbatim: note).font(Wrist.words(14, 540)).foregroundStyle(Wrist.quiet) }
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: max(44, 56 * Wrist.scale)).contentShape(.rect)
        }
        .buttonStyle(Quiet()).accessibilityElement(children: .combine)
    }
    private struct Quiet: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.6 : 1) }
    }
}

/// Until the phone has said that Cursive is paid for.
struct WristClosed: View {
    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.x16) {
                Image(systemName: "iphone").font(.system(size: 40 * Wrist.scale)).foregroundStyle(Wrist.sea).accessibilityHidden(true)
                Text(tr("Open Cursive on your iPhone")).font(Wrist.words(20)).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).padding(.top, Spacing.x24).padding(.horizontal, Spacing.x8)
        }
    }
}

/// The sensors are waking, or the phone is about to say what it has begun.
struct WristStarting: View {
    var run: WristRun
    var body: some View {
        VStack(spacing: Spacing.x16) {
            ProgressView().tint(Wrist.sea).frame(maxHeight: .infinity)
            Button(tr("Cancel"), action: run.cancel).buttonStyle(WideButton())
        }
        .padding(.horizontal, Spacing.x8)
    }
}
