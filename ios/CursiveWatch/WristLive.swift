import MapKit
import SwiftUI
import WatchKit

/// An outing under way. The wrist up: controls, numbers and map, side by side. Down: two numbers, dimmed.
struct WristLive: View {
    enum Page: Hashable { case controls, now, map }
    var run: WristRun
    @State private var page = Page.now
    @Environment(\.isLuminanceReduced) private var down
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        ZStack {
            if down {
                TimelineView(.periodic(from: .now, by: 10)) { _ in if let glance = run.glance { DownFace(glance: glance) } }
            } else {
                LivePages(run: run, page: $page)
            }
            if let news = run.news { NewsFace(news: news, down: down).transition(.opacity) }
        }
        .animation(calm ? nil : .easeOut(duration: 0.2), value: run.news)
        .onChange(of: run.news) { _, news in
            if let news { AccessibilityNotification.Announcement([news.title, news.value, news.note].filter { !$0.isEmpty }.joined(separator: Tongue.comma)).post() }
        }
    }
}

private struct LivePages: View {
    var run: WristRun
    @Binding var page: WristLive.Page
    /// The crown turns what is on the page in front.
    @FocusState private var crown: WristLive.Page?
    var body: some View {
        if let outing = run.outing {
            TabView(selection: $page) {
                Controls(outing: outing, run: run).tag(WristLive.Page.controls)
                NowPage(outing: outing, heart: run.heart, zone: run.zone).focused($crown, equals: .now).tag(WristLive.Page.now)
                if outing.here != nil || !outing.ahead.isEmpty { WristMap(outing: outing, run: run, shown: page == .map).focused($crown, equals: .map).tag(WristLive.Page.map) }
            }
            .tabViewStyle(.page)
            .onChange(of: page, initial: true) { crown = page }
            .top(title(outing))
            .toolbar {
                if page == .controls {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { page = .now; WKInterfaceDevice.current().enableWaterLock() } label: { Image(systemName: "drop.fill") }.accessibilityLabel(tr("Water Lock"))
                    }
                }
            }
        }
    }
    private func title(_ o: WristOuting) -> Text {
        if page == .controls { return Text(verbatim: "") }
        if o.shown.paused { return Text(tr("Paused")) }
        if page == .now, let s = o.stage, let a = s.round, let b = s.rounds { return Text(tr("\(a) of \(b)")) }
        return Text(Image(systemName: o.what.kind.icon)).accessibilityLabel(o.what.kind.name)
    }
}

/// The step under way, or without steps the numbers. With steps the crown, or a tap, turns to the numbers and back.
private struct NowPage: View {
    var outing: WristOuting, heart: Int?, zone: Int?
    @State private var turn = 0.0
    var body: some View {
        let stage = outing.stage
        Group {
            if let stage, turn < 0.5 { StageFace(stage: stage, part: outing.aim?.part) } else { LiveFace(outing: outing, heart: heart, zone: zone) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).contentShape(.rect)
        .onTapGesture { if stage != nil { turn = turn < 0.5 ? 1 : 0 } }
        .focusable(stage != nil).focusEffectDisabled()
        .digitalCrownRotation($turn, from: 0, through: 1, by: 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: stage != nil)
    }
}

/// One large number, then the rest: how far, how long, the heart, and how much of it is done.
struct LiveFace: View {
    var outing: WristOuting, heart: Int?, zone: Int?
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x4) {
            Amount(reading: outing.first, size: 63, unit: 19)
            HStack(alignment: .firstTextBaseline) {
                Amount(reading: outing.second, size: 24, unit: 16)
                Spacer(minLength: Spacing.x8)
                Text(verbatim: outing.time).font(Wrist.number(24)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6).accessibilityLabel(tr("Moving time")).accessibilityValue(outing.time)
            }
            HStack(spacing: Spacing.x8) {
                HStack(spacing: Spacing.x8) {
                    Image(systemName: "heart.fill").font(.system(size: 17 * Wrist.scale)).foregroundStyle(Wrist.quiet)
                    Text(verbatim: heart.map(String.init) ?? "–").font(Wrist.number(24)).monospacedDigit()
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(tr("Heart rate")).accessibilityValue(heart.map(String.init) ?? tr("No heart rate yet"))
                Spacer(minLength: Spacing.x8)
                if let zone { Text(tr("Zone \(zone)")).font(Wrist.number(16)).foregroundStyle(Wrist.quiet) }
            }
            if let aim = outing.aim {
                HStack(spacing: Spacing.x12) {
                    Bar(part: aim.part)
                    if !aim.words.isEmpty { Text(verbatim: aim.words).font(Wrist.number(15)).foregroundStyle(Wrist.quiet).lineLimit(1) }
                }
                .padding(.top, Spacing.x4)
            }
        }
        .padding(.horizontal, Spacing.x8)
    }
}

/// A step of a workout: what to do, for how long, and what comes next.
struct StageFace: View {
    var stage: WristOuting.Stage, part: Double?
    var body: some View {
        VStack(spacing: Spacing.x8) {
            Text(verbatim: stage.word).font(Wrist.number(24)).foregroundStyle(Wrist.sea).lineLimit(1).minimumScaleFactor(0.6)
            Amount(reading: stage.left, size: 64, unit: 19)
            // More rounds than this are too thin to count.
            if let round = stage.round, let rounds = stage.rounds, rounds <= 12 { segments(round, rounds) } else if let part { Bar(part: part) }
            if let next = stage.next {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.x8) {
                    Text(tr("Next")).font(Wrist.number(15)).foregroundStyle(Wrist.quiet)
                    Text(verbatim: next).font(Wrist.number(18))
                }
                .lineLimit(1).minimumScaleFactor(0.6).padding(.top, Spacing.x8).accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, Spacing.x8)
    }
    private func segments(_ round: Int, _ rounds: Int) -> some View {
        HStack(spacing: Spacing.x4) {
            ForEach(1...rounds, id: \.self) { i in Capsule().fill(i > round ? Wrist.track : Wrist.sea.opacity(i < round ? 0.55 : 1)).frame(height: 6) }
        }
        .accessibilityHidden(true)
    }
}

/// Something has just happened: over everything for two seconds.
struct NewsFace: View {
    var news: News, down = false
    var body: some View {
        VStack(spacing: Spacing.x4) {
            Text(verbatim: news.title).font(Wrist.number(news.value.isEmpty ? 30 : 26)).foregroundStyle(down ? Wrist.dim : Wrist.sea).lineLimit(3)
            if !news.value.isEmpty { Text(verbatim: news.value).font(Wrist.number(64)).monospacedDigit().foregroundStyle(down ? Wrist.dim : .white).lineLimit(1) }
            if !news.note.isEmpty { Text(verbatim: news.note).font(Wrist.number(17)).foregroundStyle(down ? Wrist.dim : Wrist.quiet).lineLimit(3) }
        }
        .multilineTextAlignment(.center).minimumScaleFactor(0.5).padding(.horizontal, Spacing.x8)
        .frame(maxWidth: .infinity, maxHeight: .infinity).background { Color.black.ignoresSafeArea() }
        .accessibilityElement(children: .combine)
    }
}

/// The wrist is down.
struct DownFace: View {
    var glance: WristRun.Glance
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x8) {
            Amount(reading: glance.first, size: 63, unit: 19, quiet: Wrist.dim)
            Amount(reading: glance.second, size: 29, unit: 17, quiet: Wrist.dim)
        }
        .foregroundStyle(Wrist.dim).padding(.horizontal, Spacing.x8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .navigationTitle { (glance.paused ? Text(tr("Paused")) : Text(Image(systemName: glance.kind.icon)).accessibilityLabel(glance.kind.name)).foregroundStyle(Wrist.dim) }
    }
}

/// Pause and finish. Finishing asks once more.
struct Controls: View {
    var outing: WristOuting, run: WristRun
    @State private var asked = false
    var body: some View {
        if asked { ask } else { buttons }
    }
    private var buttons: some View {
        let paused = outing.shown.paused
        return VStack(spacing: Spacing.x12) {
            Text(verbatim: outing.time).font(Wrist.number(33)).monospacedDigit().accessibilityLabel(tr("Moving time")).accessibilityValue(outing.time)
            HStack(alignment: .top, spacing: Spacing.x8) {
                round(paused ? tr("Resume") : tr("Pause"), paused ? "play.fill" : "pause.fill", first: true, run.toggle)
                round(tr("Finish"), "flag", first: false) { asked = true }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
    private func round(_ name: String, _ icon: String, first: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            VStack(spacing: Spacing.x8) {
                Image(systemName: icon).font(.system(size: 30 * Wrist.scale, weight: .semibold)).foregroundStyle(first ? Wrist.ink : .white)
                    .frame(width: 76 * Wrist.scale, height: 76 * Wrist.scale).background(first ? Wrist.sea : Wrist.button, in: .circle)
                Text(verbatim: name).font(Wrist.number(17)).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(width: 88 * Wrist.scale)
        }
        .buttonStyle(.plain).accessibilityLabel(name)
    }
    private var ask: some View {
        ScrollView {
            VStack(spacing: Spacing.x8) {
                Text(question).font(Wrist.words(20)).multilineTextAlignment(.center).padding(.bottom, Spacing.x4)
                Button(tr("Finish"), action: run.finish).buttonStyle(WideButton(first: true))
                Button(tr("Keep going")) { asked = false }.buttonStyle(WideButton())
            }
            .padding(.horizontal, Spacing.x8)
        }
    }
    private var question: String {
        switch outing.what.kind { case .run: tr("Finish this run?"); case .walk: tr("Finish this walk?"); case .hike: tr("Finish this hike?"); case .ride: tr("Finish this ride?") }
    }
}

/// The way on the map, around where they are: the crown goes nearer and further.
private struct WristMap: View {
    var outing: WristOuting, run: WristRun, shown: Bool
    @State private var camera = MapCameraPosition.automatic
    /// How far one sees, as a power of two in metres.
    @State private var zoom = 10.0
    /// Kept for some seconds: hours of way are not thinned out again every second.
    @State private var walked: [CLLocationCoordinate2D] = []
    @State private var ahead: [CLLocationCoordinate2D] = []

    var body: some View {
        let here = outing.here.map(\.spot), left = outing.left ?? outing.distance
        Map(position: $camera, interactionModes: []) {
            if ahead.count > 1 { MapPolyline(coordinates: ahead).stroke(Wrist.sea.opacity(0.5), lineWidth: 4) }
            if walked.count > 1 { MapPolyline(coordinates: walked).stroke(Wrist.sea, lineWidth: 5) }
            if let place = outing.what.going?.place.spot { Annotation("", coordinate: place) { Image(systemName: "flag.fill").font(.system(size: 18)).foregroundStyle(.white).shadow(color: .black, radius: 2) } }
            if let here { Annotation("", coordinate: here) { Circle().fill(Wrist.ink).stroke(.white, lineWidth: 4).frame(width: 18, height: 18) } }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        .mapControlVisibility(.hidden)
        .overlay(alignment: .bottom) {
            Amount(reading: left, size: 37, unit: 16, quiet: .white).padding(.bottom, Spacing.x24).padding(.top, Spacing.x24).padding(.horizontal, Spacing.x8).frame(maxWidth: .infinity)
                .background(LinearGradient(colors: [.clear, .black.opacity(0.85), .black], startPoint: .top, endPoint: .bottom))
        }
        .ignoresSafeArea()
        .focusable().focusEffectDisabled()
        .digitalCrownRotation($zoom, from: 8, through: 15, sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: false)
        .onChange(of: outing.here, initial: true) { look() }
        .onChange(of: zoom) { look() }
        .task(id: shown) {
            while shown, !Task.isCancelled {
                if let now = run.outing { walked = now.walked.map(\.spot); ahead = now.ahead.map(\.spot) }
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }
    private func look() {
        if let at = outing.here ?? outing.ahead.first { camera = .camera(MapCamera(centerCoordinate: at.spot, distance: exp2(zoom))) }
    }
}

private extension Point { var spot: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) } }
