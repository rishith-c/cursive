import Foundation

// What the iPhone and the Apple Watch say to each other. No UI and no Apple sensor types, so both apps share it and it runs
// on a Mac.
//
// An outing has one id, whoever started it. Begun on the phone, the watch joins in: it measures heart, steps, energy and its
// own GPS, shows the phone's numbers, and can pause and finish. Begun on the wrist, the watch records by itself, with the
// phone near or at home, and hands the finished outing over as a file. The watch always records for itself as well, so a
// phone that dies on the way loses nothing: whichever of the two is kept, it is kept once, by its id.

/// Where someone is going: a plan as far as the wrist needs it.
struct Going: Codable, Sendable, Equatable, Identifiable {
    /// The plan's own id.
    var id: UUID
    var name: String, kind: OutingKind, date: Date, place: Point
    /// The walk there, thinned for a small screen. Empty when it is not known.
    var way: [Point] = []
}

/// What the phone leaves on the watch, so the watch can start without it. Sent whenever it changes.
struct Shelf: Codable, Sendable, Equatable {
    /// Cursive is paid for. Until the phone has said so the watch asks to open Cursive there.
    var member = false
    var units = Units.miles
    var autoPause = true
    /// The next plan, while it is still ahead.
    var going: Going?
    /// What the person set up last for each sport, then the ready-made ones.
    var workouts: [Workout] = []
    /// Where the person's five zones of the heart rate begin, where the phone knows it.
    var zones: [Double]?
}

/// An outing begun on the phone, for the watch that joins in.
struct Briefing: Codable, Sendable, Equatable {
    var id: UUID, kind: OutingKind, name: String, start: Date
    var units: Units, autoPause: Bool
    var going: Going?, workout: Workout?
}

/// What the phone has measured, sent every second: both screens show the same numbers. The watch goes on with its own when
/// these are older than `fresh`.
struct Numbers: Codable, Sendable, Equatable {
    var at: Date
    var metres: Double, moving: Double
    var climb: Double?
    /// Seconds per metre just now. Nil while standing.
    var pace: Double?
    var paused = false, resting = false
    static let fresh = 6.0
}

/// What the watch has felt since it last said so.
struct Senses: Codable, Sendable, Equatable {
    var at: Date
    /// The outing they belong to, as the watch knows it. Nil from a watch that does not say so.
    var of: UUID? = nil
    /// Beats per minute, and when they were counted.
    var heart: Double?, heartAt: Date?
    /// Steps per minute.
    var cadence: Double?
    /// Kilocalories burnt by moving, from Start until now.
    var energy: Double?
    /// Its GPS, oldest first.
    var fixes: [Fix] = []
}

extension Fix: Equatable {
    static func == (a: Fix, b: Fix) -> Bool { a.time == b.time && a.point == b.point && a.accuracy == b.accuracy && a.motion == b.motion }
}

/// What the phone has just said that the watch cannot know by itself. Never as a text: the two may speak different languages,
/// and each says it in its own. Miles, steps and the half are not here, for the watch's own `Coach` says them.
enum Nudge: Codable, Sendable, Equatable {
    case turn(Way, metres: Double, road: String)
    /// Back at the start.
    case home
}

enum Talk: Codable, Sendable, Equatable {
    // From the phone.
    case briefing(Briefing), numbers(Numbers)
    /// Something has just happened: felt on the wrist and shown there for a moment.
    case cue(Nudge)
    /// The phone has kept this outing: the watch throws its own copy away.
    case kept(UUID)
    // From the watch.
    case senses(Senses)
    /// The watch has put this outing in Health, with its heart rate and energy: the phone does not write it again.
    case inHealth(UUID)
    // From either.
    case pause(Bool, at: Date), finish(at: Date)

    var data: Data { (try? JSONEncoder().encode(self)) ?? Data() }
    /// Nil for what a newer or an older version of the other app says, a nudge it does not know among it.
    init?(_ data: Data) { guard let t = try? JSONDecoder().decode(Talk.self, from: data) else { return nil }; self = t }
}

/// A finished outing recorded on the wrist, handed to the phone as a file.
struct FromWrist: Codable, Sendable {
    var run: Run
    var plan: UUID?, workout: Workout?
    /// It is in Health already.
    var inHealth = false
}

// MARK: How it goes over
//
// The shelf is the application context: `[Shelf.key: shelf.data]`. During an outing `Talk` goes through the workout session
// that both apps share. What must arrive although that session is gone, or silent, goes over once more with
// `transferUserInfo`: `[Talk.key: talk.data, Talk.outing: id.uuidString]`, read like the rest when the id is that of the outing
// under way. An outing recorded on the wrist is a file with `FromWrist.data` in it.

extension Shelf {
    static let key = "shelf"
    var data: Data { (try? JSONEncoder().encode(self)) ?? Data() }
    init?(_ data: Data) { guard let s = try? JSONDecoder().decode(Shelf.self, from: data) else { return nil }; self = s }
}

extension Talk { static let key = "talk", outing = "outing" }

extension FromWrist {
    /// Packed: hours of recording are small then, and quickly over.
    var data: Data { (try? (JSONEncoder().encode(self) as NSData).compressed(using: .lzfse) as Data) ?? Data() }
    init?(_ data: Data) {
        guard let all = try? (data as NSData).decompressed(using: .lzfse) as Data, let f = try? JSONDecoder().decode(FromWrist.self, from: all) else { return nil }
        self = f
    }
}
