import SwiftUI

/// One of several, chosen: a ring, filled with a check once it is.
struct Check: View {
    var on: Bool
    var body: some View {
        Circle().strokeBorder(on ? Kit.accent : Kit.icon, lineWidth: 1.5).background(Circle().fill(on ? Kit.accent : .clear)).frame(width: 24, height: 24)
            .overlay { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Kit.onAccent).opacity(on ? 1 : 0) }
            .accessibilityHidden(true)
    }
}

/// A small sign to tap, with nothing round it.
struct Sign: View {
    var icon: String, name: String
    var action: () -> Void
    init(_ icon: String, _ name: String, action: @escaping () -> Void) { self.icon = icon; self.name = name; self.action = action }
    var body: some View {
        Button(action: action) { Image(systemName: icon).font(Kit.inter(17, 400)).foregroundStyle(Kit.ink).frame(width: 44, height: 44).contentShape([.interaction, .accessibility], .rect) }
            .buttonStyle(Pressed()).accessibilityLabel(name)
    }
}
