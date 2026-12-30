import SwiftUI
import WidgetKit

/// Any widget in any size, as it stands on the note at a moment: the widgets' program and the app's page of all of them show
/// the same.
struct GlanceBody: View {
    var kind: Glances.Kind, size: Glances.Size, note: Glances.Snapshot?, now: Date
    var picture: GlancePicture?
    var sport = "run"
    var body: some View {
        switch kind {
        case .morning: GlanceMorning(face: Glances.morning(note, at: now), size: size, now: now, picture: picture)
        case .plan: GlancePlan(face: Glances.plan(note, at: now), size: size, now: now, picture: picture)
        case .week: GlanceWeek(face: Glances.week(note, at: now), size: size)
        case .log: GlanceLog(face: Glances.week(note, at: now), size: size)
        case .start: GlanceStart(open: note?.member ?? true, size: size, sport: sport)
        }
    }
}

/// What lies behind it: the ground that is worn, quieter under a photo and under the squares of the log. Nothing on the Lock
/// Screen.
struct GlanceBack: View {
    var kind: Glances.Kind, size: Glances.Size, note: Glances.Snapshot?, now: Date
    var pictured = false
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        if size.home { GlanceGround(look: note?.look ?? "sky", part: part) }
    }
    private var part: GlanceGround.Part {
        let facts: Bool = switch kind {
        case .morning: if case .one = Glances.morning(note, at: now) { true } else { false }
        case .plan: if case .one = Glances.plan(note, at: now) { true } else { false }
        case .week, .log: note?.member ?? false
        case .start: false
        }
        if kind == .log { return !facts ? .whole : size == .medium ? .logBeside : .logBelow }
        return pictured && facts && !type.isAccessibilitySize ? size == .medium ? .beside : .paper : .whole
    }
}
