import SwiftUI
import WeatherKit

/// Where the support and privacy pages are: docs/web, on Vercel (project cursive-app). The release check
/// (`scripts/release-check.sh`) fails unless both are https addresses.
enum About {
    static let support = "https://gocursive.vercel.app/support.html"
    static let privacy = "https://gocursive.vercel.app/privacy.html"
    static var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }
}

/// Credits and the version: whose maps, land, weather, photos and type the app shows, and under which licence.
struct AboutPage: View {
    /// Apple asks for its Weather mark's legal page next to forecasts made with WeatherKit.
    @State private var weatherLegal: URL?

    var body: some View {
        HeroPage(title: "About") {
            VStack(alignment: .leading, spacing: 0) {
                fact("Version", About.version)
                if let url = URL(string: About.support), !About.support.isEmpty { link("Support", url) }
                if let url = URL(string: About.privacy), !About.privacy.isEmpty { link("Privacy policy", url) }

                heading("Places and maps")
                credit("© OpenStreetMap contributors. Places and paths from OpenStreetMap, under the Open Database License.")
                link("OpenStreetMap copyright", URL(string: "https://www.openstreetmap.org/copyright")!)
                credit("Search, addresses, Look Around and directions from Apple Maps.")

                heading("Land")
                credit("\(Relief.credit). Shaded on this phone.")

                heading("Weather")
                credit("Forecasts from Apple Weather.")
                if let weatherLegal { link("Weather data sources", weatherLegal) }

                heading("Photos")
                credit("Place photos come from Wikimedia Commons. Each one shows its author and licence under it, and links to its page.")
                credit("The sky on Discover: \u{201C}Warm Clouds\u{201D} by Chaste Fabrice, CC BY-SA 4.0, Wikimedia Commons.")
                ForEach(SkyPhotos.all, id: \.file) { s in
                    if let page = s.page { link("\(s.credit ?? ""), Unsplash License", page) }
                }

                heading("Type")
                credit("Inter and Manrope, under the SIL Open Font License 1.1.")
            }
            .kitType(.text).foregroundStyle(Kit.ink)
        }
        .task { weatherLegal = try? await WeatherService.shared.attribution.legalPageURL }
    }

    private func heading(_ s: String) -> some View {
        Text(s).kitType(.heading).padding(.top, Spacing.section).padding(.bottom, Spacing.x8)
    }
    private func credit(_ s: String) -> some View {
        Text(s).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).padding(.bottom, Spacing.x8)
    }
    private func fact(_ name: String, _ value: String) -> some View {
        HStack { Text(name); Spacer(minLength: Spacing.x12); Text(value).foregroundStyle(Kit.muted) }
            .frame(minHeight: Spacing.rowHeight).overlay(alignment: .bottom) { Hairline() }
            .accessibilityElement(children: .combine)
    }
    private func link(_ title: String, _ url: URL) -> some View {
        Link(destination: url) {
            HStack {
                Text(title).kitType(.text).multilineTextAlignment(.leading)
                Spacer(minLength: Spacing.x12)
                Image(systemName: "arrow.up.right").font(Kit.inter(15, 500)).accessibilityHidden(true)
            }
            .frame(minHeight: Spacing.rowHeight).contentShape(.rect)
            .overlay(alignment: .bottom) { Hairline() }
        }
        .buttonStyle(Pressed())
    }
}
