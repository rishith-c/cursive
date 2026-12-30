import AppIntents
import SwiftUI
import WidgetKit

// The widgets of the Home Screen, the Lock Screen and StandBy, and the two controls. Their faces are drawn by views that the
// app has too (Cursive/Glance); here iOS asks for them and for the moments at which they change.

@main struct CursiveWidgets: WidgetBundle {
    /// Their names are asked for before any of them is drawn.
    init() { Glances.speak(Glances.Box.one.read()) }
    var body: some Widget {
        OutingCard()
        BestMorningWidget()
        NextPlanWidget()
        WeekWidget()
        LogWidget()
        StartWidget()
        StartOneWidget()
        StartControl()
        MorningControl()
    }
}

struct BestMorningWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "morning", provider: GlanceSource(kind: .morning)) { GlanceFace(kind: .morning, moment: $0) }.named(.morning)
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}
struct NextPlanWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "plan", provider: GlanceSource(kind: .plan)) { GlanceFace(kind: .plan, moment: $0) }.named(.plan)
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}
struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "week", provider: GlanceSource(kind: .week)) { GlanceFace(kind: .week, moment: $0) }.named(.week)
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
    }
}
struct LogWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "log", provider: GlanceSource(kind: .log)) { GlanceFace(kind: .log, moment: $0) }.named(.log)
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}
struct StartWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "start", provider: GlanceSource(kind: .start)) { GlanceFace(kind: .start, moment: $0) }.named(.start).supportedFamilies([.systemSmall])
    }
}
/// One sport on the Lock Screen: whoever adds it chooses which.
struct StartOneWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "startOne", intent: ChooseSport.self, provider: SportSource()) { GlanceFace(kind: .start, moment: $0) }.named(.start).supportedFamilies([.accessoryCircular])
    }
}
private extension WidgetConfiguration {
    /// Its name and its sentence where widgets are chosen, in the language Cursive speaks. The faces keep their own margins.
    func named(_ kind: Glances.Kind) -> some WidgetConfiguration { configurationDisplayName(kind.name).description(kind.about).contentMarginsDisabled() }
}

// MARK: Control Center

struct StartControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "control.start") { ControlWidgetButton(action: OpenFromGlance(.start(nil))) { Label(Glances.Kind.start.name, systemImage: "figure.run") } }
            .displayName(.init(stringLiteral: Glances.Kind.start.name)).description(.init(stringLiteral: Glances.Kind.start.about))
    }
}
struct MorningControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "control.morning") { ControlWidgetButton(action: OpenFromGlance(.mornings)) { Label(Glances.Kind.morning.name, systemImage: "sunrise.fill") } }
            .displayName(.init(stringLiteral: Glances.Kind.morning.name)).description(.init(stringLiteral: Glances.Kind.morning.about))
    }
}

/// "Edit Widget": its words come from the widgets' own language folders, as iOS reads them without asking the program.
struct ChooseSport: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Workout"
    static let isDiscoverable = false
    @Parameter(title: "Workout", default: .run) var sport: Sport
    enum Sport: String, AppEnum {
        case run, walk, hike, ride
        static let typeDisplayRepresentation: TypeDisplayRepresentation = "Workout"
        static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
            .run: .init(title: "Run", image: .init(systemName: "figure.run")), .walk: .init(title: "Walk", image: .init(systemName: "figure.walk")),
            .hike: .init(title: "Hike", image: .init(systemName: "figure.hiking")), .ride: .init(title: "Ride", image: .init(systemName: "figure.outdoor.cycle")),
        ]
    }
}

// MARK: What iOS asks for

/// What stands on a widget from `date` on: it follows from the note and the clock (`Glances.morning(_:at:)` and the like).
struct Moment: TimelineEntry {
    var date: Date, note: Glances.Snapshot?
    var picture: GlancePicture?
    var sport = "run"
}

struct GlanceSource: TimelineProvider {
    var kind: Glances.Kind

    /// While iOS waits: the same without its photo.
    func placeholder(in context: Context) -> Moment { Moment(date: .now, note: Glances.Box.one.read()) }
    /// Also where widgets are chosen. There it shows what is really known: nobody else's morning is made up for it.
    func getSnapshot(in context: Context, completion: @escaping @Sendable (Moment) -> Void) {
        let now = Date.now, note = Glances.Box.one.read(), frame = Frame(context), quick = context.isPreview
        Task { completion(Moment(date: now, note: note, picture: await frame.picture(photo(note, now), kind, fetch: !quick))) }
    }
    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<Moment>) -> Void) {
        let now = Date.now, note = Glances.Box.one.read(), frame = Frame(context)
        Task {
            let moments = moments(note, now), photos = moments.map { photo(note, $0) }
            var pictures: [Glances.Photo: GlancePicture] = [:], missing = false
            if frame.size.home {
                await Shelf.shared.keep(Set((note?.mornings?.best.map(\.photo) ?? []) + (note?.plans.map(\.photo) ?? [])).compactMap { $0?.file })
                // Two at most: iOS gives a widget little memory. The later ones are fetched when their turn is near.
                let wanted = photos.compactMap(\.self).reduce(into: [Glances.Photo]()) { if !$0.contains($1) { $0.append($1) } }
                for photo in wanted.prefix(2) {
                    if let picture = await frame.picture(photo, kind, fetch: true) { pictures[photo] = picture } else { missing = true }
                }
            }
            let entries = zip(moments, photos).map { Moment(date: $0, note: note, picture: $1.flatMap { pictures[$0] }) }
            // The app asks for a new one when it knows more. Until then: after the last moment, or for the photo that did not come.
            let next: TimelineReloadPolicy = kind == .start ? .never : .after(missing ? now + 3_600 : max(moments.last ?? now, now + 6 * 3_600))
            completion(Timeline(entries: entries, policy: next))
        }
    }
    private func moments(_ note: Glances.Snapshot?, _ now: Date) -> [Date] {
        switch kind { case .morning: Glances.mornings(note, from: now); case .plan: Glances.plans(note, from: now); case .week, .log: Glances.weeks(note, from: now); case .start: [now] }
    }
    private func photo(_ note: Glances.Snapshot?, _ now: Date) -> Glances.Photo? {
        switch kind {
        case .morning: if case .one(let m, _, _) = Glances.morning(note, at: now) { m.photo } else { nil }
        case .plan: if case .one(let p, _) = Glances.plan(note, at: now) { p.photo } else { nil }
        default: nil
        }
    }
    /// The widget as it is drawn: its photo is made just as large as it stands there.
    private struct Frame: Sendable {
        var size: Glances.Size, area: CGSize, scale: CGFloat
        init(_ c: TimelineProviderContext) { size = .init(c.family); area = c.displaySize; scale = c.environmentVariants.displayScale?.max() ?? 3 }
        func picture(_ photo: Glances.Photo?, _ kind: Glances.Kind, fetch: Bool) async -> GlancePicture? {
            guard size.home, let photo else { return nil }
            return await Shelf.shared.picture(photo, fetch: fetch) { GlancePhoto.box(area, $0, kind == .plan ? .plan : .morning, size).size.applying(.init(scaleX: scale, y: scale)) }
        }
    }
}

struct SportSource: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Moment { Moment(date: .now, note: Glances.Box.one.read()) }
    func snapshot(for choice: ChooseSport, in context: Context) async -> Moment { Moment(date: .now, note: Glances.Box.one.read(), sport: choice.sport.rawValue) }
    func timeline(for choice: ChooseSport, in context: Context) async -> Timeline<Moment> { Timeline(entries: [await snapshot(for: choice, in: context)], policy: .never) }
}

// MARK: How it stands there

/// A face in the way iOS wants it now: in its colours, tinted, on the Lock Screen or beside the bed.
struct GlanceFace: View {
    var kind: Glances.Kind, moment: Moment
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.showsWidgetContainerBackground) private var ground

    var body: some View {
        // Drawn anew each time, perhaps after another widget spoke another language.
        let _ = Glances.speak(moment.note)
        let size = Glances.Size(family), way: GlanceWay = !size.home ? .lock : mode == .accented ? .tinted : ground ? .colour : .stand
        GlanceBody(kind: kind, size: size, note: moment.note, now: moment.date, picture: moment.picture, sport: moment.sport)
            // iOS's own disc belongs to the face: what is set as its ground, iOS may take away.
            .background { if size == .disc { AccessoryWidgetBackground() } }
            .containerBackground(for: .widget) { GlanceBack(kind: kind, size: size, note: moment.note, now: moment.date, pictured: moment.picture != nil) }
            .widgetURL(Glances.link(kind, moment.note, at: moment.date, sport: moment.sport).url)
            .environment(\.glanceWay, way).environment(\.glanceLook, moment.note?.look ?? "sky")
            .environment(\.locale, Tongue.locale).environment(\.layoutDirection, Tongue.rightToLeft ? .rightToLeft : .leftToRight)
    }
}
