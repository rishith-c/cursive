import Foundation
import Observation
import Synchronization

/// Miles or kilometres, Fahrenheit or Celsius: as the phone's region has it, or as someone chose in Settings. Read from any
/// thread. A page that reads it is drawn again when the choice changes, so every number on it changes at once.
enum Measuring {
    enum Distance: String, CaseIterable, Sendable { case automatic, miles, kilometers }
    enum Temperature: String, CaseIterable, Sendable { case automatic, fahrenheit, celsius }

    /// What was chosen, and what follows from it in a region. It keeps nothing, so a test can ask for any region.
    struct Choice: Equatable, Sendable {
        var distance = Distance.automatic, temperature = Temperature.automatic
        func system(in region: Locale.MeasurementSystem) -> Locale.MeasurementSystem {
            switch distance {
            case .automatic: region
            // Britain goes by miles and keeps its metres of height. Everywhere else miles come with feet.
            case .miles: region == .uk ? .uk : .us
            case .kilometers: .metric
            }
        }
        func fahrenheit(in region: Locale.MeasurementSystem) -> Bool {
            switch temperature { case .automatic: region == .us; case .fahrenheit: true; case .celsius: false }
        }
    }

    // MARK: What it is now

    /// For distance, height, wind and pace.
    static var system: Locale.MeasurementSystem { choice.system(in: region) }
    static var fahrenheit: Bool { choice.fahrenheit(in: region) }
    /// Of a distance, a pace and a speed.
    static var units: Units { units(system) }
    static func units(_ system: Locale.MeasurementSystem) -> Units { system == .metric ? .kilometres : .miles }
    /// Of a height: feet with American miles, metres with British ones.
    static var heights: Units { heights(system) }
    static func heights(_ system: Locale.MeasurementSystem) -> Units { system == .us ? .miles : .kilometres }
    /// "Miles, °F", as Settings says it beside "Units".
    static var words: String { (units == .miles ? tr("Miles") : tr("Kilometers")) + Tongue.comma + degree(fahrenheit) }
    static func degree(_ fahrenheit: Bool) -> String { fahrenheit ? "°F" : "°C" }
    /// What this phone is set to.
    static var region: Locale.MeasurementSystem { Locale.current.measurementSystem }

    // MARK: The choice

    static var choice: Choice { kept.choice }
    @MainActor static func choose(distance: Distance) {
        guard distance != choice.distance else { return }
        UserDefaults.standard.set(distance.rawValue, forKey: distanceKey)
        change(to: Choice(distance: distance, temperature: choice.temperature))
    }
    @MainActor static func choose(temperature: Temperature) {
        guard temperature != choice.temperature else { return }
        UserDefaults.standard.set(temperature.rawValue, forKey: temperatureKey)
        change(to: Choice(distance: choice.distance, temperature: temperature))
    }
    @MainActor private static func change(to new: Choice) {
        kept.set(new); Tongue.refresh()
        NotificationCenter.default.post(name: changed, object: nil)
    }
    /// Sent after every change, for what is no page: the outing under way and its card.
    static let changed = Notification.Name("cursive.measuring")
    static let distanceKey = "unitsDistance", temperatureKey = "unitsTemperature"
    static func read(_ store: UserDefaults) -> Choice {
        Choice(distance: store.string(forKey: distanceKey).flatMap(Distance.init) ?? .automatic,
               temperature: store.string(forKey: temperatureKey).flatMap(Temperature.init) ?? .automatic)
    }

    private static let kept = Kept()
    /// As an `@Observable` class, but for every thread: a widget's text and a background task read it too.
    private final class Kept: Observable, Sendable {
        private let value: Mutex<Choice>
        private let readers = ObservationRegistrar()
        init() {
            value = Mutex(Measuring.first)
            // The phone's own region was changed while the app was open.
            NotificationCenter.default.addObserver(forName: NSLocale.currentLocaleDidChangeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { Measuring.change(to: Measuring.choice) } }
        }
        var choice: Choice { readers.access(self, keyPath: \.choice); return value.withLock { $0 } }
        func set(_ new: Choice) { readers.withMutation(of: self, keyPath: \.choice) { value.withLock { $0 = new } } }
    }
    private static var first: Choice {
        var c = read(.standard)
        #if DEBUG
        // -units metric or us, -celsius, -fahrenheit: for this start only.
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-units"), i + 1 < args.count { c.distance = args[i + 1] == "metric" ? .kilometers : .miles }
        if args.contains("-celsius") { c.temperature = .celsius } else if args.contains("-fahrenheit") { c.temperature = .fahrenheit }
        #endif
        return c
    }
}
