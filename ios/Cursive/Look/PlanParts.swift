import SwiftUI

/// The plan the page opens on: the day and its sky, the place, and beside its photo when to leave.
struct NextPlan: View {
    var plan: Plan
    /// The place's photo, for a plan a friend sent.
    var shot: Shot?
    var sky: PlanSky?
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let large = type.isAccessibilitySize
        VStack(alignment: .leading, spacing: Spacing.x4) {
            Text([Self.day(plan), sky?.words].compactMap { $0 }.joined(separator: " · ")).kitType(.secondary, 650).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Spacing.x8) {
                Text(plan.placeName).kitType(.title).minimumScaleFactor(0.7).lineLimit(large ? 4 : 2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.forward").font(.system(size: 17, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
            }
            (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x12)) : AnyLayout(HStackLayout(spacing: Spacing.x16))) {
                Scenery(gem: plan.gem(shot), at: plan.moment, side: 260).frame(width: 124, height: 124).clipShape(RoundedRectangle(cornerRadius: Kit.radiusSmall, style: .continuous)).accessibilityHidden(true)
                TimelineView(.everyMinute) { _ in times(Clock.now) }
            }
            .padding(.top, Spacing.x12)
        }
        .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
    }

    private func times(_ now: Date) -> some View {
        let sun = Sun.near(plan.moment, lat: plan.lat, lon: plan.lon), leave = plan.leave, waits = leave.map { $0 > now } ?? false
        // Before one leaves the hour that counts is that one, afterwards the plan's own.
        let head = waits ? tr("Leave") + " · " + PlansHome.ahead(leave!, now: now, calendar: plan.calendar) : leave != nil && plan.moment > now ? tr("Leave now") : PlansHome.ahead(plan.moment, now: now, calendar: plan.calendar)
        return VStack(alignment: .leading, spacing: 0) {
            Text(head).kitType(.secondary, 550).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("countdown")
            Text(waits ? PlanMath.leaving(leave!, for: plan.moment, there: plan.clock) : Say.time(plan.moment, plan.clock)).kitType(.hero).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5).accessibilityIdentifier("leaveTime")
            if waits { Text("\(sun?.name ?? plan.momentName.split(separator: ",").first.map { Plan.shown(String($0)) } ?? tr("Start##a time")) \(Say.time(plan.moment, plan.clock))").kitType(.secondary, 550) }
            if let m = plan.driveMinutes, let metres = plan.driveMetres { Text(Roads.say(Double(m) * 60, metres)).kitType(.secondary).foregroundStyle(Kit.muted).padding(.top, Spacing.x4) }
        }
    }
    /// "Tomorrow", "Saturday", or past a week "Saturday, Jan 9".
    static func day(_ plan: Plan) -> String {
        let ahead = plan.calendar.days(from: Clock.now, to: plan.moment)
        return ahead == 0 ? tr("Today") : ahead == 1 ? tr("Tomorrow") : Plan.day(plan.moment, calendar: plan.calendar)
    }
}

/// One morning in a list: the photo of its place, the day and the hour, and what is said under its name. `tall` where the
/// page has nothing else on it.
struct MorningRow<End: View>: View {
    var gem: Gem, at: Date, zone: TimeZone
    /// Its sky, as a sign beside the hour.
    var look: SkyLook?
    var under: String
    var tall = false
    @ViewBuilder var end: End
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let large = type.isAccessibilitySize
        (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x12)) : AnyLayout(HStackLayout(spacing: Spacing.x16))) {
            Scenery(gem: gem, at: at, side: 220).frame(width: large ? nil : tall ? 92 : 72, height: large ? 160 : tall ? 104 : 72).clipShape(RoundedRectangle(cornerRadius: tall ? Kit.radiusSmall : 14, style: .continuous)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.x4) {
                HStack(spacing: Spacing.x8) {
                    Text(BestMornings.far(at, Clock.now, zone) ? BestMornings.brief(at, now: Clock.now, zone: zone) : BestMornings.when(at, now: Clock.now, zone: zone)).kitType(.secondary, 550).lineLimit(large ? 3 : 1).minimumScaleFactor(0.8)
                    if let look, !large { Image(systemName: look.icon).font(.system(size: 15, weight: .regular)).accessibilityHidden(true) }
                }
                Text(large ? gem.name : gem.brief).kitType(tall ? .heading : .text, 650).lineLimit(large ? 4 : 1).minimumScaleFactor(0.75)
                if !under.isEmpty { Text(under).kitType(.secondary).foregroundStyle(Kit.muted).contentTransition(.numericText()) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            end
        }
        .foregroundStyle(Kit.ink).multilineTextAlignment(.leading).frame(minHeight: tall ? 128 : 96).contentShape(.rect)
    }
}

/// The round plus that plans a morning at once; a turning wheel while it does.
struct AddSign: View {
    var name: String, busy: Bool
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            ZStack {
                if busy { ProgressView().tint(Kit.accent) } else { Image(systemName: "plus.circle").font(.system(size: 28, weight: .regular)).foregroundStyle(Kit.accent) }
            }
            .frame(width: 44, height: 44).contentShape([.interaction, .accessibility], .circle)
        }
        .buttonStyle(Pressed()).disabled(busy).accessibilityLabel(name).accessibilityIdentifier("addMorning")
    }
}
