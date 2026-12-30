import SwiftUI

extension Owner.Way {
    var icon: String { switch self { case .face: "faceid"; case .finger: "touchid"; case .code: "lock.iphone" } }
    /// The iPhone's lock by the name its menu gives it, word for word in every language.
    var lock: String { switch self { case .face: tr("Require Face ID"); case .finger: tr("Require Touch ID"); case .code: tr("Require Passcode") } }
}

/// The iPhone's own lock, and the way to it in three steps. It is the only one: no app can turn it on, nor see whether it is
/// on, so this page says neither.
struct FaceIDPage: View {
    /// They had the lock that Cursive used to have, and hear that it is gone.
    var had = false
    /// In a sheet the button closes; pushed, it goes back.
    var closes = true
    /// The icon as it stands on their Home Screen.
    var icon = "IconArt"
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let way = Owner.way
        PaperPage(title: way.lock, under: under, closes: closes) {
            step(tr("Hold the Cursive icon on the Home Screen")) { held }
            Hairline()
            step(tr("Tap “\(way.lock)”")) { sign(way) }
            Hairline()
            step(tr("Tap it once more to confirm")) { sign(way, done: true) }
            Text(tr("What Cursive shows in notifications and Search is hidden too.")).kitType(.secondary).foregroundStyle(Kit.muted)
                .fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x24)
        }
    }
    private var under: String {
        if !Owner.possible { return tr("Set a passcode on your iPhone first.") }
        return had ? tr("The lock inside Cursive is gone. Use your iPhone’s instead.") : tr("Your iPhone manages this lock.")
    }

    /// A step: its picture, and what to do. At the largest text the words have the whole width.
    private func step(_ words: String, @ViewBuilder _ picture: () -> some View) -> some View {
        let large = type.isAccessibilitySize
        let row = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x24)) : AnyLayout(HStackLayout(spacing: Spacing.x16))
        return row {
            picture().frame(width: 88, alignment: large ? .leading : .center).accessibilityHidden(true)
            Whole(words).kitType(.text, 550).lineHeight(.text).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Spacing.x16).frame(minHeight: 140)
    }
    private var held: some View {
        Image(icon).resizable().interpolation(.high).frame(width: 64, height: 64)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "hand.tap").font(.system(size: 16, weight: .medium)).foregroundStyle(Kit.ink)
                    .frame(width: 32, height: 32).background(Circle().fill(Kit.paper)).overlay(Circle().strokeBorder(Kit.line)).padding([.bottom, .trailing], -Spacing.x12)
            }
    }
    private func sign(_ way: Owner.Way, done: Bool = false) -> some View {
        Image(systemName: way.icon).font(.system(size: 44, weight: .light)).foregroundStyle(done ? Kit.accent : Kit.ink)
            .overlay(alignment: .bottomTrailing) {
                if done { Image(systemName: "checkmark.circle.fill").font(.system(size: 22, weight: .medium)).foregroundStyle(Kit.onAccent, Kit.accent).background(Circle().fill(Kit.paper).frame(width: 28, height: 28)).padding([.bottom, .trailing], -Spacing.x8) }
            }
    }
}

/// The line that opens it, for a page of settings.
struct FaceIDRow: View {
    var tall: CGFloat = 56
    @State private var open = false
    var body: some View {
        let way = Owner.way
        Button { open = true } label: { SignLine(way.icon, way.lock, tall: tall) }.accessibilityIdentifier("faceIDRow")
            .kitSheet(isPresented: $open) { FaceIDPage() }
    }
}
