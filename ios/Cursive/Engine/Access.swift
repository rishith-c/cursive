import Foundation
import MapKit

/// Whether anyone may go there. Neither map says so for every place, so a place outdoors needs a sign that it is public
/// ground: Apple Maps files private roofs, homes and event terraces under the same "scenic view" as a real overlook
/// ("NEMA Sky Terrace", an apartment building's roof). A place with no sign is held back.
enum Access {
    /// Words in a name that mean a building's own space, whatever the kind.
    private static let closed: Set<String> = ["roof", "rooftop", "roofdeck", "residence", "residences", "residential", "apartment", "apartments", "apts",
        "condo", "condos", "condominium", "condominiums", "lofts", "penthouse", "hotel", "motel", "resort", "club", "clubhouse", "members", "private", "hoa"]
    /// More of them, for a viewpoint: a terrace, tower or deck is a building's; a park or a trail can be named after one.
    private static let building: Set<String> = ["terrace", "tower", "towers", "lounge", "bar", "suites", "deck", "skydeck", "house", "houses", "building"]
    /// Words that name open ground or a public way.
    private static let ground: Set<String> = ["overlook", "lookout", "viewpoint", "vista", "point", "summit", "peak", "peaks", "hill", "hills", "mount", "mountain",
        "ridge", "bluff", "bluffs", "cliff", "cliffs", "canyon", "valley", "battery", "beach", "cove", "headlands", "park", "preserve", "trail", "trails", "trailhead",
        "path", "walk", "walkway", "boardwalk", "greenway", "stairs", "steps", "stairway", "forest", "creek", "river", "falls", "lake", "reservoir", "marsh", "meadow"]
    private static let phrases = ["open space", "rest area", "scenic drive", "scenic byway"]
    /// Locked, with nothing on the map to say so.
    private static let known: Set<String> = ["gramercy park"]

    /// An Apple Maps result. `host`: the web address it carries; a government one runs the place for the public.
    static func open(_ name: String, kind: Kind, category: MKPointOfInterestCategory?, host: String?) -> Bool {
        // Shops and cafés are open to customers.
        guard Kind.outdoors.contains(kind) else { return true }
        if host?.hasSuffix(".gov") == true { return true }
        guard named(name, kind: kind) else { return false }
        if [.park, .beach, .nationalPark].contains(kind), let category, [.park, .beach, .nationalPark, .nationalMonument, .hiking].contains(category) { return true }
        if let category, [.hotel, .restaurant, .nightlife, .store, .spa, .musicVenue, .conventionCenter].contains(category) { return false }
        let key = Hidden.key(name)
        return !ground.isDisjoint(with: Set(key.split(separator: " ").map(String.init))) || phrases.contains(where: key.contains)
    }

    /// An OpenStreetMap place: mapped as open, or not mapped as closed, and not named as a building's own space.
    static func open(_ name: String, kind: Kind, tags: [String: String]) -> Bool {
        !["private", "no", "customers", "members", "residents", "permit"].contains(tags["access"] ?? "") && named(name, kind: kind)
    }

    private static func named(_ name: String, kind: Kind) -> Bool {
        let key = Hidden.key(name), words = Set(key.split(separator: " ").map(String.init))
        return !known.contains(key) && words.isDisjoint(with: closed) && (kind != .view || words.isDisjoint(with: building))
    }
}
