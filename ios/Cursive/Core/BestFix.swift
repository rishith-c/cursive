import Foundation

/// Two GPS hear the same outing, the phone's and the watch's. One of them draws the way at a time, so that the line never jumps between them.
struct BestFix: Codable, Sendable {
    enum Side: String, Codable, Sendable { case phone, wrist }

    /// What has been heard from one of them.
    private struct Ear: Codable, Sendable {
        /// The accuracy it told lately, evened out, in metres.
        var accuracy: Double
        var heard: Date
        /// Its last readings while the other draws.
        var kept: [Fix] = []
    }

    /// The one that draws.
    private(set) var side = Side.phone
    private var ears: [Side: Ear] = [:]
    private var last: Fix?                // the last reading handed on
    private var clearer: Date?            // since when the other one has been clearly better
    private var patience = 15.0           // seconds it must stay so; longer every time the one that drew fell silent
    private var changed: Date?
    private var east = 0.0, north = 0.0   // how far the new one stood from the old one at the change

    static let silent = 6.0               // seconds without a reading, after which the other one draws
    static let fading = 40.0              // seconds in which the step between the two is walked off

    /// Takes a reading of one of them and gives the readings that draw the way, the oldest first.
    mutating func take(_ fix: Fix, from: Side) -> [Fix] {
        let good = fix.accuracy >= 0 && fix.accuracy <= Recorder.worstAccuracy
        if good { listen(to: fix, from: from) }
        // A rough one draws nothing, but the recorder looks at it while the person rests.
        guard from != side else { return good ? hand([fix]) : [fix] }
        guard good, let other = ears[from], wants(other, at: fix.time) else { return [] }
        // The two never say the same place. The way goes on where it was, and the step between them fades.
        (east, north) = (0, 0)
        if let last, let twin = other.kept.min(by: { abs($0.time.timeIntervalSince(last.time)) < abs($1.time.timeIntervalSince(last.time)) }), abs(twin.time.timeIntervalSince(last.time)) <= 2 {
            let step = last.point.offset(from: twin.point), late = last.time.timeIntervalSince(twin.time), way = twin.motion?.way ?? (east: 0, north: 0)
            (east, north) = (step.x - way.east * late, step.y - way.north * late)
        }
        side = from
        changed = last?.time; clearer = nil
        ears[from]?.kept = []
        return hand(other.kept)
    }

    private mutating func listen(to fix: Fix, from: Side) {
        var ear = ears[from] ?? Ear(accuracy: fix.accuracy, heard: fix.time)
        // After a silence it has to prove itself anew.
        if fix.time.timeIntervalSince(ear.heard) > Self.silent {
            ear = Ear(accuracy: fix.accuracy, heard: fix.time)
            if from != side { clearer = nil }
        }
        ear.accuracy += (fix.accuracy - ear.accuracy) * 0.15
        ear.heard = max(ear.heard, fix.time)
        if from != side { ear.kept = ear.kept.filter { fix.time.timeIntervalSince($0.time) <= 20 && $0.time < fix.time } + [fix] }
        ears[from] = ear
    }
    /// Whether the one that does not draw should from now on.
    private mutating func wants(_ other: Ear, at now: Date) -> Bool {
        guard other.kept.count >= 3 else { return false }
        guard let mine = ears[side] else { return true }
        guard now.timeIntervalSince(mine.heard) <= Self.silent else { patience = min(120, patience * 2); return true }
        guard other.accuracy <= mine.accuracy * 0.6 else { clearer = nil; return false }
        let since = clearer ?? now
        clearer = since
        return now.timeIntervalSince(since) >= patience
    }
    /// Only what is newer than the last one, with what is left of the step.
    private mutating func hand(_ fixes: [Fix]) -> [Fix] {
        var out: [Fix] = []
        for var fix in fixes where fix.time > last?.time ?? .distantPast {
            if let changed {
                let left = 1 - fix.time.timeIntervalSince(changed) / Self.fading
                if left > 0 { fix.point = fix.point.moved(east: east * left, north: north * left) } else { self.changed = nil }
            }
            last = fix
            out.append(fix)
        }
        return out
    }
}
