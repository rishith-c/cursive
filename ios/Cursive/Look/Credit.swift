import SwiftUI

/// Who took a photo and under which licence, read from the one line a `Shot` keeps: "Photo: Jane Doe, CC BY-SA 4.0,
/// Wikimedia Commons". It is read from its end, because a name can have commas of its own.
struct Credit: Equatable, Sendable {
    /// Who took it; where no name is known, where it comes from.
    var author: String
    var licence: String?
    /// The photo's own page.
    var original: URL?
    /// The licence's own text, when its name says which it is.
    var terms: URL? { licence.flatMap(Self.terms) }

    /// nil when there is nobody to name: no photo, or a relief the app drew itself (whose heights it used is in About).
    init?(_ shot: Shot?) {
        guard let shot, shot.source != .terrain, let line = shot.credit else { return nil }
        // An old plan can have a photo borrowed from a place nearby: "Nearby: Battery Spencer. Photo: …".
        var parts = (line.range(of: "Photo: ").map { String(line[$0.upperBound...]) } ?? line).components(separatedBy: ", ")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let from = parts.last.flatMap { ["Wikimedia Commons", "Unsplash"].contains($0) ? $0 : nil }
        if from != nil { parts.removeLast() }
        // Unsplash has one licence for all its photos; the line does not say it.
        if from == "Unsplash" { licence = "Unsplash License" } else if let last = parts.last, Self.names(last) { licence = parts.removeLast() }
        var name = parts.joined(separator: ", ")
        // For old files Commons only takes the uploader for the author, and says so in a sentence around the name.
        if let m = name.wholeMatch(of: /No machine.readable author provided\. (.+?)( assumed.*)?/) { name = String(m.1) }
        // It says "Unknown author" for no name, sometimes twice in a row; "Own work" is no name either.
        let known = !name.isEmpty && name.lowercased().wholeMatch(of: /own work|(unknown( author| photographer)?( or not provided)?\s*)+/) == nil
        guard let who = known ? name : from else { return nil }
        author = who; original = shot.page
    }

    /// The photo's title, which every licence before 4.0 wants named too. Commons keeps it as the name of the file, so it is
    /// read from the page's address, without the file's ending and the number a copy from Flickr carries.
    var title: String? {
        original?.lastPathComponent.wholeMatch(of: /File:(.+?)(_\(\d{8,}\))?\.\w+/).map { String($0.1).replacing("_", with: " ") }
    }

    /// Whether these words name a licence, and are not the end of someone's name.
    private static func names(_ words: String) -> Bool {
        words.lowercased().prefixMatch(of: /cc0|cc[ -](by|sa|zero)\b|creative commons|public domain|pd\b|gfdl|gnu |fal\b|free art|attribution\b|copyrighted free use|no restrictions|ogl\b/) != nil
    }

    /// Where a licence's text is, worked out from its name: "CC BY 2.0", "CC-BY-SA-3.0", a country's own "CC BY-SA 3.0 de",
    /// "CC0", "Public domain". nil when the name does not say, so no link leads to the wrong terms.
    static func terms(_ licence: String) -> URL? {
        let name = licence.lowercased().replacing("-", with: " ")
        func commons(_ path: String) -> URL? { URL(string: "https://creativecommons.org/\(path)/") }
        if let m = name.prefixMatch(of: /cc (by sa|by) (\d\.\d)(?: ([a-z]{2}|igo|scotland)\b)?/) {
            return commons("licenses/\(m.1 == "by" ? "by" : "by-sa")/\(m.2)" + (m.3.map { "/\($0)" } ?? ""))
        }
        if name.hasPrefix("cc0") || name.hasPrefix("cc zero") { return commons("publicdomain/zero/1.0") }
        if name.hasPrefix("public domain") || name == "pd" || name.hasPrefix("pd ") { return commons("publicdomain/mark/1.0") }
        return name == "unsplash license" ? URL(string: "https://unsplash.com/license") : nil
    }
}

extension Gem {
    /// From OpenStreetMap, which must then be credited. A saved place is kept without the flag; its id still says so: every
    /// place of our database is on that map, also one it found on Wikidata ("wd:Q123").
    fileprivate var osm: Bool { candidate.osm || candidate.id.hasPrefix("osm:") || candidate.id.hasPrefix("wd:") }
    /// Where to say that something about the place is wrong: a note on the spot when it is from OpenStreetMap, else Apple Maps.
    var report: URL {
        (osm ? URL(string: "https://www.openstreetmap.org/note/new#map=17/\(candidate.latitude)/\(candidate.longitude)") : nil) ?? mapsLink
    }
}

/// The one small mark of a photo that somebody took: names stay out of sight, and are a tap away. On a place's own page it
/// also holds where to report a mistake and whose data the place is, so there it stands without a photo too.
struct CreditMark: View {
    var shot: Shot?
    var place: Gem?
    /// The disc as drawn, the square a finger needs, and the room between the two on each side.
    static let disc: CGFloat = 24, target: CGFloat = 44, room = (target - disc) / 2
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let credit = Credit(shot), shown = credit != nil || place != nil
        ZStack {
            if shown {
                Button { open = true } label: {
                    Image(systemName: "info").font(.system(size: 13, weight: .semibold)).foregroundStyle(Kit.icon)
                        .frame(width: Self.disc, height: Self.disc)
                        .background(Circle().fill(Kit.paper)).overlay(Circle().strokeBorder(Kit.line))
                        .frame(width: Self.target, height: Self.target)
                }
                .buttonStyle(Pressed())
                .accessibilityLabel(credit == nil ? tr("About this place") : tr("About this photo")).accessibilityIdentifier("creditMark")
                .kitSheet(isPresented: $open) { CreditSheet(credit: credit, place: place) }
                .transition(.opacity)
            }
        }
        // A holder of its own: what a page calls its photo ("Photo of East Peak") would be read for the mark on it too.
        .accessibilityElement(children: .contain)
        // With the photo, which fades to the next one in the same time.
        .animation(still ? nil : .easeOut(duration: 0.25), value: shown)
    }
}

/// What the mark opens, and nothing else: who took the photo, its title, its licence and the original; of a place, where to
/// report a mistake and whose data it is; and that the photo is cropped, which its licence wants said.
private struct CreditSheet: View {
    var credit: Credit?
    var place: Gem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(credit?.author ?? place?.name ?? "").kitType(.heading).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader).padding(.bottom, Spacing.x8)
                if let credit {
                    if let title = credit.title { Text(title).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).padding(.bottom, Spacing.x8) }
                    if let licence = credit.licence { if let terms = credit.terms { link(licence, terms) } else { quiet(licence) } }
                    if let original = credit.original { link(tr("View the original"), original) }
                }
                if let place {
                    link(tr("Report a problem with this place"), place.report)
                    if place.osm { link(tr("Place data \(PlacesAPI.credit)"), URL(string: "https://www.openstreetmap.org/copyright")!) }
                }
                if credit != nil { quiet(tr("This photo is cropped.")) }
            }
            .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, alignment: .leading).padding(Spacing.margin).padding(.top, Spacing.x8)
        }
        .scrollBounceBehavior(.basedOnSize).presentationDetents([.medium, .large])
    }

    private func quiet(_ words: String) -> some View {
        Text(words).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).padding(.vertical, Spacing.x12)
    }
    private func link(_ words: String, _ to: URL) -> some View {
        Link(destination: to) {
            HStack(spacing: Spacing.x8) {
                Text(words).kitType(.text).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "arrow.up.forward").font(Kit.inter(15, 500)).foregroundStyle(Kit.icon).accessibilityHidden(true)
            }
            .padding(.vertical, Spacing.x8).frame(minHeight: Spacing.rowHeight).overlay(alignment: .bottom) { Hairline() }
        }
        .buttonStyle(Pressed())
    }
}

/// Everyone whose photos a page shows, one below the other, behind one word at its foot: on a page of small pictures a mark
/// on each would be the first thing one sees.
private struct PhotoCredits: View {
    var gems: [Gem]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(tr("Photos")).kitType(.heading).accessibilityAddTraits(.isHeader).padding(.bottom, Spacing.x8)
                ForEach(gems) { gem in
                    if let credit = Credit(gem.shot) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(gem.name).kitType(.text, 650).padding(.top, Spacing.x12)
                            Text([credit.title, credit.author].compactMap { $0 }.joined(separator: ", ")).kitType(.secondary).foregroundStyle(Kit.muted)
                            // Below each other where they do not fit beside each other.
                            ViewThatFits(in: .horizontal) { HStack(spacing: Spacing.x16) { links(credit) }; VStack(alignment: .leading, spacing: 0) { links(credit) } }
                        }
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }
                    }
                }
                Text(tr("The photos are cropped.")).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).padding(.vertical, Spacing.x16)
            }
            .foregroundStyle(Kit.ink).padding(Spacing.margin).padding(.top, Spacing.x8)
        }
        .presentationDetents([.medium, .large])
    }
    @ViewBuilder private func links(_ c: Credit) -> some View {
        if let licence = c.licence { if let terms = c.terms { link(licence, terms) } else { Text(licence).kitType(.secondary).foregroundStyle(Kit.muted) } }
        if let original = c.original { link(tr("View the original"), original) }
    }
    private func link(_ words: String, _ to: URL) -> some View {
        Link(destination: to) { Text(words).kitType(.secondary, 600).foregroundStyle(Kit.accent).frame(minHeight: 44).contentShape([.interaction, .accessibility], .rect) }.buttonStyle(Pressed())
    }
}

/// Whose facts a page shows, as their owners ask, in one small line at its foot: Apple's mark where there is a forecast,
/// OpenStreetMap, whose places these are, and who took the photos.
struct Sources: View {
    var weather = true
    /// The places whose photos stand on the page without a mark of their own.
    var photos: [Gem] = []
    @State private var open = false
    var body: some View {
        HStack(spacing: Spacing.x16) {
            if weather { WeatherMark() }
            Link(destination: URL(string: "https://www.openstreetmap.org/copyright")!) { Text(verbatim: "© OpenStreetMap").kitType(.fine).foregroundStyle(Kit.muted).frame(minHeight: 44).contentShape([.interaction, .accessibility], .rect) }
            if photos.contains(where: { Credit($0.shot) != nil }) {
                Button { open = true } label: { Text(tr("Photos")).kitType(.fine).foregroundStyle(Kit.muted).frame(minWidth: 44, minHeight: 44).contentShape([.interaction, .accessibility], .rect) }
                    .buttonStyle(Pressed()).accessibilityLabel(tr("About this photo")).accessibilityIdentifier("photoCredits")
                    .kitSheet(isPresented: $open) { PhotoCredits(gems: photos) }
            }
        }
    }
}
