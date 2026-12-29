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
        PaperPage(title: tr("About"), under: "Cursive \(About.version)") {
            SignGroup {
                if let url = URL(string: About.support), !About.support.isEmpty { link("questionmark.circle", tr("Support"), url) }
                if let url = URL(string: About.privacy), !About.privacy.isEmpty { link("checkmark.shield", tr("Privacy policy"), url) }
            }

            part(tr("Places and maps")) {
                credit(tr("© OpenStreetMap contributors. Places and paths from OpenStreetMap, under the Open Database License."))
                credit(tr("Search, addresses, Look Around and directions from Apple Maps."))
                link("map", tr("OpenStreetMap copyright"), URL(string: "https://www.openstreetmap.org/copyright")!)
            }
            part(tr("Land")) {
                credit("\(Relief.credit). \(Aerial.credit). " + tr("Shaded on this phone."))
                // Several countries' surveys ask to be named wherever their heights are used; this is the whole list of them.
                link("mountain.2", tr("Elevation data sources"), URL(string: "https://github.com/tilezen/joerd/blob/master/docs/attribution.md")!)
            }
            part(tr("Weather")) {
                credit(tr("Forecasts from Apple Weather."))
                if let weatherLegal { link("cloud.sun", tr("Weather data sources"), weatherLegal) }
            }
            part(tr("Photos")) {
                credit(tr("Place photos come from Wikimedia Commons. Tap the small i on a photo to see who took it, its licence and the original."))
            }
            part(tr("Type##the fonts")) { credit(tr("Inter and Manrope, under the SIL Open Font License 1.1.")) }
        }
        .task { weatherLegal = try? await WeatherService.shared.attribution.legalPageURL }
    }

    private func part(_ name: String, @ViewBuilder _ what: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) { PartHead(name); what() }.padding(.top, Spacing.x16)
    }
    private func credit(_ s: String) -> some View {
        Text(s).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).padding(.bottom, Spacing.x8)
    }
    private func link(_ icon: String, _ title: String, _ url: URL, under: String? = nil) -> some View {
        Link(destination: url) { SignLine(icon, title, under: under, end: .outside, tall: 56) }
    }
}
