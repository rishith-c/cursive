import SwiftData
import SwiftUI

/// Apple Health or the Apple Watch as a page says it: its state in a word or two, and the one thing to do next.
struct Plug: Equatable {
    enum Next { case connect, health, watch }
    /// Nothing to say yet: Health is still being asked.
    var state: String?
    var on = false
    var next: Next?

    static func health(_ link: HealthLink?) -> Plug {
        switch link {
        case nil: Plug()
        case .unavailable: Plug(state: tr("Not on this device"))
        case .notAsked: Plug(state: tr("Not connected"), next: .connect)
        case .asked(saves: false): Plug(state: tr("Off"), next: .health)
        case .asked(saves: true): Plug(state: tr("Connected"), on: true)
        }
    }
    static func watch(_ state: WatchLink.State) -> Plug {
        switch state {
        case .none: Plug(state: tr("No watch paired"))
        case .missing: Plug(state: tr("Not installed"), next: .watch)
        case .ready, .joined: Plug(state: tr("Connected"), on: true)
        case .lost: Plug(state: tr("Not reachable"))
        }
    }
}

/// Apple Health and the Apple Watch plugged into the phone: how each stands, what goes over, and what to do next.
struct ConnectPage: View {
    @Environment(HealthImport.self) private var shared: HealthImport?
    @Environment(WatchLink.self) private var watch: WatchLink?
    /// Only where the app has made none.
    @State private var own: HealthImport?
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var type

    private var past: HealthImport? { shared ?? own }

    var body: some View {
        let health = Plug.health(past?.link), wrist = Plug.watch(watch?.state ?? .none)
        PaperPage(title: tr("Connect")) {
            if type.isAccessibilitySize {
                PlugRow(icon: "heart", fill: SkyLook.fog.gradient, name: tr("Apple Health"), plug: health, connect: connect)
                PlugRow(icon: "applewatch", fill: SkyLook.clear.gradient, name: "Apple Watch", plug: wrist)
            } else { plugs(health, wrist) }
            if health.next == .health { Text(tr("Health, your picture, Apps, Cursive")).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true).padding(.top, Spacing.x16) }
            if past?.link != .unavailable {
                SignGroup {
                    // Refused, none is saved.
                    if health.next != .health { SignLine("square.and.arrow.up", tr("Outings are saved as workouts"), end: .none) }
                    SignLine("heart", tr("Heart rate is read while you move"), end: .none)
                    if let past { before(past) }
                }
                .padding(.top, Spacing.x32)
            }
            if let watch, watch.state != .none {
                SignGroup {
                    SignLine("location", tr("GPS and heart rate from your wrist"), end: .none)
                    if watch.state != .missing { along(watch) }
                }
                .padding(.top, Spacing.x16)
            }
            SignLine("lock", tr("We never see any of it"), end: .none).padding(.top, Spacing.x16)
        }
        // Coming back from the Health app, it may stand differently.
        .task(id: phase) {
            guard phase == .active else { return }
            if past == nil { own = HealthImport(context) }
            await past?.look()
        }
    }

    private func connect() { Task { await past?.connect(); if past?.link == .asked(saves: true) { Haptics.play(.click) } } }

    /// The phone, and a line from it to each of the two: whole once it is connected.
    private func plugs(_ health: Plug, _ wrist: Plug) -> some View {
        VStack(spacing: 0) {
            Image(systemName: "iphone").font(.system(size: 27, weight: .regular)).frame(width: 64, height: 64)
                .background(Circle().fill(Kit.paper.opacity(0.9))).overlay(Circle().strokeBorder(Kit.line)).accessibilityHidden(true)
            HStack(alignment: .top, spacing: 0) {
                PlugColumn(icon: "heart", fill: SkyLook.fog.gradient, name: tr("Apple Health"), plug: health, first: true, connect: connect)
                PlugColumn(icon: "applewatch", fill: SkyLook.clear.gradient, name: "Apple Watch", plug: wrist, first: false)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// The workouts from before: on their way in, there to be brought in, in already, or none.
    @ViewBuilder private func before(_ past: HealthImport) -> some View {
        if let going = past.going {
            NavigationLink { ImportPage(past: past) } label: { SignLine("tray.and.arrow.down", tr("Bring in workouts"), value: tr("\(going.done) of \(going.of)")) }.accessibilityIdentifier("bringIn")
        } else if let found = past.found {
            if found.count > 0 {
                NavigationLink { ImportPage(past: past) } label: { SignLine("tray.and.arrow.down", tr("Bring in workouts"), under: tr("\(found.count) workouts found")) }.accessibilityIdentifier("bringIn")
            } else if past.here > 0 { SignLine("checkmark", tr("\(past.here) workouts added"), end: .none) }
            else { SignLine("tray.and.arrow.down", tr("No workouts found"), end: .none) }
        }
    }
    private func along(_ watch: WatchLink) -> some View {
        Toggle(isOn: Binding { watch.along } set: { watch.along = $0 }) { SignLine("applewatch", tr("Start on my watch too"), end: .none) }.toggleStyle(KitSwitch()).accessibilityIdentifier("watchAlong")
    }
}

/// What is left to do for one of the two, as a small button. Nothing where nothing helps.
struct PlugButton: View {
    var plug: Plug
    var connect: () -> Void = {}
    /// iOS could not open the Watch app: then it is said where to go.
    @State private var closed = false
    @Environment(\.openURL) private var openURL
    var body: some View {
        if let next = plug.next {
            if closed { Text(tr("Open the Watch app on this iPhone")).kitType(.secondary).foregroundStyle(Kit.muted).fixedSize(horizontal: false, vertical: true) }
            else {
                Button(Self.words(next)) { go(next) }.buttonStyle(InkPill()).accessibilityIdentifier("plug")
            }
        }
    }
    static func words(_ next: Plug.Next) -> String { switch next { case .connect: tr("Connect"); case .health: tr("Open Health"); case .watch: tr("Install on your watch") } }
    private func go(_ next: Plug.Next) {
        switch next {
        case .connect: connect()
        case .health: if let url = URL(string: "x-apple-health://") { openURL(url) }
        case .watch: if let url = URL(string: "itms-watchs://") { openURL(url) { closed = !$0 } }
        }
    }
}

/// One of the two in a line: its sign, its name, how it stands, and what to do next.
struct PlugRow: View {
    var icon: String, fill: LinearGradient, name: String, plug: Plug
    /// Its button stands elsewhere on the page.
    var quiet = false
    var connect: () -> Void = {}
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let large = type.isAccessibilitySize
        (large ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x12)) : AnyLayout(HStackLayout(spacing: Spacing.x16))) {
            HStack(spacing: Spacing.x16) {
                SkySign(icon: icon, fill: fill, size: 56)
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).kitType(.heading).lineLimit(large ? 2 : 1).minimumScaleFactor(0.8)
                    if let state = plug.state { Text(state).kitType(.secondary, 500).foregroundStyle(plug.on ? Kit.deep : Kit.muted) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .layoutPriority(1).accessibilityElement(children: .combine)
            if !large { Spacer(minLength: 0) }
            if plug.on { if !large { Image(systemName: "checkmark").font(.system(size: 17, weight: .semibold)).foregroundStyle(Kit.deep).accessibilityHidden(true) } }
            else if !quiet { PlugButton(plug: plug, connect: connect) }
        }
        .foregroundStyle(Kit.ink).frame(maxWidth: .infinity, minHeight: 76, alignment: .leading).padding(.vertical, large ? Spacing.x8 : 0)
    }
}

/// One of the two at the end of its line from the phone.
private struct PlugColumn: View {
    var icon: String, fill: LinearGradient, name: String, plug: Plug
    /// On the side where reading begins.
    var first: Bool
    var connect: () -> Void = {}
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        VStack(spacing: Spacing.x12) {
            ZStack {
                Wire(first: first).stroke(Kit.icon, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1, 7])).opacity(plug.on ? 0 : 1)
                Wire(first: first).trim(from: 0, to: plug.on ? 1 : 0).stroke(Kit.deep, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
            .frame(height: 56).padding(.bottom, -Spacing.x12).accessibilityHidden(true)
            .animation(still ? nil : .easeInOut(duration: 0.6), value: plug.on)
            SkySign(icon: icon, fill: fill, size: 72)
            VStack(spacing: Spacing.x4) {
                Text(name).kitType(.text, 700).foregroundStyle(Kit.ink)
                HStack(spacing: Spacing.x4) {
                    if plug.on { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).accessibilityHidden(true) }
                    Text(plug.state ?? " ").kitType(.secondary, 550)
                }
                .foregroundStyle(plug.on ? Kit.deep : Kit.muted)
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).accessibilityElement(children: .combine)
            PlugButton(plug: plug, connect: connect).multilineTextAlignment(.center)
        }
        .padding(.horizontal, Spacing.x4).frame(maxWidth: .infinity)
    }
}

/// From the phone above the middle of the page down to the middle of its column, round two corners.
private struct Wire: Shape {
    var first: Bool
    /// In Arabic, Hebrew and Urdu the columns change sides, and their lines with them.
    var layoutDirectionBehavior: LayoutDirectionBehavior { .mirrors }
    func path(in r: CGRect) -> Path {
        let from = first ? r.maxX : r.minX, bend = r.midY, round: CGFloat = 16
        return Path { p in
            p.move(to: CGPoint(x: from, y: r.minY))
            p.addArc(tangent1End: CGPoint(x: from, y: bend), tangent2End: CGPoint(x: r.midX, y: bend), radius: round)
            p.addArc(tangent1End: CGPoint(x: r.midX, y: bend), tangent2End: CGPoint(x: r.midX, y: r.maxY), radius: round)
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        }
    }
}

/// The workouts that are in Health already: how many, of which sport, and one button that brings them all in.
struct ImportPage: View {
    var past: HealthImport
    @Environment(\.dismiss) private var dismiss
    private static let colours = [Kit.deep, Color(hex: "#58ab9e"), Color(hex: "#b7d8d1"), Kit.track]

    var body: some View {
        PaperPage(title: title, under: since) {
            VStack(spacing: 0) {
                if let going = past.going { Bar(parts: [(going.done, Kit.deep), (going.of - going.done, Kit.track)]) }
                else if waits, let found = past.found { ready(found) }
            }
            // As tall as the sky behind it, which would end with it.
            .frame(minHeight: 320, alignment: .top)
        }
        .actionBar {
            if past.going == nil, waits { KitButton(text: tr("Not now"), style: .quiet) { dismiss() } }
        } main: {
            if past.going != nil { KitButton(text: tr("Stop")) { past.stop() } }
            else if waits { KitButton(text: tr("Add all")) { Haptics.play(.click); past.start() }.accessibilityIdentifier("addAll") }
            else if past.found != nil { KitButton(text: tr("Done")) { dismiss() } }
        }
        .task { if past.found == nil { await past.look() } }
    }
    private var waits: Bool { (past.found?.count ?? 0) > 0 }
    private var title: String {
        if let going = past.going { return tr("\(going.done) of \(going.of)") }
        if waits, let found = past.found { return tr("\(found.count) workouts found") }
        return past.here > 0 ? tr("\(past.here) workouts added") : past.found == nil ? tr("Bring in workouts") : tr("No workouts found")
    }
    private var since: String? { past.going == nil && waits ? past.found?.since.map { tr("Since \($0.formatted(.dateTime.month(.wide).year()))") } : nil }

    private func ready(_ found: Intake.Sum) -> some View {
        let kinds = found.byKind
        return VStack(alignment: .leading, spacing: 0) {
            Bar(parts: kinds.enumerated().map { ($1.count, Self.colours[$0]) }).padding(.bottom, Spacing.x16)
            ForEach(Array(kinds.enumerated()), id: \.offset) { i, k in
                if i > 0 { Hairline().padding(.leading, Spacing.x64) }
                HStack(spacing: Spacing.x16) {
                    Image(systemName: k.kind.icon).font(.system(size: 20)).foregroundStyle(i == 0 ? .white : Kit.ink).frame(width: 48, height: 48).background(Circle().fill(Self.colours[i])).accessibilityHidden(true)
                    Text(k.kind.name).kitType(.text, 600)
                    Spacer(minLength: Spacing.x8)
                    Text(k.count.formatted()).kitType(.text, 700).monospacedDigit()
                }
                .frame(minHeight: 64).accessibilityElement(children: .combine)
            }
        }
    }
}

/// A thin line in parts, each as long as its share.
private struct Bar: View {
    var parts: [(count: Int, colour: Color)]
    var body: some View {
        let all = parts.filter { $0.count > 0 }, sum = max(1, all.reduce(0) { $0 + $1.count })
        GeometryReader { g in
            let room = max(1, g.size.width - Spacing.x4 * CGFloat(max(0, all.count - 1)))
            HStack(spacing: Spacing.x4) { ForEach(all.indices, id: \.self) { i in Capsule().fill(all[i].colour).frame(width: max(8, room * CGFloat(all[i].count) / CGFloat(sum))) } }
        }
        .frame(height: 8).clipped().accessibilityHidden(true)
    }
}

/// Start, and beside it whether the watch starts along. A tap on the sign leaves the watch out, or takes it along again.
/// Without a watch that is ready there is only Start.
struct StartAlong<Start: View>: View {
    /// On the land, where signs are pale and tall.
    var land = false
    @ViewBuilder var start: Start
    @Environment(WatchLink.self) private var watch: WatchLink?
    var body: some View {
        HStack(spacing: Spacing.x12) {
            start
            if let watch, watch.state == .ready {
                let icon = watch.along ? "applewatch.radiowaves.left.and.right" : "applewatch.slash"
                Button { watch.along.toggle(); Haptics.play(.click) } label: { if land { WorldFace(icon: icon, side: 72) } else { RoundFace(icon: icon) } }
                    .buttonStyle(Pressed()).accessibilityLabel(tr("Start on my watch too")).accessibilityValue(watch.along ? tr("On") : tr("Off")).accessibilityIdentifier("startAlong")
            }
        }
    }
}
