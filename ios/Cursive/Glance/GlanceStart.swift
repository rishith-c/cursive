import AppIntents
import SwiftUI
import WidgetKit

/// Four signs that each start a workout: run, walk, hike and ride. On the Lock Screen one of them, chosen by the person.
struct GlanceStart: View {
    /// Not paid for: it asks to open the app, like the others.
    var open = true
    var size: Glances.Size, sport = "run"
    @Environment(\.glanceWay) private var way
    @Environment(\.glanceLook) private var look
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let big = type.isAccessibilitySize
        if !open { GlanceBlank(kind: .start, why: .closed, size: size) }
        else if size == .disc {
            Image(systemName: Glances.sign(sport)).glanceSign(big ? 46 : 39).foregroundStyle(GlanceInk(look, way).ink).widgetAccentable().frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .ignore).accessibilityLabel(Glances.sport(sport)).accessibilityHint(tr("Start a workout"))
        } else {
            VStack(spacing: 0) { HStack(spacing: 0) { cell("run", big); cell("walk", big) }; HStack(spacing: 0) { cell("hike", big); cell("ride", big) } }.padding(16)
        }
    }
    /// Its whole quarter is the button.
    private func cell(_ sport: String, _ big: Bool) -> some View {
        let ink = GlanceInk(look, way)
        return Button(intent: OpenFromGlance(.start(sport))) {
            GeometryReader { g in
                let x = g.size.width / 2, y = g.size.height / 2
                GlanceSpots {
                    Image(systemName: Glances.sign(sport)).glanceSign(big ? 41 : 30).foregroundStyle(way == .stand ? ink.blue : ink.ink).widgetAccentable().put(x, big ? y : y - 9, .center)
                    if !big { Text(verbatim: Glances.sport(sport)).glanceText(13, 600).foregroundStyle(ink.ink).lineLimit(1).minimumScaleFactor(0.65).put(x, y + 16, .center, room: g.size.width - 4) }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Glances.sport(sport)).accessibilityHint(tr("Start a workout"))
    }
}
