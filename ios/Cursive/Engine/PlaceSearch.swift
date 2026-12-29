import CoreLocation
import MapKit
import Observation

/// Any place by its name while it is typed: our own places first, which forgive a slip, then Apple's maps for the rest of the
/// world, and towns. What is typed goes to those two only; it is neither kept nor logged.
@MainActor @Observable final class PlaceSearch: NSObject, MKLocalSearchCompleterDelegate {
    struct Hit: Identifiable, Equatable, Sendable {
        enum What: Equatable, Sendable { case ours(Gem), maps, town(Towns.Town) }
        var what: What
        var name: String
        /// Where it is, as it stands under its name: "CA", "San Francisco, CA", "Portugal".
        var place = ""
        /// How sure our server is that this is meant when the name is spelt otherwise, 0 to 1.
        var score = 1.0
        var id: String
        /// Within a day's drive, or its distance is not known.
        var near: Bool { if case .ours(let g) = what { g.candidate.metres < 500_000 } else { true } }
    }
    private(set) var hits: [Hit] = []
    /// Nobody could be asked: there is no connection.
    private(set) var failed = false
    /// Everyone asked has answered what is typed now.
    private(set) var settled = true

    @ObservationIgnored private let sights = MKLocalSearchCompleter()
    @ObservationIgnored private let lands = MKLocalSearchCompleter()
    @ObservationIgnored private let cities = MKLocalSearchCompleter()
    @ObservationIgnored private(set) var asked = ""
    @ObservationIgnored private var here: CLLocation?
    @ObservationIgnored private var job: Task<Void, Never>?
    @ObservationIgnored private var ours: [Hit] = []
    @ObservationIgnored private var maps: [[Hit]] = [[], []]
    @ObservationIgnored private var towns: [Hit] = []
    @ObservationIgnored private var found: [String: MKLocalSearchCompletion] = [:]
    @ObservationIgnored private var waiting: Set<String> = []
    @ObservationIgnored private var refused: Set<String> = []

    /// Outdoors only: this is for going out, not for eating or errands.
    static let worth: [MKPointOfInterestCategory] = {
        var all: [MKPointOfInterestCategory] = [.beach, .park, .nationalPark, .nationalMonument, .hiking, .campground, .castle, .fortress, .landmark, .kayaking, .surfing, .swimming, .rockClimbing, .skiing]
        if #available(iOS 27, *) { all.append(.scenicView) }
        return all
    }()

    override init() {
        super.init()
        sights.resultTypes = .pointOfInterest
        sights.pointOfInterestFilter = MKPointOfInterestFilter(including: Self.worth)
        lands.resultTypes = .physicalFeature
        cities.resultTypes = .address
        cities.addressFilter = MKAddressFilter(including: [.locality, .subAdministrativeArea, .administrativeArea, .country])
        for c in [sights, lands, cities] { c.delegate = self }
    }

    /// The near ones come first.
    func start(from here: CLLocation?) {
        self.here = here
        guard let here else { return }
        for c in [sights, lands] { c.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: 300_000, longitudinalMeters: 300_000) }
    }

    func ask(_ typed: String) {
        let typed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard typed != asked else { return }
        asked = typed; job?.cancel(); failed = false; refused = []
        // One letter says nothing yet, one sign of Chinese or Japanese does.
        guard typed.count > 1 || typed.first.map({ $0.unicodeScalars.contains { $0.value > 0x2E80 } }) == true else {
            for c in [sights, lands, cities] { c.cancel() }
            ours = []; maps = [[], []]; towns = []; hits = []; waiting = []; settled = true
            return
        }
        waiting = ["ours", "sights", "lands", "cities"]; settled = false
        #if DEBUG
        // Pictures and tests on the fixed places ask nobody else.
        if PlacesAPI.fixture != nil || Dump.args.contains("-offline") { waiting = ["ours"]; if Dump.args.contains("-offline") { refused = ["sights", "lands", "cities"] } }
        #endif
        if waiting.count > 1 { sights.ask(typed); lands.ask(Self.whole(typed)); cities.ask(typed) }
        // What was found for the letters before and still goes with these stays until the new answers are here.
        show()
        job = Task {
            // Not at every letter: when the typing rests for a moment.
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            // Where to look first, to about ten kilometres; how far each is, is worked out on the phone.
            let near = here.map { (lat: ($0.coordinate.latitude * 10).rounded() / 10, lon: ($0.coordinate.longitude * 10).rounded() / 10) }
            do {
                let rows = try await PlacesAPI.live.search(.init(q: typed, near_lat: near?.lat, near_lon: near?.lon, radius_km: 500, lim: 12))
                guard !Task.isCancelled else { return }
                ours = rows.map { hit($0) }; heard("ours")
            } catch { if !Task.isCancelled { ours = []; refused.insert("ours"); heard("ours") } }
        }
    }

    private func hit(_ row: PlaceRow) -> Hit {
        var gem = Feed.gem(row)
        gem.candidate.metres = here.map { CLLocation(latitude: row.lat, longitude: row.lon).distance(from: $0) } ?? Candidate.unmeasured
        return Hit(what: .ours(gem), name: gem.name, place: row.region.map { String($0.split(separator: "-").last ?? "") } ?? "", score: row.score ?? 1, id: row.id)
    }

    /// Apple's own thing behind a row of its maps.
    func completion(_ hit: Hit) -> MKLocalSearchCompletion? { found[hit.id] }

    // MARK: Answers

    private func heard(_ who: String) {
        waiting.remove(who)
        settled = waiting.isEmpty
        failed = settled && refused.count == 4
        show()
    }
    private func show() {
        let both = zip(maps[0].map(Optional.some) + Array(repeating: nil, count: maps[1].count), maps[1].map(Optional.some) + Array(repeating: nil, count: maps[0].count)).flatMap { [$1, $0] }.compactMap { $0 }
        let new = Self.merged(asked, ours: ours, maps: both, towns: towns)
        if new != hits { hits = new }
    }
    private func hear(_ c: ObjectIdentifier, refused no: Bool) {
        guard !asked.isEmpty, let (who, from) = [("sights", sights), ("lands", lands), ("cities", cities)].first(where: { ObjectIdentifier($0.1) == c }) else { return }
        let results = no ? [] : from.results
        if no { refused.insert(who) }
        if who == "cities" {
            towns = results.map { let t = Towns.Town(name: $0.title, land: $0.subtitle); return Hit(what: .town(t), name: t.name, place: t.land, id: "town " + t.whole) }
        } else {
            maps[who == "sights" ? 0 : 1] = results.compactMap { r in
                guard Abroad.outdoors(r.title) else { return nil }
                let id = "maps \(r.title)|\(r.subtitle)"
                found[id] = r
                return Hit(what: .maps, name: r.title.bare, place: Self.brief(r.subtitle), id: id)
            }
        }
        heard(who)
    }
    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let id = ObjectIdentifier(completer)
        MainActor.assumeIsolated { hear(id, refused: false) }
    }
    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: any Error) {
        // Nothing by that name is an answer too.
        let id = ObjectIdentifier(completer), none = (error as? MKError)?.code == .placemarkNotFound
        MainActor.assumeIsolated { hear(id, refused: !none) }
    }

    // MARK: Which goes first

    /// Names as they are compared: no accents, no capitals, no dots.
    nonisolated static func words(_ s: String) -> [String] {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }
    private nonisolated static let short = ["mt": "mount", "mtn": "mountain", "st": "saint", "pt": "point", "ft": "fort"]
    /// "mt fuji" as Apple's maps know it: "mount fuji". The word being typed may still become another one.
    nonisolated static func whole(_ typed: String) -> String {
        var w = typed.split(separator: " ").map(String.init)
        for i in w.indices.dropLast() { if let s = short[w[i].lowercased().trimmingCharacters(in: .punctuationCharacters)] { w[i] = s } }
        return w.joined(separator: " ")
    }
    /// How well a name goes with what is typed: 3 the same, 2 begins with it, 1 every word typed begins one of its words.
    nonisolated static func fit(_ typed: String, _ name: String) -> Int {
        // "Malibu, CA" is Malibu.
        let n = words(name.split(separator: ",").first.map(String.init) ?? name).map { short[$0] ?? $0 }
        func fit(_ t: [String]) -> Int {
            guard !t.isEmpty, !n.isEmpty else { return 0 }
            if t == n { return 3 }
            if n.joined(separator: " ").hasPrefix(t.joined(separator: " ")) { return 2 }
            var left = n
            for w in t { guard let i = left.firstIndex(where: { $0.hasPrefix(w) }) else { return 0 }; left.remove(at: i) }
            return 1
        }
        let t = words(typed)
        return max(fit(t), fit(t.map { short[$0] ?? $0 }))
    }
    /// How sure the server has to be of a name that is spelt otherwise. Tried on real slips: "yosemity" 0.74, "tamalpias" 0.90;
    /// "blue bottle" and "eiffel tower", which it does not hold, 0.69.
    nonisolated static let sure = 0.73

    /// One list of the three: the best fit first; as good a fit, ours, then Apple's nearest, then towns. No place twice.
    nonisolated static func merged(_ typed: String, ours: [Hit], maps: [Hit], towns: [Hit], most: Int = 12) -> [Hit] {
        var rows: [Hit] = []
        func add(_ hit: Hit) {
            let name = words(hit.name.split(separator: ",").first.map(String.init) ?? hit.name), state = Set(words(hit.place))
            let twins = rows.filter { words($0.name.split(separator: ",").first.map(String.init) ?? $0.name) == name }
            let known = twins.contains { t in
                switch (t.what, hit.what) {
                // Two mountains of one name are two places; a third is noise.
                case (.ours, .ours): false
                case (.maps, .maps), (.town, .town): t.place == hit.place
                // Ours says the state alone, Apple's the town too, or for something large neither.
                default: t.place.isEmpty || hit.place.isEmpty || !state.isDisjoint(with: words(t.place) + words(t.name)) || !Set(words(t.place)).isDisjoint(with: words(hit.name))
                }
            }
            if !known, twins.count < 2, !rows.contains(where: { $0.id == hit.id }) { rows.append(hit) }
        }
        let letters = typed.filter(\.isLetter).count
        for level in [3, 2, 1] {
            func of(_ list: [Hit]) -> [Hit] { list.filter { fit(typed, $0.name) == level } }
            let m = of(maps), t = of(towns), mine = of(ours)
            for hit in mine.filter(\.near).prefix(5) { add(hit) }
            // A town of just that name is meant before a park of that name, and so is one whose name is half typed ("lisb"); one
            // that only begins so comes after the places.
            let sure = level == 3 ? 2 : level == 2 ? t.prefix(1).filter { letters * 2 >= ($0.name.split(separator: ",").first ?? "").filter(\.isLetter).count }.count : 0
            for hit in t.prefix(sure) + m.prefix(3) + t.dropFirst(sure).prefix(2 - sure) + m.dropFirst(3).prefix(3) { add(hit) }
            // One of ours a continent away comes last: "mt fuji" is not the hill in Wisconsin.
            for hit in mine.filter({ !$0.near }).prefix(3) { add(hit) }
        }
        if rows.count < 3 {
            for hit in ours where fit(typed, hit.name) == 0 && hit.score >= sure { add(hit) }
            // Apple also knows names in other languages: "Eiffelturm".
            for hit in maps.filter({ fit(typed, $0.name) == 0 }).prefix(4) { add(hit) }
        }
        return Array(rows.prefix(most))
    }

    /// Where a place is, short enough to stand under its name: the town and the state or the country, without the street,
    /// its number and the person's own country.
    nonisolated static func brief(_ address: String, home: [String] = homes) -> String {
        var parts = address.components(separatedBy: CharacterSet(charactersIn: ",،、")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if parts.count > 1, let last = parts.last, home.contains(last) { parts.removeLast() }
        let named = parts.map { p in
            let kept = p.split(separator: " ").filter { !$0.contains(where: \.isNumber) }.joined(separator: " ")
            return kept.isEmpty ? p : kept
        }
        return named.suffix(2).joined(separator: ", ")
    }
    nonisolated static var homes: [String] {
        guard let region = Locale.current.region?.identifier else { return [] }
        return [Locale.current, Tongue.locale, Locale(identifier: "en")].compactMap { $0.localizedString(forRegionCode: region) }
    }
}

extension MKLocalSearchCompleter {
    /// Asks, also for the words it was asked for last: to it those are no change, and it would never answer.
    func ask(_ words: String) {
        if queryFragment == words { queryFragment = "" }
        queryFragment = words
    }
}

/// The last places looked up, on this phone only.
enum Lookups {
    private static let key = "lookups", most = 5
    static var all: [Gem] {
        get { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([Gem].self, from: $0) } ?? [] }
        set { UserDefaults.standard.set(newValue.isEmpty ? nil : try? JSONEncoder().encode(Array(newValue.prefix(most))), forKey: key) }
    }
    static func add(_ gem: Gem) { all = [gem] + all.filter { $0.id != gem.id } }
}
