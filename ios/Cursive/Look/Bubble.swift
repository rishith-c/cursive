import SwiftUI

/// What someone said in a chat: yours in ink on the right, theirs on the grey of a control. Not a button.
struct Bubble: View {
    var text: String, mine: Bool
    var body: some View {
        Text(text).kitType(.text).lineHeight(.text).foregroundStyle(mine ? Kit.paper : Kit.ink)
            .padding(.horizontal, Spacing.x16).padding(.vertical, Spacing.x8)
            .background(mine ? Kit.ink : Kit.control, in: .rect(cornerRadius: 20, style: .continuous))
    }
}
