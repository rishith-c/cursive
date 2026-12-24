import SwiftUI

/// The land of a place through one day: slide the hour and the real sun moves over the measured ground. For a place where
/// there is no outing yet. Turned and brought nearer by hand like the land of an outing.
struct DayLand: View {
    var place: Point
    /// The hour it opens at; its day is the day shown.
    var opens: Date
    /// The forecast, if there is one. Cloud dims the sun and pales the sky by its cover; without a forecast there is none.
    /// A forecast does not say how high the cloud lies, so none is drawn over the land.
    var hours: [SkyHour] = []
    var height: CGFloat = 360
    /// Not this place's to slide (Pro): the land stays at the hour it opens at, and this is offered instead.
    var unlock: (() -> Void)?
    /// Told once the hour is moved.
    var slid: () -> Void = {}
    @State private var minute: Int?
    @State private var land: Land?
    @State private var mover: LandMover
    @Environment(\.accessibilityReduceMotion) private var still

    init(place: Point, opens: Date, hours: [SkyHour] = [], height: CGFloat = 360, unlock: (() -> Void)? = nil, slid: @escaping () -> Void = {}) {
        self.place = place; self.opens = opens; self.hours = hours; self.height = height; self.unlock = unlock; self.slid = slid
        let here = Run(start: opens, mode: "hike", name: "", target: nil, samples: [Sample(t: 0, d: 0, climb: 0, height: nil, point: place, at: 0)])
        _mover = State(initialValue: LandMover(Replay(here, way: [0], unit: 1_000)))
    }

    var body: some View {
        let day = Day(place: place, opens: opens, hours: hours), now = min(max(minute ?? day.opening, day.span.lowerBound), day.span.upperBound)
        VStack(alignment: .leading, spacing: 0) {
            GeometryReader { g in
                let light = day.light(now), camera = land == nil ? nil : mover.flight.camera
                ZStack {
                    Kit.paper
                    if let land, let camera {
                        LinearGradient(stops: light.sky.map { .init(color: Color($0.colour), location: CGFloat($0.at)) }, startPoint: .top, endPoint: .bottom)
                        LandSurface(land: land, camera: camera, light: light, edge: mover.flight.edge(camera), quiet: false, together: true).id(ObjectIdentifier(land)).transition(.opacity)
                        TouchPad(draws: { _ in false }, on: touched, reach: { mover.flight.held.reach }, pages: true)
                    }
                }
                .onChange(of: g.size, initial: true) { _, size in mover.change { $0.frame(aspect: Float(size.width / max(1, size.height)), room: .init(x: 0.5...0.5, y: 0.42...0.42)) } }
            }
            .frame(height: height).clipped()
            .accessibilityElement().accessibilityLabel("The land here at \(Say.time(day.date(now)))").accessibilityIdentifier("dayLand")
            VStack(alignment: .leading, spacing: 0) {
                Text(day.words(now)).kitType(.text, 550).foregroundStyle(Kit.ink).monospacedDigit().accessibilityIdentifier("dayWords")
                if let unlock {
                    KitButton(text: "See the light all day with Pro", style: .quiet, action: unlock).padding(.top, Spacing.x8).accessibilityIdentifier("dayUnlock")
                } else {
                SunPath(minute: Binding(get: { now }, set: { if minute == nil { slid() }; minute = $0 }), span: day.span, earliest: day.span.lowerBound, elevation: day.sun, cover: { day.cover($0) ?? 0 }, snaps: day.snaps, spoken: day.words(now))
                    .padding(.top, Spacing.x12).accessibilityIdentifier("dayHour")
                }
                if land != nil { Text(Relief.credit).kitType(.fine).foregroundStyle(Kit.muted).padding(.top, Spacing.x8) }
            }
            .padding(.horizontal, Spacing.margin).padding(.top, Spacing.x16)
        }
        .onChange(of: still, initial: true) { mover.change { $0.still = still } }
        .onAppear { mover.shown = true }.onDisappear { mover.shown = false }
        .task(id: place) {
            for patient in [false, true] {
                guard let made = try? await Land.load(around: place.coordinate, span: Land.span(of: [place]), route: [], patient: patient), !Task.isCancelled, let top = made.point(place) else { return }
                if patient, made.ground.fine == nil { return }
                mover.change { $0.lay([top], place: top, ground: made.height) }
                withAnimation(still ? nil : .easeOut(duration: 0.35)) { land = made }
                if made.ground.fine != nil { return }
            }
        }
    }
    private func touched(_ t: TouchPad.Touch) {
        switch t {
        case .down: mover.change { $0.grab() }
        case .draw, .drawn: break
        case .turn(let d): mover.change { $0.turn(by: -d.x * 0.006, tilt: d.y * 0.004) }
        case .pinch(let k): mover.change { $0.pinch(to: k) }
        case .leave(let v): mover.change { $0.leave(turning: -v.x * 0.006) }
        case .twice: mover.change { $0.reset() }
        }
    }

    /// The day as numbers: the sun's, and the forecast's where it reaches.
    struct Day {
        var place: Point, start: Date, opening: Int, span: ClosedRange<Int>, rise: Int?, set: Int?
        private var covers: [(minute: Double, cover: Double)]
        init(place: Point, opens: Date, hours: [SkyHour], calendar: Calendar = .current) {
            let from = calendar.startOfDay(for: opens); self.place = place; start = from
            func minute(_ d: Date?) -> Int? { d.map { Int(($0.timeIntervalSince(from) / 60).rounded()) } }
            let edge = Sun.crossings(-6, on: opens, lat: place.lat, lon: place.lon, calendar: calendar), sun = Sun.crossings(-0.833, on: opens, lat: place.lat, lon: place.lon, calendar: calendar)
            rise = minute(sun.rise); set = minute(sun.set); opening = minute(opens)!
            // From an hour before first light to an hour after the last; the whole day where the sun does neither.
            if let a = minute(edge.rise), let b = minute(edge.set), a < b { span = max(0, a - 60)...min(1440, b + 60) } else { span = 0...1440 }
            covers = hours.map { ($0.date.timeIntervalSince(from) / 60, $0.cover) }.sorted { $0.minute < $1.minute }
        }
        func date(_ m: Int) -> Date { start + Double(m) * 60 }
        func sun(_ m: Double) -> Double { Sun.altitude(at: start + m * 60, lat: place.lat, lon: place.lon) }
        /// The share of the sky covered; nil where the forecast does not reach.
        func cover(_ m: Double) -> Double? {
            guard let b = covers.firstIndex(where: { $0.minute >= m }) else { return covers.last.flatMap { m - $0.minute <= 30 ? $0.cover : nil } }
            guard b > 0 else { return covers[0].minute - m <= 30 ? covers[0].cover : nil }
            let p = covers[b - 1], q = covers[b]
            guard q.minute - p.minute <= 180 else { return nil }
            return p.cover + (q.cover - p.cover) * (m - p.minute) / (q.minute - p.minute)
        }
        var snaps: [Int] { [rise, set].compactMap { $0 } }
        func light(_ m: Int) -> LandLight {
            var l = LandLight(at: date(m), lat: place.lat, lon: place.lon, whole: true)
            l.cloud(Float(cover(Double(m)) ?? 0)); return l
        }
        @MainActor func words(_ m: Int) -> String {
            let sun = m == rise ? "Sunrise" : m == set ? "Sunset" : nil
            return [Say.time(date(m)), sun, cover(Double(m)).map { "Forecast: \(Int(($0 * 100).rounded()))% cloud" }].compactMap { $0 }.joined(separator: " · ")
        }
    }
}

extension LandLight {
    /// Under cloud the sun throws less of a shadow and less warmth, and the sky is paler.
    mutating func cloud(_ cover: Float) {
        let c = min(max(cover, 0), 1)
        shadow *= 1 - 0.85 * c; warm *= 1 - 0.8 * c; grey = c
    }
}
