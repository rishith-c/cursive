import SwiftUI

/// The privacy policy or the terms, from the same text the website is made of (`scripts/web.py`): "# " starts a
/// heading, "- " a point, anything else is a paragraph.
struct WordsPage: View {
    enum Page: String, Identifiable { case privacy, terms; var id: String { rawValue }
        var title: String { self == .privacy ? tr("Privacy") : tr("Terms") }
        var lines: [String] {
            guard let url = Bundle.main.url(forResource: rawValue, withExtension: "txt") ?? Bundle.main.url(forResource: rawValue, withExtension: "txt", subdirectory: "Words"),
                  let s = try? String(contentsOf: url, encoding: .utf8) else { return [] }
            return s.split(separator: "\n").map(String.init)
        }
    }
    var page: Page
    /// In a sheet the button closes; pushed, it goes back.
    var closes = true

    var body: some View {
        PaperPage(title: page.title, closes: closes) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(page.lines.enumerated()), id: \.offset) { _, line in
                    if line.hasPrefix("# ") {
                        Text(line.dropFirst(2)).kitType(.heading).foregroundStyle(Kit.ink).padding(.top, Spacing.x32).padding(.bottom, Spacing.x8).accessibilityAddTraits(.isHeader)
                    } else if line.hasPrefix("- ") {
                        HStack(alignment: .firstTextBaseline, spacing: Spacing.x12) {
                            Circle().fill(Kit.ink).frame(width: 4, height: 4).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 5 }.accessibilityHidden(true)
                            words(String(line.dropFirst(2)))
                        }
                    } else { words(line) }
                }
            }
            // These words are English in every language.
            .frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .leftToRight)
        }
    }
    private func words(_ s: String) -> some View {
        Text(s).kitType(.text).lineHeight(.text).foregroundStyle(Kit.ink.opacity(0.82)).fixedSize(horizontal: false, vertical: true).padding(.bottom, Spacing.x12).textSelection(.enabled)
    }
}
