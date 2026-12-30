import MapKit
import SwiftUI

/// The map: every place found near here as a photo on the real land, seen a little from the side. A tap picks one and its name stands at the foot; a tap on
/// that opens it. Pins that would touch are one with a count, and a tap on it zooms in until they part (audit 28).
struct GemMap: View {
    var finder: Finder
    @State private var open: Gem?
    @State private var chosen: Gem?
    /// The places under each pin, for the zoom shown.
    @State private var pins: [[Gem]] = []
    @State private var camera = MapCameraPosition.automatic
    /// A pin of several places was parted: the map stays there.
    @State private var parted = false
    @State private var size = CGSize.zero
    @State private var turn = 0.0
    @State private var filtering = false
    @State private var choosing = false
    @State private var leading = false
    @Namespace private var scope
    @AppStorage(World.named) private var names = false
    @AppStorage("hiddenKinds") private var hiddenKinds = ""
    @Environment(\.accessibilityReduceMotion) private var still
    private var places: [Gem] { (finder.feed + finder.more).filter { !Filters.off(hiddenKinds).contains($0.kind) } }

    var body: some View {
        MapReader { map in
            Map(position: $camera, scope: scope) {
                ForEach(pins, id: \.first?.id) { places in
                    if let gem = places.first {
                        Annotation(places.count == 1 ? gem.name : tr("\(gem.name) and \(places.count - 1) more"), coordinate: gem.coordinate) {
                            Button { if places.count == 1 { withAnimation(.easeOut(duration: 0.2)) { chosen = gem } } else { part(places) } } label: { pin(gem, count: places.count) }
                                .buttonStyle(Pressed()).accessibilityIdentifier("pin")
                                .accessibilityLabel(places.count == 1 ? gem.name : tr("\(gem.name), \(places.count) places")).accessibilityAddTraits(chosen?.id == gem.id ? .isSelected : [])
                        }
                        .annotationTitles(.hidden)
                    }
                }
                UserAnnotation()
            }
            .onMapCameraChange(frequency: .continuous) { turn = $0.camera.heading; group(map) }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0; overview(places) }
            .onChange(of: places.map(\.id), initial: true) { overview(places); group(map); if chosen == nil || !places.contains(where: { $0.id == chosen?.id }) { chosen = places.first } }
        }
        .mapStyle(.earth(names)).mapControls {}
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        // The clock is dark, and the land under it can be too.
        .overlay(alignment: .top) { WorkoutView.paper(.top).frame(height: Spacing.x64).ignoresSafeArea(edges: .top) }
        .overlay(alignment: .top) {
            HStack(spacing: Spacing.x8) {
                BackSign()
                Spacer(minLength: 0)
                // There once the map is turned: a tap puts north up again.
                MapCompass(scope: scope)
                RoundSign("slider.horizontal.3", Filters.word(hiddenKinds)) { filtering = true }
            }
            .padding(.horizontal, Kit.margin).padding(.top, Spacing.x8)
        }
        .mapScope(scope)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .background(Kit.paper)
        .navigationDestination(item: $open) { PlaceView(gem: $0, finder: finder) }
        .kitSheet(isPresented: $filtering) { Filters(hidden: $hiddenKinds) }
        .kitSheet(isPresented: $choosing) { TownSheet(finder: finder) }
        .task(id: chosen?.id) { if let chosen { await Roads.shared.measure(chosen) } }
    }

    /// The place picked, on paper over the foot of the map.
    private var foot: some View {
        Group {
            if let chosen {
                HStack(spacing: Spacing.x8) {
                    Button { open = chosen } label: { PlaceLine(gem: chosen, line: chosen.reach.isEmpty ? nil : chosen.reach).id(chosen.id) }.buttonStyle(Pressed()).accessibilityIdentifier("chosen")
                    RoundSign("arrow.triangle.turn.up.right.diamond", tr("Directions")) { leading = true }.overlay(Circle().strokeBorder(Kit.line)).accessibilityIdentifier("mapDirections")
                }
                .directions($leading, to: chosen, finder)
            } else if finder.feed.isEmpty, finder.needTown { KitButton(text: tr("Choose a town"), style: .quiet) { choosing = true } }
            else { Text(finder.feed.isEmpty ? finder.status ?? tr("Looking for places near you") : tr("Filters hide every place.")).kitType(.text).foregroundStyle(Kit.muted).frame(maxWidth: .infinity, minHeight: 64, alignment: .leading) }
        }
        .padding(.horizontal, Spacing.x16).padding(.vertical, Spacing.x4)
        .background(Kit.paper, in: .rect(cornerRadius: Kit.radius, style: .continuous)).shadow(color: .black.opacity(0.1), radius: 16, y: 4)
        .padding(.horizontal, Spacing.x16).padding(.bottom, Spacing.x8)
        // Whose places these are, on the map's own corner, across from Apple's line.
        .overlay(alignment: .topTrailing) { credit.padding(.trailing, Spacing.x16).alignmentGuide(.top) { $0[.bottom] - 8 } }
    }

    /// On paper: the land under it can be of any colour.
    private var credit: some View { Sources(weather: false).lineLimit(1).padding(.horizontal, Spacing.x12).background { Kit.paper.opacity(0.86).padding(.vertical, Spacing.x8).clipShape(.capsule) }.dynamicTypeSize(...DynamicTypeSize.xxxLarge) }

    /// All of the places at once, until somebody has moved the map.
    private func overview(_ places: [Gem]) {
        guard !parted, !camera.positionedByUser, let view = view(of: places, turn: 0, nearest: 4_000) else { return }
        camera = view
    }
    /// As near as the places of one pin need to stand apart.
    private func part(_ places: [Gem]) {
        guard let view = view(of: places, turn: turn, nearest: 300) else { return }
        parted = true
        withAnimation(still ? nil : .default) { camera = view }
    }
    private func view(of places: [Gem], turn: Double, nearest: Double) -> MapCameraPosition? {
        guard size.height > 0, !places.isEmpty else { return nil }
        return .camera(MapCamera(Gaze.whole(places.map { Point($0.coordinate) }, turn: turn, tilt: 35, aspect: size.width / size.height, room: CGRect(x: 0.2, y: 0.24, width: 0.6, height: 0.42), nearest: nearest).camera()))
    }

    private func group(_ map: MapProxy) {
        let new = MapPins.groups(places) { map.convert($0.coordinate, to: .local) }
        if new.map({ $0.map(\.id) }) != pins.map({ $0.map(\.id) }) { pins = new }
    }

    /// The small copy, kept in memory: the large one takes some 4 MB for each pin.
    @ViewBuilder private func small(_ shot: Shot) -> some View {
        if let image = Photos.tinyImage(shot) { Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() } } else { Photo(shot: shot) }
    }
    /// A place with no photo of its own gets a plain pin, not a stand-in photo.
    private func pin(_ gem: Gem, count: Int = 1) -> some View {
        let on = count == 1 && chosen?.id == gem.id
        return Group {
            if let shot = Shot.pin(gem.shot) { small(shot).frame(width: on ? 56 : 40, height: on ? 56 : 40) }
            else { Circle().fill(Kit.ink).frame(width: count > 1 ? 40 : on ? 24 : 12, height: count > 1 ? 40 : on ? 24 : 12) }
        }
        .clipShape(.circle).overlay(Circle().strokeBorder(on ? Kit.accent : Kit.paper, lineWidth: on ? 3 : 2)).shadow(color: .black.opacity(0.16), radius: 4, y: 2)
        .frame(width: 56, height: 56)
        .overlay(alignment: .topTrailing) {
            if count > 1 {
                Text(count.formatted()).font(Font(Kit.uiFont("Inter", 13, 700))).foregroundStyle(Kit.ink).frame(minWidth: 20, minHeight: 20)
                    .background(Kit.paper, in: .circle).offset(y: Spacing.x4)
            }
        }
        .contentShape(.circle)
    }
}

extension MapStyle {
    /// Apple's pictures of the earth from above on its real heights, like `World`: with the names of towns and roads where
    /// they are wanted, and never with shops or restaurants.
    static func earth(_ names: Bool) -> MapStyle { names ? .hybrid(elevation: .realistic, pointsOfInterest: .excludingAll) : .imagery(elevation: .realistic) }
}

/// Which places share a pin.
enum MapPins {
    /// A pin and the least gap beside it, count badge included.
    static let apart: CGFloat = 56
    /// Each place joins the first pin it would touch, in the feed's order, so the best place leads its pin.
    static func groups(_ gems: [Gem], at point: (Gem) -> CGPoint?) -> [[Gem]] {
        var pins: [(at: CGPoint, places: [Gem])] = []
        for g in gems {
            guard let p = point(g) else { pins.append((CGPoint(x: CGFloat.infinity, y: 0), [g])); continue }
            if let i = pins.firstIndex(where: { hypot($0.at.x - p.x, $0.at.y - p.y) < apart }) { pins[i].places.append(g) }
            else { pins.append((p, [g])) }
        }
        return pins.map(\.places)
    }
}
