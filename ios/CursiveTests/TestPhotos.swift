import SwiftUI
import XCTest
@testable import Cursive

/// Photos every machine has, so a contrast test never has to skip: made-up ones at the extremes, and real ones the app
/// ships with.
enum TestPhotos {
    /// Three hills of different colour side by side under a sky, with fine dark and light grain.
    static func made(_ name: String) -> CGImage {
        let (sky, hills): ([CGFloat], [[CGFloat]]) = switch name {
        case "bright": ([0.98, 0.75, 0.35], [[0.95, 0.55, 0.1], [0.55, 0.8, 0.2], [0.3, 0.6, 0.95]])
        case "dark": ([0.05, 0.07, 0.12], [[0.02, 0.05, 0.02], [0.1, 0.03, 0.02], [0, 0, 0]])
        default: ([1, 1, 1], [[0.97, 0.98, 1], [1, 0.98, 0.95], [0.99, 1, 0.98]])
        }
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 1000), format: format).image { c in
            let fill = { (v: [CGFloat], r: CGRect) in UIColor(red: v[0], green: v[1], blue: v[2], alpha: 1).setFill(); c.fill(r) }
            fill(sky, CGRect(x: 0, y: 0, width: 1200, height: 1000))
            for (i, h) in hills.enumerated() { fill(h, CGRect(x: i * 400, y: 200, width: 400, height: 800)) }
            for x in stride(from: 0, to: 1200, by: 24) { fill(hills[x / 400].map { $0 * 0.6 }, CGRect(x: x, y: 200, width: 6, height: 800)) }
        }.cgImage!
    }

    /// The made ones and every sky photo in the app, by name.
    @MainActor static func all() throws -> [(name: String, photo: CGImage)] {
        try ["bright", "dark", "near-white"].map { ($0, made($0)) } + SkyPhotos.all.map { shot in
            (shot.file, try XCTUnwrap(Bundle.main.path(forResource: shot.file, ofType: nil).flatMap(UIImage.init(contentsOfFile:))?.cgImage, "\(shot.file) is not in the app"))
        }
    }

    /// Puts a photo where the app keeps its own, for the length of `body`.
    @MainActor static func with<T>(_ photo: CGImage, _ body: (Shot) async throws -> T) async throws -> T {
        try FileManager.default.createDirectory(at: Photos.folder, withIntermediateDirectories: true)
        let url = Photos.folder.appending(path: "test-\(UUID().uuidString).jpg")
        try UIImage(cgImage: photo).jpegData(compressionQuality: 0.95)!.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        return try await body(Shot(file: url.lastPathComponent, source: .commons, colours: [], quality: 1))
    }
}
