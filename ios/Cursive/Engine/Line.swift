import Foundation

/// What a card and a row say about a gem: facts only, never a sentence repeating its name.
enum Line {
    /// "Peak · 28 min · 21 mi · 2,572 ft high".
    @MainActor static func facts(_ gem: Gem) -> String {
        [gem.kind.name, gem.reach, gem.height.map { tr("\($0) high") } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The place page's line, from facts only: how high, and which way to face when the hour offered is within an hour
    /// of sunrise or sunset. Nil when there is nothing true to add.
    static func why(_ gem: Gem, sky: SkyCall?) -> String? {
        guard let height = gem.height, [.peak, .view].contains(gem.kind) else { return nil }
        let first = sky.map { $0.chance != .poor } ?? false ? tr("At \(height), the top can sit above low cloud.") : tr("The top is \(height) high.")
        guard let hour = sky?.hour else { return first }
        func near(_ d: Date?) -> Bool { d.map { abs($0.timeIntervalSince(hour)) <= 3600 } ?? false }
        if near(Sun.rise(on: hour, lat: gem.coordinate.latitude, lon: gem.coordinate.longitude)) { return first + " " + tr("Face east for the sunrise.") }
        if near(Sun.set(on: hour, lat: gem.coordinate.latitude, lon: gem.coordinate.longitude)) { return first + " " + tr("Face west for the sunset.") }
        return first
    }
}
