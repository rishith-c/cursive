import SwiftUI

/// Miles or kilometres, Fahrenheit or Celsius. Until one is tapped both are as the phone's region has them, and the button at
/// the foot goes back to that.
struct UnitsPage: View {
    var body: some View {
        let chosen = Measuring.choice, miles = Measuring.units == .miles, warm = Measuring.fahrenheit
        PaperPage(title: tr("Units"), under: tr("Defaults follow your iPhone region.")) {
            PartHead(tr("Distance")).padding(.top, Spacing.x8).padding(.bottom, Spacing.x8)
            UnitLine(name: tr("Miles"), on: miles) { Measuring.choose(distance: .miles) }.accessibilityIdentifier("miles")
            Hairline()
            UnitLine(name: tr("Kilometers"), on: !miles) { Measuring.choose(distance: .kilometers) }.accessibilityIdentifier("kilometers")
            PartHead(tr("Temperature")).padding(.top, Spacing.x32).padding(.bottom, Spacing.x8)
            UnitLine(name: tr("Fahrenheit"), on: warm) { Measuring.choose(temperature: .fahrenheit) }.accessibilityIdentifier("fahrenheit")
            Hairline()
            UnitLine(name: tr("Celsius"), on: !warm) { Measuring.choose(temperature: .celsius) }.accessibilityIdentifier("celsius")
        }
        .actionBar {} main: {
            KitButton(text: tr("Use region settings"), style: .clear, enabled: chosen != Measuring.Choice()) {
                Haptics.play(.tick); Measuring.choose(distance: .automatic); Measuring.choose(temperature: .automatic)
            }
        }
    }
}

/// One of the two to choose from, and the tick on the one that counts.
private struct UnitLine: View {
    var name: String, on: Bool
    var pick: () -> Void
    var body: some View {
        Button { if !on { Haptics.play(.tick); pick() } } label: {
            HStack(spacing: Spacing.x12) {
                Whole(name).kitType(.text, on ? 610 : 450)
                Spacer(minLength: 0)
                if on { Image(systemName: "checkmark").font(.system(size: 17, weight: .semibold)).foregroundStyle(Kit.accent).accessibilityHidden(true) }
            }
            .multilineTextAlignment(.leading).padding(.vertical, Spacing.x12).frame(maxWidth: .infinity, minHeight: 60, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(Pressed()).accessibilityAddTraits(on ? .isSelected : [])
    }
}
