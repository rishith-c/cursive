import MapKit
import SwiftUI

/// The app somebody drives with. Only the place goes along, never where the person is: a maps app knows that itself.
@MainActor enum Maps: CaseIterable {
    case apple, google
    var name: String { switch self { case .apple: tr("Apple Maps"); case .google: "Google Maps" } }

    /// `item` is the place as Apple knows it, with its entrance, where it came from there.
    func open(_ gem: Gem, _ item: MKMapItem?) {
        switch self {
        case .apple:
            let place = item ?? {
                let i = MKMapItem(location: Entrance.known(gem), address: nil)
                i.name = gem.name
                return i
            }()
            place.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
        case .google:
            // The very spot the drive on the page was measured to, so both say the same.
            let end = (item?.location ?? Entrance.known(gem)).coordinate
            UIApplication.shared.open(Self.google(end.latitude, end.longitude))
        }
    }
    /// Opens Google Maps where it is on the phone, its website where it is not.
    nonisolated static func google(_ lat: Double, _ lon: Double) -> URL {
        var c = URLComponents(string: "https://www.google.com/maps/dir/")!
        let digits = FloatingPointFormatStyle<Double>(locale: Locale(identifier: "en_US_POSIX")).precision(.fractionLength(0...6)).grouping(.never)
        c.queryItems = [.init(name: "api", value: "1"), .init(name: "destination", value: "\(digits.format(lat)),\(digits.format(lon))")]
        return c.url!
    }
}

extension View {
    /// Asks which maps app shows the way, then opens it there.
    func directions(_ asks: Binding<Bool>, to gem: Gem, _ finder: Finder) -> some View {
        confirmationDialog(tr("Directions"), isPresented: asks, titleVisibility: .visible) {
            ForEach(Maps.allCases, id: \.self) { m in Button(m.name) { m.open(gem, finder.engine.item(of: gem)) }.accessibilityIdentifier("maps.\(m)") }
        }
    }
}

/// A small action in a line of the page: a sign and a word with a hairline round them.
struct PaperPill: View {
    var icon: String, text: String
    var action: () -> Void
    var body: some View {
        Button { Haptics.play(.tick); action() } label: {
            HStack(spacing: Spacing.x8) {
                Image(systemName: icon).font(.system(size: 15, weight: .semibold)).accessibilityHidden(true)
                Text(text).kitType(.secondary, 620).lineLimit(1).minimumScaleFactor(0.6)
            }
            .foregroundStyle(Kit.ink).padding(.horizontal, Spacing.x16).frame(minHeight: 44)
            .background(Capsule().fill(Kit.paper.opacity(0.7))).overlay(Capsule().strokeBorder(Kit.ink.opacity(0.14)))
            .contentShape([.interaction, .accessibility], .capsule)
        }
        .buttonStyle(Pressed())
    }
}
