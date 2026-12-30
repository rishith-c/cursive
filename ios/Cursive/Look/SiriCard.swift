import SwiftUI

/// Siri's answer as a card: one large number and a line under it. What it is about stands over it in Siri's own words. iOS
/// draws it on its own ground, light or dark, so its ink is the system's.
struct SiriCard: View {
    var answer: SiriAnswer
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x4) {
            Text(answer.number).font(Kit.font("Manrope", 40, 720, .largeTitle)).tracking(-1.4).monospacedDigit().lineLimit(2).minimumScaleFactor(0.6)
            if !answer.under.isEmpty { Text(answer.under).kitType(.secondary).foregroundStyle(.secondary) }
        }
        .foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(Spacing.x16)
        .accessibilityElement(children: .combine)
        // iOS draws it in a program of its own, which does not know the language chosen in the app.
        .environment(\.locale, Tongue.locale).environment(\.layoutDirection, Tongue.rightToLeft ? .rightToLeft : .leftToRight)
    }
}
