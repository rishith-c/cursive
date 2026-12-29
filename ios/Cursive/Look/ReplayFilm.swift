import AVFoundation
import CoreVideo
import Metal
import simd
import SwiftUI

/// The replay of an outing as an upright film, made on the phone from the same land, light and line as the page: about
/// twelve seconds as on the whole screen, a rest at each photo, the time and height at the foot, then date and distance. No sound.
@MainActor final class ReplayFilm {
    /// Metres left out at both ends, so a film gives away no home.
    nonisolated static let hidden = 200.0
    nonisolated static let width = 1080, height = 1920, rate = 30, ending = 2.4, travel = 10.0
    private static let scale: CGFloat = 3
    /// The page's window as a part of the picture, as on the largest phone.
    private static let window: Float = 1.15, part = Float(width) / Float(height) / window
    static var size: CGSize { CGSize(width: CGFloat(width) / scale, height: CGFloat(height) / scale) }

    private let run: Run, way: [Int], place: Point, name: String, facts: String, mark: Bool
    private let land: Land, top: SIMD3<Float>, pins: [(index: Int, image: UIImage?)]
    private var flight: LandFlight
    private let reel: Reel, gpu: LandGPU, canvas: FilmCanvas

    /// The drawn samples between the hidden ends. Fewer than two: nothing is left to show. Who first goes round the block, or
    /// forgets to finish at home, is still at the door after so many metres: it also begins and ends half as far from there in
    /// a straight line, which still leaves laps of a track.
    nonisolated static func part(_ run: Run, _ way: [Int], ends: Bool) -> [Int] {
        guard !ends, let first = way.first, let last = way.last, let from = run.samples[first].point, let to = run.samples[last].point else { return way }
        let a = run.samples[first].d + hidden, b = run.samples[last].d - hidden
        func clear(_ i: Int, of p: Point) -> Bool { run.samples[i].point.map { $0.distance(to: p) >= hidden / 2 } == true }
        guard let i = way.firstIndex(where: { run.samples[$0].d >= a && clear($0, of: from) }),
              let j = way.lastIndex(where: { run.samples[$0].d <= b && clear($0, of: to) }), i <= j else { return [] }
        return Array(way[i...j])
    }

    /// `ends`: the first and last stretch are shown too. `mark`: a small "Cursive" at the end.
    init?(run: Run, way all: [Int], photos: [(sample: Int, image: UIImage)], place: Point, name: String, facts: String, land: Land, ends: Bool, mark: Bool) {
        let way = Self.part(run, all, ends: ends)
        var replay = Replay(run, way: way, unit: 1_000)
        guard way.count > 1, replay.points.count == way.count, let top = land.point(place), let gpu = LandGPU.shared, let canvas = FilmCanvas(gpu) else { return nil }
        let on = replay.points.compactMap(land.point)
        guard on.count == way.count else { return nil }
        // A photo from the hidden part would tell where that was.
        pins = photos.filter { $0.sample >= way[0] && $0.sample <= way[way.count - 1] }
            .map { p in (way.indices.min { abs(way[$0] - p.sample) < abs(way[$1] - p.sample) } ?? 0, p.image) }
        replay.photos = pins.map(\.index)
        reel = Reel(replay, seconds: Self.travel)
        self.run = run; self.way = way; self.place = place; self.name = name; self.facts = facts; self.mark = mark; self.land = land; self.top = top; self.gpu = gpu; self.canvas = canvas
        flight = LandFlight(replay)
        flight.frame(aspect: Self.window, room: .init(y: 0.34...0.74), full: .init(x: 0.12...0.86, y: 0.34...0.56), part: Self.part)
        flight.enter()
        flight.lay(on, place: top, ground: land.height)
    }

    nonisolated static var frames: Int { Int((travel + ending) * Double(rate)) }

    /// Moves on to picture `k`. They are asked for one after the other.
    private func move(_ k: Int) {
        let t = Double(k) / Double(Self.rate)
        if k == 0 {
            // It begins behind the start; it does not fly there.
            flight.start(); return
        }
        flight.aim(t < Self.travel ? reel.place(t) : flight.replay.last)
        _ = flight.step(1 / Double(Self.rate))
    }
    private func draw(into buffer: CVPixelBuffer, words: Double) async throws {
        guard let camera = flight.camera else { throw CocoaError(.fileWriteUnknown) }
        let light = LandLight(at: flight.light, lat: place.lat, lon: place.lon, whole: true)
        let scene = LandScene(land, camera, light, aspect: Float(Self.width) / Float(Self.height), edge: flight.edge(camera), quiet: false, part: Self.part)
        try await canvas.draw(land, scene, light, into: buffer)
        CVPixelBufferLockBaseAddress(buffer, []); defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let c = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: Self.width, height: Self.height, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { throw CocoaError(.fileWriteUnknown) }
        c.translateBy(x: 0, y: CGFloat(Self.height)); c.scaleBy(x: Self.scale, y: -Self.scale)
        let size = Self.size, window = CGSize(width: size.width, height: size.height * CGFloat(Self.part)), on = { (p: SIMD3<Float>) in camera.on(p, window) }
        ReplayLine(points: flight.way.map(on), top: on(top), s: flight.s.x, pins: pins, clear: 40...430).draw(c, size)
        foot(c, size, CGFloat(words))
    }
    /// Paper at the foot, as on the whole screen: the place, and under it the time and the height there; at the end the date
    /// and the distance.
    private func foot(_ c: CGContext, _ size: CGSize, _ ended: CGFloat) {
        let paper = UIColor(Kit.paper), ink = UIColor(Kit.ink)
        if let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [paper.withAlphaComponent(0).cgColor, paper.cgColor] as CFArray, locations: [0, 1]) {
            c.drawLinearGradient(g, start: CGPoint(x: 0, y: 430), end: CGPoint(x: 0, y: 510), options: .drawsAfterEndLocation)
        }
        UIGraphicsPushContext(c); defer { UIGraphicsPopContext() }
        func write(_ words: String, _ font: UIFont, _ colour: UIColor, _ y: CGFloat) {
            var font = font
            func wide() -> CGFloat { (words as NSString).size(withAttributes: [.font: font]).width }
            // A long name gets smaller, and is never cut.
            while wide() > size.width - 2 * Kit.margin, font.pointSize > 8 { font = font.withSize(font.pointSize - 0.5) }
            (words as NSString).draw(at: CGPoint(x: Kit.margin, y: y - font.ascender), withAttributes: [.font: font, .foregroundColor: colour])
        }
        write(name, Kit.uiFont("Manrope", 28, 700), ink, 540)
        let spot = run.spot(way[min(max(0, Int(flight.s.x.rounded())), way.count - 1)])
        if ended < 1 { write([Say.time(spot.date, run.local), spot.height.map { tr("\(Say.height($0)) high") }].compactMap { $0 }.joined(separator: " · "), Kit.uiFont("Inter", 16, 550), ink.withAlphaComponent(1 - ended), 564) }
        if ended > 0 { write(facts, Kit.uiFont("Inter", 16, 550), ink.withAlphaComponent(ended), 564) }
        if mark, ended > 0 { write("Cursive", Kit.uiFont("Manrope", 14, 650), ink.withAlphaComponent(ended), 596) }
        // The film leaves the app, so whose heights it shows stays in it: as small as it can be read, on one line.
        write(Relief.credit, Kit.uiFont("Inter", 8, 400), UIColor(Kit.muted), 622)
    }

    /// The last picture, for the page before the film is made.
    func still() async throws -> UIImage {
        var made: CVPixelBuffer?
        CVPixelBufferCreate(nil, Self.width, Self.height, kCVPixelFormatType_32BGRA, FilmCanvas.kind as CFDictionary, &made)
        guard let made else { throw CocoaError(.fileWriteUnknown) }
        try await draw(into: made, words: 1)
        return try Self.image(made)
    }
    private static func image(_ b: CVPixelBuffer) throws -> UIImage {
        guard let c = CIContext().createCGImage(CIImage(cvPixelBuffer: b), from: CGRect(x: 0, y: 0, width: width, height: height)) else { throw CocoaError(.fileWriteUnknown) }
        return UIImage(cgImage: c)
    }

    /// Makes the film. Whole or not at all: cancelled, or failed, its file is gone. `done` is told the part made, 0 to 1.
    func make(done: (Double) -> Void) async throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "films"), part = folder.appending(path: "\(UUID().uuidString).part.mp4")
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let writer = try AVAssetWriter(outputURL: part, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: Self.width, AVVideoHeightKey: Self.height,
            AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 14_000_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel, AVVideoExpectedSourceFrameRateKey: Self.rate]])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: FilmCanvas.kind.merging([kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: Self.width, kCVPixelBufferHeightKey as String: Self.height]) { a, _ in a })
        writer.add(input)
        do {
            guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
            writer.startSession(atSourceTime: .zero)
            let all = Self.frames
            for k in 0..<all {
                while !input.isReadyForMoreMediaData {
                    try Task.checkCancellation()
                    guard writer.status == .writing else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
                    try await Task.sleep(for: .milliseconds(4))
                }
                try Task.checkCancellation()
                move(k)
                var next: CVPixelBuffer?
                guard let pool = adaptor.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &next) == kCVReturnSuccess, let next else { throw CocoaError(.fileWriteUnknown) }
                try await draw(into: next, words: min(1, max(0, (Double(k) / Double(Self.rate) - Self.travel - 0.5) / 0.6)))
                guard adaptor.append(next, withPresentationTime: CMTime(value: CMTimeValue(k), timescale: CMTimeScale(Self.rate))) else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
                done(Double(k + 1) / Double(all))
            }
            input.markAsFinished()
            await writer.finishWriting()
            try Task.checkCancellation()
            guard writer.status == .completed else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
            let whole = folder.appending(path: Self.file(name))
            try FileManager.default.moveItem(at: part, to: whole)
            // The writer can leave a working file of its own beside it.
            for other in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where other.lastPathComponent != whole.lastPathComponent { try? FileManager.default.removeItem(at: other) }
            return whole
        } catch {
            if writer.status == .writing { writer.cancelWriting() }
            try? FileManager.default.removeItem(at: part)
            throw error
        }
    }
    /// A name a file may have.
    nonisolated static func file(_ name: String) -> String {
        let safe = name.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>\n")).joined(separator: " ").trimmingCharacters(in: .whitespaces.union(.init(charactersIn: ".")))
        return "\(safe.isEmpty ? tr("Outing") : String(safe.prefix(60))).mp4"
    }
}

/// The land and its sky, drawn by Metal straight into a picture of the film.
@MainActor private final class FilmCanvas {
    static var kind: [String: Any] { [kCVPixelBufferMetalCompatibilityKey as String: true, kCVPixelBufferCGBitmapContextCompatibilityKey as String: true, kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] }
    private let gpu: LandGPU, cache: CVMetalTextureCache, many: MTLTexture, deep: MTLTexture, land: MTLTexture

    init?(_ gpu: LandGPU) {
        func texture(_ format: MTLPixelFormat, _ samples: Int) -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: ReplayFilm.width, height: ReplayFilm.height, mipmapped: false)
            d.usage = samples > 1 ? .renderTarget : [.renderTarget, .shaderRead]; d.sampleCount = samples; d.storageMode = .private
            if samples > 1 { d.textureType = .type2DMultisample }
            return gpu.device.makeTexture(descriptor: d)
        }
        var cache: CVMetalTextureCache?
        CVMetalTextureCacheCreate(nil, nil, gpu.device, nil, &cache)
        guard let cache, let many = texture(.bgra8Unorm, LandGPU.samples), let deep = texture(.depth32Float, LandGPU.samples), let land = texture(.bgra8Unorm, 1) else { return nil }
        self.gpu = gpu; self.cache = cache; self.many = many; self.deep = deep; self.land = land
    }
    func draw(_ l: Land, _ scene: LandScene, _ light: LandLight, into picture: CVPixelBuffer) async throws {
        var made: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, picture, nil, .bgra8Unorm, ReplayFilm.width, ReplayFilm.height, 0, &made)
        guard let made, let out = CVMetalTextureGetTexture(made), let buffer = gpu.queue.makeCommandBuffer() else { throw CocoaError(.fileWriteUnknown) }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = many; pass.colorAttachments[0].resolveTexture = land
        pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.depthAttachment.texture = deep; pass.depthAttachment.loadAction = .clear; pass.depthAttachment.storeAction = .dontCare; pass.depthAttachment.clearDepth = 1
        gpu.draw(l, scene, light, into: pass, buffer)
        gpu.sky(light, behind: land, into: out, buffer)
        await withCheckedContinuation { go in buffer.addCompletedHandler { _ in go.resume() }; buffer.commit() }
        // Left in the background the phone draws nothing: then there is no film, not a black one.
        guard buffer.status == .completed else { throw buffer.error ?? CocoaError(.fileWriteUnknown) }
        withExtendedLifetime(made) {}
    }
}

/// "Save film": what it will look like, whether the ends are shown, and the film itself.
struct FilmPage: View {
    var run: Run, place: Point, name: String, way: [Int], photos: [OutingPhotos.One]
    /// A small "Cursive" at the end.
    var mark = true
    @State private var ends = false
    @State private var land: Land?
    @State private var picture: UIImage?
    @State private var part: Double?
    @State private var work: Task<Void, Never>?
    @State private var made: Made?
    @State private var trouble: String?
    @State private var shares = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    private struct Made { var url: URL, ends: Bool }

    private var hidden: String { Say.units == .miles ? tr("650 ft") : tr("200 m") }
    private var tooShort: Bool { ReplayFilm.part(run, way, ends: ends).count < 2 }

    var body: some View {
        VStack(spacing: 0) {
            HStack { Text(tr("Save film")).kitType(.heading).accessibilityAddTraits(.isHeader); Spacer(); Button { dismiss() } label: { Image(systemName: "xmark") }.buttonStyle(Circled()).accessibilityLabel(tr("Close")) }
            ZStack {
                if let picture { Image(uiImage: picture).resizable().scaledToFit().clipShape(.rect(cornerRadius: Spacing.x16)).accessibilityLabel(tr("The end of the film")) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, Spacing.x16)
            if let trouble { Text(trouble).kitType(.text).lineHeight(.text).frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, Spacing.x8).accessibilityIdentifier("trouble") }
            if let part {
                ProgressView(value: part).tint(Kit.ink).frame(height: Spacing.x48).accessibilityLabel(tr("Making the film")).accessibilityIdentifier("making")
                KitButton(text: tr("Cancel"), style: .quiet) { stop() }
            } else {
                Toggle(tr("Show the first and last \(hidden)"), isOn: $ends).kitType(.text).toggleStyle(KitSwitch()).accessibilityIdentifier("ends")
                KitButton(text: made?.ends == ends ? tr("Share film") : tr("Save film"), enabled: land != nil && !tooShort) { if made?.ends == ends { shares = true } else { make() } }.padding(.top, Spacing.x8)
            }
        }
        .foregroundStyle(Kit.ink).padding(Kit.margin).background(Kit.paper)
        .task {
            let points = way.compactMap { run.samples[$0].point }
            land = try? await Land.load(around: place.coordinate, span: Land.span(of: points + [place]), route: points)
            await land?.photograph()
            if land == nil { trouble = tr("The land of this place is not on your iPhone yet. Connect to the internet to make the film.") }
            await look()
        }
        .onChange(of: ends) { Task { await look() } }
        // The phone draws nothing in the background: an unfinished film is dropped, never saved.
        .onChange(of: phase) { if phase == .background, part != nil { stop(); trouble = tr("The film was not finished. Keep Cursive open while it is made.") } }
        .onDisappear { stop() }
        .sheet(isPresented: $shares) { if let made { ShareSheet(items: [made.url]).ignoresSafeArea() } }
        .interactiveDismissDisabled(part != nil)
    }
    private func film() -> ReplayFilm? {
        guard let land else { return nil }
        return ReplayFilm(run: run, way: way, photos: photos.filter(\.pinned).map { ($0.index, $0.image) }, place: place, name: name,
                          facts: "\(Say.day(run.start, zone: run.local)) · \(Say.distance(run.metres))", land: land, ends: ends, mark: mark)
    }
    private func look() async {
        guard land != nil else { return }
        trouble = tooShort ? tr("This route is too short to leave out \(hidden) at both ends.") : nil
        if let one = try? await film()?.still() { picture = one }
    }
    private func make() {
        guard let film = film() else { return }
        trouble = nil; part = 0; let ends = ends
        // Making a film throws the one before it away.
        made = nil
        work = Task {
            do {
                let url = try await film.make { part = $0 }
                made = Made(url: url, ends: ends); part = nil; shares = true
            } catch is CancellationError { part = nil } catch { part = nil; if trouble == nil { trouble = tr("The film could not be made. Try again.") } }
        }
    }
    private func stop() { work?.cancel(); work = nil }
}

/// The phone's own share sheet.
struct ShareSheet: UIViewControllerRepresentable {
    var items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}
