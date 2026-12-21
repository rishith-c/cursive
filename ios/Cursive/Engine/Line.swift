import Foundation

/// What a card and a row say about a gem: facts only, never a sentence repeating its name.
enum Line {
    /// "Peak · 13 mi · 2,572 ft high".
    static func facts(_ gem: Gem) -> String {
        let noun = gem.kind.noun
        return [noun.prefix(1).uppercased() + noun.dropFirst(), gem.distance, gem.height.map { "\($0) high" }].compactMap { $0 }.joined(separator: " · ")
    }

    /// The place page's line, from facts only: how high, and which way to face when the hour offered is within an hour
    /// of sunrise or sunset. Nil when there is nothing true to add.
    static func why(_ gem: Gem, sky: SkyCall?) -> String? {
        guard let height = gem.height, [.peak, .view].contains(gem.kind) else { return nil }
        let first = sky.map { $0.chance != .poor } ?? false ? "At \(height), the top can sit above low cloud." : "The top is \(height) high."
        guard let hour = sky?.hour else { return first }
        func near(_ d: Date?) -> Bool { d.map { abs($0.timeIntervalSince(hour)) <= 3600 } ?? false }
        if near(Sun.rise(on: hour, lat: gem.coordinate.latitude, lon: gem.coordinate.longitude)) { return first + " Face east for the sunrise." }
        if near(Sun.set(on: hour, lat: gem.coordinate.latitude, lon: gem.coordinate.longitude)) { return first + " Face west for the sunset." }
        return first
    }
}
