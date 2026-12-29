import SwiftUI

/// A page of its own: a morning's sky running into paper, back at the top, its name, and what it holds in one column.
struct PaperPage<Content: View, Signs: View>: View {
    var title = ""
    /// A line under the name.
    var under: String?
    /// In a sheet the button closes instead of going back.
    var closes = false
    /// What it keeps at hand at the top, beside the way back.
    @ViewBuilder var signs: Signs
    @ViewBuilder var content: Content
    var body: some View {
        ScenePage(tall: 400) { SkyGround() } signs: { BackSign(closes: closes); Spacer(minLength: 0); signs } content: {
            VStack(alignment: .leading, spacing: 0) {
                if !title.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.x4) {
                        PageTitle(title).accessibilityAddTraits(.isHeader)
                        if let under { Text(under).kitType(.secondary).foregroundStyle(Kit.soft) }
                    }
                    .fixedSize(horizontal: false, vertical: true).padding(.bottom, Spacing.x24)
                }
                content
            }
            .foregroundStyle(Kit.ink).buttonStyle(Pressed())
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
        }
    }
}
extension PaperPage where Signs == EmptyView {
    init(title: String = "", under: String? = nil, closes: Bool = false, @ViewBuilder content: () -> Content) {
        self.init(title: title, under: under, closes: closes, signs: { EmptyView() }, content: content)
    }
}
