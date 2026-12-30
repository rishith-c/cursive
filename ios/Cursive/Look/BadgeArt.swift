import SwiftUI

/// A badge: a tile and one thick, silky pen stroke that sweeps off its edge, as the app's own sign does. Drawn by Astra
/// (gpt-6.3-astra) on a square of 100; the strokes' own middle line is kept, so it is sharp at every size.
struct BadgeArt: View {
    var badge: Badge, earned: Bool
    init(_ badge: Badge, earned: Bool = true) { self.badge = badge; self.earned = earned }
    init(award: Award) { self.init(award.badge, earned: award.earned != nil) }

    var body: some View {
        let look = Look.of(badge), ink = earned ? look.ink : Color(hex: "#9AA1AB")
        GeometryReader { g in
            let side = min(g.size.width, g.size.height)
            ZStack {
                PenLine(pen: look.pen).stroke(ink, style: StrokeStyle(lineWidth: side * look.width / 100, lineCap: .round, lineJoin: .round))
                if let d = look.dot { Circle().fill(ink).frame(width: side * d.r / 50, height: side * d.r / 50).position(x: side * d.x / 100, y: side * d.y / 100) }
            }
            .frame(width: side, height: side)
            .background(earned ? look.ground : Kit.quiet).clipShape(.rect(cornerRadius: side * 0.23, style: .continuous))
        }
        // Its digits are never written backwards.
        .environment(\.layoutDirection, .leftToRight).aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
    }

    @MainActor struct Look {
        var ground: Color, ink: Color, width: Double, dot: (x: Double, y: Double, r: Double)?, pen: Pen
        init(_ ground: Color, ink: Color = Kit.ink, width: Double, dot: (x: Double, y: Double, r: Double)? = nil, _ path: String) {
            self.ground = ground; self.ink = ink; self.width = width; self.dot = dot; pen = Pen(path, CGSize(width: 100, height: 100))
        }
        /// Read once: a page of badges scrolls.
        private static let all = Dictionary(uniqueKeysWithValues: Badge.allCases.map { ($0, drawn($0)) })
        static func of(_ b: Badge) -> Look { all[b] ?? drawn(b) }

        private static let sky = Color(hex: "#7CC2FF")
        private static func drawn(_ b: Badge) -> Look {
            switch b {
            case .firstTracks: Look(sky, width: 14.5, "M16.5 38C17.82 56.95 21.29 78 38 78C51.85 78 60.55 65.14 70 55C82.43 41.67 94.69 27.94 110 18")
            case .oneMile: Look(sky, width: 14.5, "M18 42C33.7 38.38 47.04 28.77 59 18M59 18C55.32 31.72 50.21 45.05 47.5 59C45.64 68.55 51.16 78 60 78C82.36 78 93.08 53.7 110 40")
            case .fiveK: Look(sky, width: 12, "M47 22C39.5 24.01 31.66 24.21 24 23M24 23C21.83 31.5 19.67 40 17.5 48.5M17.5 48.5C24.56 44.75 33.2 43.51 38.5 49C44.79 55.51 42.02 66.25 34 72C28.31 76.08 20.76 77.12 15.3 73M71 20C66.17 38.67 61.33 57.33 56.5 76M89 40C82.39 49.1 72.26 54.71 61.5 58M73 55C75.62 63.58 77.54 74 86 74C96.35 74 102.39 63.85 110 57")
            case .tenK: Look(sky, width: 9.75, "M14 38.5C20.25 35.45 24.05 29.3 28.5 24M28.5 24C24.25 41.33 20 58.67 15.75 76M49.4 24C43.39 24 40.08 30.22 38.32 36.36C36.14 43.95 34.32 51.64 32.68 59.36C30.95 67.49 33.42 76 40.2 76C46.21 76 49.52 69.78 51.28 63.64C53.46 56.05 55.28 48.36 56.92 40.64C58.65 32.51 56.18 24 49.4 24M77 21C72.5 39.33 68 57.67 63.5 76M90.5 40C85.08 47.74 77.73 54.08 68.75 57M77.5 53C80.44 62.63 81.36 75 91 75C100.79 75 104.03 63.28 111 57")
            case .onFire: Look(sky, width: 12.5, "M29 41.5C23.48 47.5 19.5 53.39 19.5 61.25C19.5 74.19 30.3 85 45.5 85C69.7 85 90.9 57.6 82.8 30C76.15 42.5 66 50.9 51.5 51.5C57.4 37.5 58.5 24.5 51 13.5C47.54 24.5 36.82 33 29 41.5C19.11 52.25 8.79 68.5 -10 72")
            case .tenOnWheels: Look(sky, width: 12, dot: (66.5, 50, 6.5), "M15.25 39.5C22.51 35.96 27.22 29.07 32.5 23M32.5 23C28 41 23.5 59 19 77M81 67C86.51 59.95 88.5 50.95 88.5 42C88.5 31.38 81.15 22 71 22C54.31 22 44.5 39.63 44.5 58C44.5 68.46 51.18 78 61 78C69 78 76.05 73.33 81 67C89.76 55.79 99.19 44.96 111 37")
            case .highGround: Look(sky, width: 14, "M-10 81C3.07 79.86 13.93 71.51 23 62C35.04 49.37 44.5 34.62 54 20M54 20C61.13 41.96 56.4 74 80 74C93.7 74 100.6 59.42 111 51")
            case .hourOut: Look(sky, width: 12, "M76 66C81.37 59.82 85 52.18 85 44C85 28.16 71.22 16 55 16C32.91 16 15 33.91 15 56C15 71.84 28.78 84 45 84C57.5 84 67.75 75.49 76 66C86.72 53.67 96.42 40.16 110 31M50 50C51.33 44.33 52.67 38.67 54 33M50 50C53.5 52.17 57 54.33 60.5 56.5")
            case .firstLight: Look(sky, width: 12.5, "M24 70C22.25 55.77 32.89 43 47 43C58 43 67.73 50.32 70 61M-10 73C7.02 74.49 24.17 73.98 41 71C65.88 66.59 89.55 56.85 110 42M47 17C47 18.67 47 20.33 47 22M16 30C17.33 31.33 18.67 32.67 20 34M78 30C76.67 31.33 75.33 32.67 74 34")
            case .lastLight: Look(sky, width: 12, "M24 44C28.04 32.26 37.83 23 50 23C64.57 23 75.47 35.93 76 51M-10 49C0.91 45.24 12.47 44 24 44C41.97 44 59.03 52 77 52C88.35 52 99.48 49.25 110 45M24 62C41.67 61.38 58.33 70.31 76 70M42 81.5C47.3 82.53 52.62 83.53 58 84")
            case .fivePlaces: Look(sky, width: 13.5, dot: (50.5, 43, 9), "M42 82C34.36 69.29 21 59.05 21 44C21 27.64 37.37 17 55 17C68.25 17 79 27.75 79 41C79 60.71 58.31 70.58 42 82")
            case .backAgain: Look(sky, width: 14, "M-10 74C7.4 70.93 23.27 62.61 40 57C54.72 52.06 71 45.65 71 31C71 22.66 62.89 17 54 17C34.03 17 20 35.92 20 57C20 69.34 30.48 79 43 79C72.65 79 86.07 45.54 110 30")
            case .allFour: Look(sky, width: 13.5, "M47 18C42.56 26.01 37.43 33.62 32 41C26.94 47.88 21.6 54.55 16 61M16 61C29.98 62.72 44.11 64.45 58 62C76.64 58.72 92.91 48.37 108 37M74 21C68.56 41.31 63.09 61.6 58 82")
            case .sevenDays: Look(sky, width: 14.5, "M-10 49C2.06 34.63 17.37 22 36 22C50.39 22 64.88 25 79 22M79 22C69.32 31.03 59.89 40.36 52 51C45.28 60.07 39.73 70.04 37 81")
            case .hundredMiles: Look(sky, width: 9.65, "M14 38.5C20.25 35.45 24.05 29.3 28.5 24M28.5 24C24.25 41.33 20 58.67 15.75 76M49.1 24C43.11 24 39.93 30.27 38.17 36.4C35.99 43.99 34.17 51.68 32.53 59.4C30.81 67.5 33.17 76 39.9 76C45.89 76 49.07 69.73 50.83 63.6C53.01 56.01 54.83 48.32 56.47 40.6C58.19 32.5 55.83 24 49.1 24M80.75 24C74.76 24 71.58 30.27 69.82 36.4C67.64 43.99 65.82 51.68 64.18 59.4C62.46 67.5 64.82 76 71.55 76C77.54 76 80.72 69.73 82.48 63.6C84.66 56.01 86.48 48.32 88.12 40.6C89.84 32.5 87.48 24 80.75 24")
            }
        }
    }
}
