import SwiftUI

/// Miles or kilometres, Fahrenheit or Celsius. Automatic says beside it what it means on this phone.
struct UnitsPage: View {
    var body: some View {
        let chosen = Measuring.choice, own = Measuring.Choice(), region = Measuring.region
        let miles: Measuring.Distance = own.system(in: region) == .metric ? .kilometers : .miles
        let warm: Measuring.Temperature = own.fahrenheit(in: region) ? .fahrenheit : .celsius
        PaperPage(title: tr("Units")) {
            PartHead(tr("Distance"))
            ForEach(Measuring.Distance.allCases, id: \.self) { d in
                UnitLine(name: d.name, means: d == .automatic ? miles.name : nil, on: d == chosen.distance) { Measuring.choose(distance: d) }.accessibilityIdentifier("distance.\(d.rawValue)")
            }
            PartHead(tr("Temperature")).padding(.top, Spacing.x32)
            ForEach(Measuring.Temperature.allCases, id: \.self) { t in
                UnitLine(name: t.name, means: t == .automatic ? warm.name : nil, on: t == chosen.temperature) { Measuring.choose(temperature: t) }.accessibilityIdentifier("temperature.\(t.rawValue)")
            }
        }
    }
}

/// One of the units to choose: its name, for Automatic also what it means, and a tick on the chosen one. As in `Languages`.
private struct UnitLine: View {
    var name: String, means: String?, on: Bool
    var pick: () -> Void
    @Environment(\.dynamicTypeSize) private var type
    private var word: some View { Whole(name).kitType(.text, on ? 700 : 500).foregroundStyle(on ? Kit.accent : Kit.ink) }
    @ViewBuilder private var meaning: some View { if let means { Text(means).kitType(.secondary).foregroundStyle(Kit.muted) } }
    var body: some View {
        let large = type.isAccessibilitySize
        Button { Haptics.play(.tick); pick() } label: {
            HStack(spacing: Spacing.x12) {
                if large { VStack(alignment: .leading, spacing: 0) { word; meaning } } else { word }
                Spacer(minLength: 0)
                if !large { meaning }
                if on { Image(systemName: "checkmark").font(.system(size: 17, weight: .semibold)).foregroundStyle(Kit.accent).accessibilityHidden(true) }
            }
            .multilineTextAlignment(.leading).padding(.vertical, Spacing.x12).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .overlay(alignment: .bottom) { Hairline() }.contentShape(.rect)
        }
        .buttonStyle(Pressed()).accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

extension Measuring.Distance {
    var name: String { switch self { case .automatic: tr("Automatic"); case .miles: tr("Miles"); case .kilometers: tr("Kilometers") } }
}
extension Measuring.Temperature {
    var name: String { switch self { case .automatic: tr("Automatic"); case .fahrenheit: tr("Fahrenheit"); case .celsius: tr("Celsius") } }
}
