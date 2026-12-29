import Foundation

/// Whether anyone may go there. Neither map says so for every place, so a name that means a building's own space is left
/// out: Apple Maps files private roofs, homes and event terraces under the same "scenic view" as a real overlook ("NEMA Sky
/// Terrace", an apartment building's roof).
enum Access {
    /// Words in a name that mean a building's own space, whatever the kind.
    private static let closed: Set<String> = ["roof", "rooftop", "roofdeck", "residence", "residences", "residential", "apartment", "apartments", "apts",
        "condo", "condos", "condominium", "condominiums", "lofts", "penthouse", "hotel", "motel", "resort", "club", "clubhouse", "members", "private", "hoa"]
    /// More of them, for a viewpoint: a terrace, tower or deck is a building's; a park or a trail can be named after one.
    private static let building: Set<String> = ["terrace", "tower", "towers", "lounge", "bar", "suites", "deck", "skydeck", "house", "houses", "building"]
    /// Locked, with nothing on the map to say so.
    private static let known: Set<String> = ["gramercy park"]

    /// An OpenStreetMap place: mapped as open, or not mapped as closed, and not named as a building's own space.
    static func open(_ name: String, kind: Kind, tags: [String: String]) -> Bool {
        !["private", "no", "customers", "members", "residents", "permit"].contains(tags["access"] ?? "") && named(name, kind: kind)
    }

    /// A building's own space, or locked.
    static func closed(_ name: String, kind: Kind) -> Bool { !named(name, kind: kind) }

    private static func named(_ name: String, kind: Kind) -> Bool {
        let key = Hidden.key(name), words = Set(key.split(separator: " ").map(String.init))
        return !known.contains(key) && words.isDisjoint(with: closed) && (kind != .view || words.isDisjoint(with: building))
    }
}
