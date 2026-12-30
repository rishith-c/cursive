import ImageIO
import UIKit

/// The widgets' own small copies of the photos: the app's are out of their reach. One is fetched at a time and once for all
/// widgets, and kept as long as the app's note names it.
actor Shelf {
    static let shared = Shelf()
    private let folder = URL.cachesDirectory.appending(path: "photos")
    private var going: [String: Task<Bool, Never>] = [:]
    /// Wikimedia asked to wait: until then.
    private var rest = Date.distantPast

    /// `box`: how large it is drawn, in pixels, once its shape is known. Nil without a copy, and when none can be had now.
    func picture(_ photo: Glances.Photo, fetch: Bool, box: @Sendable (GlancePicture) -> CGSize) async -> GlancePicture? {
        let file = folder.appending(path: photo.file)
        if !FileManager.default.fileExists(atPath: file.path) {
            guard fetch, await get(photo, file) else { return nil }
        }
        let focus = photo.top.flatMap { top in photo.foot.map { (top + $0) / 2 } } ?? 0.42
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil), let p = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = p[kCGImagePropertyPixelWidth] as? CGFloat, let h = p[kCGImagePropertyPixelHeight] as? CGFloat, w > 0, h > 0 else { try? FileManager.default.removeItem(at: file); return nil }
        // Its shape first, turned as it is shown, then only the pixels that are drawn: a whole photo would take a widget's memory.
        let lies = (p[kCGImagePropertyOrientation] as? Int ?? 1) < 5, shape = GlancePicture(image: UIImage(), focus: focus, shape: lies ? w / h : h / w), drawn = box(shape)
        let make: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true,
                                     kCGImageSourceThumbnailMaxPixelSize: min(1_280, max(drawn.width, drawn.height).rounded(.up))]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, make as CFDictionary) else { return nil }
        return GlancePicture(image: UIImage(cgImage: image), focus: focus)
    }

    /// The copies of places the note does not name any more go.
    func keep(_ files: [String]) {
        for f in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where !files.contains(f.lastPathComponent) { try? FileManager.default.removeItem(at: f) }
    }

    private func get(_ photo: Glances.Photo, _ file: URL) async -> Bool {
        if let same = going[photo.file] { return await same.value }
        guard Date.now > rest else { return false }
        let before = going.values.first
        let task = Task { _ = await before?.value; return await load(photo.from, file) }
        going[photo.file] = task; defer { going[photo.file] = nil }
        return await task.value
    }
    private func load(_ url: URL, _ file: URL) async -> Bool {
        // The app writes the address. It is only ever a photo of Wikimedia Commons.
        guard url.scheme == "https", url.host() == "upload.wikimedia.org", Date.now > rest else { return false }
        var r = URLRequest(url: url, timeoutInterval: 12); r.setValue("Cursive/1.0 (iOS app)", forHTTPHeaderField: "User-Agent")
        guard let (data, answer) = try? await URLSession.shared.data(for: r), let http = answer as? HTTPURLResponse else { return false }
        if http.statusCode == 429 { rest = .now + min(6 * 3_600, max(60, http.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init) ?? 900)) }
        guard http.statusCode == 200, data.count < 3_000_000, CGImageSourceCreateWithData(data as CFData, nil).map(CGImageSourceGetCount) ?? 0 > 0 else { return false }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return (try? data.write(to: file, options: .atomic)) != nil
    }
}
