import SwiftUI
import WeatherKit

/// Whose weather it is, as Apple asks: its mark, which opens the page of its sources. Test builds ask Open-Meteo.
struct WeatherMark: View {
    /// The weather's own page, where a test build says whose it is.
    var named = false
    @State private var apple: WeatherAttribution?
    var body: some View {
        Group {
            #if DEBUG
            if named { Link(destination: URL(string: "https://open-meteo.com/")!) { Text("Open-Meteo").kitType(.fine).foregroundStyle(Kit.muted).target() } }
            #else
            if let apple {
                Link(destination: apple.legalPageURL) {
                    AsyncImage(url: apple.combinedMarkLightURL) { $0.resizable().scaledToFit() } placeholder: { Text(verbatim: "Apple Weather").kitType(.fine).foregroundStyle(Kit.muted) }
                        .frame(height: 13).target()
                }
                .accessibilityLabel(tr("Apple Weather, weather data sources"))
            }
            #endif
        }
        .accessibilityIdentifier("weatherMark")
        #if !DEBUG
        .task { apple = try? await WeatherService.shared.attribution }
        #endif
    }
}

extension Gem {
    /// Where it stands, for its land.
    var spot: Point { Point(lat: candidate.latitude, lon: candidate.longitude) }
}

private extension View {
    func target() -> some View { frame(minHeight: 44).contentShape([.interaction, .accessibility], .rect) }
}
