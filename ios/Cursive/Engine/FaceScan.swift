import AVFoundation
import CoreImage
import Vision

// Your face for your avatar, seen by the front camera. Everything here happens on the phone: a frame is looked at and
// forgotten, only the best picture so far is held in memory, and nothing is written down before the person saves it.

/// One face as the round window shows it: the window is a square of 1 by 1, y down, seen as in a mirror.
struct FaceSeen: Equatable, Sendable {
    var box: CGRect
    /// How far the head is turned, in degrees: below zero to the person's own left, which is the left of a mirror too.
    var turn = 0.0
    /// Too little light for a picture. The camera says so, or a face that is all but black: how dark a skin is says nothing
    /// about the light.
    var dark = false
    /// How good a picture of this face it is, 0 to 1. Only good for comparing two pictures of the same face.
    var quality = 0.5

    /// Where Vision's box (a share of the whole frame, y up) lies in the square in the middle of that frame.
    static func window(_ box: CGRect, in frame: CGSize) -> CGRect {
        let side = min(frame.width, frame.height)
        return CGRect(x: (box.minX * frame.width - (frame.width - side) / 2) / side, y: ((1 - box.maxY) * frame.height - (frame.height - side) / 2) / side,
                      width: box.width * frame.width / side, height: box.height * frame.height / side)
    }
    /// How far a head is turned, from where its nose stands between its eyes. A tilted head changes nothing: it is measured
    /// along the line of the eyes. (Vision's own angle is off by several degrees near zero, and so has no side there.)
    static func turn(eyes a: CGPoint, _ b: CGPoint, nose: CGPoint) -> Double {
        let (l, r) = a.x < b.x ? (a, b) : (b, a), wide = hypot(r.x - l.x, r.y - l.y)
        guard wide > 0 else { return 0 }
        let along = ((nose.x - (l.x + r.x) / 2) * (r.x - l.x) + (nose.y - (l.y + r.y) / 2) * (r.y - l.y)) / (wide * wide)
        // The nose stands a little less than half as far in front of the eyes as they are apart.
        return atan(along / 0.45) * 180 / .pi
    }
    /// How light a face is: the mean of its brightness, with the corners of its box left out.
    static func light(of frame: CVPixelBuffer, in box: CGRect) -> Double {
        CVPixelBufferLockBaseAddress(frame, .readOnly); defer { CVPixelBufferUnlockBaseAddress(frame, .readOnly) }
        guard let start = CVPixelBufferGetBaseAddressOfPlane(frame, 0) else { return 0 }
        let wide = CVPixelBufferGetWidthOfPlane(frame, 0), high = CVPixelBufferGetHeightOfPlane(frame, 0), row = CVPixelBufferGetBytesPerRowOfPlane(frame, 0)
        var sum = 0.0, count = 0.0
        for i in 0..<24 {
            for j in 0..<24 where hypot(Double(i) - 11.5, Double(j) - 11.5) < 12 {
                // The box counts from the foot, the picture from the top.
                let x = Int((box.minX + box.width * (Double(i) + 0.5) / 24) * Double(wide)), y = Int((1 - box.minY - box.height * (Double(j) + 0.5) / 24) * Double(high))
                guard x >= 0, y >= 0, x < wide, y < high else { continue }
                sum += Double(start.load(fromByteOffset: y * row + x, as: UInt8.self)) / 255; count += 1
            }
        }
        return count > 0 ? sum / count : 0
    }
}

/// The scan in its steps: look ahead, turn a little to one side, then to the other, and hold still. It says how far it is
/// and the one thing to do now. It never sees a picture.
struct FaceScan: Equatable, Sendable {
    enum Step: Int, CaseIterable, Sendable { case ahead, left, right, still }
    enum Hint: Sendable, CaseIterable {
        case ahead, left, right, still
        /// What is in the way: no face in the window, too far, too near, too dark, somebody else beside it.
        case centre, closer, back, light, alone
    }
    /// The marks round the window: a third for each of the first three steps.
    static let ticks = 96
    /// A slight turn, in degrees.
    static let turned = 14.0
    /// Whoever cannot turn their head, or not look straight ahead, is not kept waiting: after this many seconds a step passes
    /// by itself.
    static let patience = 8.0

    private(set) var step = Step.ahead
    /// How far this step is, 0 to 1. It never goes back.
    private(set) var done = 0.0
    private(set) var hint = Hint.ahead
    private(set) var finished = false
    private var waited = 0.0
    private var last: TimeInterval?
    /// Another hint that wants to be said, and since when: the line must not flicker.
    private var next: Hint?
    private var since = 0.0

    var filled: Int { step == .still ? Self.ticks : step.rawValue * Self.ticks / 3 + Int(done * Double(Self.ticks) / 3) }

    /// What the camera sees now, at `time` in seconds.
    mutating func look(_ faces: [FaceSeen], at time: TimeInterval) {
        // A camera that stood still for a moment does not make up for it.
        let passed = min(0.25, max(0, time - (last ?? time)))
        last = time
        guard !finished else { return }
        if let wrong = wrong(faces) { say(wrong, at: time, after: 0.6); if step == .still { wait(passed) }; return }
        say(own, at: time, after: 0.3)
        let turn = faces.max { $0.box.width < $1.box.width }?.turn ?? 0
        switch step {
        case .ahead:
            waited += passed
            if abs(turn) < 10 || waited > Self.patience { done = min(1, done + passed) }
        case .left, .right:
            waited += passed
            done = max(done, min(1, (step == .left ? -turn : turn) / Self.turned))
            if waited > Self.patience { done = min(1, done + passed) }
        case .still:
            if abs(turn) < 10 { done = min(1, done + passed / 0.8) } else { wait(passed) }
        }
        if done >= 1 { go(at: time) }
    }

    /// The best picture is there already since the first step: nobody has to come back to the middle for it.
    private mutating func wait(_ passed: Double) { waited += passed; if waited > 3 { finished = true } }
    private mutating func go(at time: TimeInterval) {
        guard let on = Step(rawValue: step.rawValue + 1) else { finished = true; return }
        step = on; done = 0; waited = 0
        say(own, at: time, after: 0)
    }
    private var own: Hint { switch step { case .ahead: .ahead; case .left: .left; case .right: .right; case .still: .still } }
    private mutating func say(_ h: Hint, at time: TimeInterval, after wait: Double) {
        if h == hint { next = nil; return }
        if next != h { next = h; since = time }
        if time - since >= wait { hint = h; next = nil }
    }
    private func wrong(_ faces: [FaceSeen]) -> Hint? {
        guard let face = faces.max(by: { $0.box.width < $1.box.width }) else { return .centre }
        // Somebody far behind is nobody's business.
        if faces.count(where: { $0.box.width > face.box.width * 0.55 }) > 1 { return .alone }
        // A turned head is narrower, and stands beside the middle.
        let turning = step == .left || step == .right
        if face.box.width < (turning ? 0.2 : 0.25) { return .closer }
        if face.box.width > 0.78 { return .back }
        if hypot(face.box.midX - 0.5, face.box.midY - 0.5) > (turning ? 0.28 : 0.2) { return .centre }
        return face.dark ? .light : nil
    }
}

/// Which picture is the best so far: looking ahead, light, and as sharp as Vision finds it.
struct BestFace: Sendable {
    private(set) var score = -Double.infinity
    /// Whether this one is taken in place of the last. A hair better is not worth the work.
    mutating func takes(_ face: FaceSeen) -> Bool {
        guard !face.dark, hypot(face.box.midX - 0.5, face.box.midY - 0.5) <= 0.24 else { return false }
        let new = face.quality - abs(face.turn) / 30
        guard new > score + 0.02 else { return false }
        score = new
        return true
    }
}

/// The picture a scan or a chosen photo ends with, and where the face is in it, in its own pixels and y down, where one was found.
struct FacePicture: @unchecked Sendable, Equatable {
    var image: CGImage
    var face: CGRect?
    var size: CGSize { CGSize(width: image.width, height: image.height) }
    static func == (a: Self, b: Self) -> Bool { a.image === b.image }
}

/// The front camera while the scan is open. It looks at one frame at a time, on a queue of its own, and says what it sees.
final class FaceCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "app.cursive.face", qos: .userInitiated)
    private let output = AVCaptureVideoDataOutput()
    private let drawing = CIContext(options: [.cacheIntermediates: false])
    // Only on the queue.
    private var best = BestFace(), picture: FacePicture?, ready = false, seen: AsyncStream<[FaceSeen]>.Continuation?

    /// The one in front, for its picture alone: never its depth (Apple's TrueDepth), which nobody needs for an avatar. nil on a
    /// simulator, or where a rule on this phone forbids the camera.
    static var device: AVCaptureDevice? {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .builtInUltraWideCamera], mediaType: .video, position: .front).devices.first
    }

    /// The camera on, and what it sees from now on: only the newest.
    func start() -> AsyncStream<[FaceSeen]> {
        let (sights, seen) = AsyncStream.makeStream(of: [FaceSeen].self, bufferingPolicy: .bufferingNewest(1))
        queue.async { [self] in
            self.seen = seen
            if !ready { ready = prepare() }
            // Nothing will ever come: the page hears it.
            guard ready else { seen.finish(); return }
            if !session.isRunning { session.startRunning() }
        }
        return sights
    }
    /// The camera off, and what it saw forgotten.
    func stop() { queue.async { [self] in if session.isRunning { session.stopRunning() }; picture = nil; best = BestFace(); seen = nil } }
    /// The best picture of the scan.
    func take() async -> FacePicture? { await withCheckedContinuation { c in queue.async { [self] in c.resume(returning: picture) } } }
    /// The frames turned as the preview is, so that a face stands upright in both.
    func turn(to angle: CGFloat) {
        queue.async { [self] in if let c = output.connection(with: .video), c.videoRotationAngle != angle, c.isVideoRotationAngleSupported(angle) { c.videoRotationAngle = angle } }
    }

    private func prepare() -> Bool {
        guard let device = Self.device, let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration(); defer { session.commitConfiguration() }
        session.sessionPreset = session.canSetSessionPreset(.hd1920x1080) ? .hd1920x1080 : .high
        guard session.canAddInput(input), session.canAddOutput(output) else { return false }
        session.addInput(input); session.addOutput(output)
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        if let c = output.connection(with: .video) {
            if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
            // As in a mirror, so the picture that is kept is the one that was seen.
            if c.isVideoMirroringSupported { c.automaticallyAdjustsVideoMirroring = false; c.isVideoMirrored = true }
        }
        // A face at arm's length fills the window.
        if (try? device.lockForConfiguration()) != nil { device.videoZoomFactor = min(1.25, device.activeFormat.videoMaxZoomFactor); device.unlockForConfiguration() }
        return true
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let frame = CMSampleBufferGetImageBuffer(buffer) else { return }
        let size = CGSize(width: CVPixelBufferGetWidth(frame), height: CVPixelBufferGetHeight(frame)), eye = VNImageRequestHandler(cvPixelBuffer: frame, orientation: .up)
        let faces = Self.faces(eye, size) { atItsEnd || FaceSeen.light(of: frame, in: $0) < 0.07 }
        if let face = faces.first, best.takes(face), let square = drawing.createCGImage(CIImage(cvPixelBuffer: frame), from: Self.square(size)) {
            picture = FacePicture(image: square, face: face.box.applying(CGAffineTransform(scaleX: CGFloat(square.width), y: CGFloat(square.height))))
        }
        seen?.yield(faces)
    }
    /// In a dark room the camera does all it can, and still the picture is too dark for it.
    private var atItsEnd: Bool { (session.inputs.first as? AVCaptureDeviceInput).map { $0.device.iso > $0.device.activeFormat.maxISO * 0.95 && $0.device.exposureTargetOffset < -0.7 } ?? false }

    /// The square in the middle of a frame.
    static func square(_ size: CGSize) -> CGRect {
        let side = min(size.width, size.height)
        return CGRect(x: ((size.width - side) / 2).rounded(), y: ((size.height - side) / 2).rounded(), width: side, height: side)
    }
    /// Every face in a picture, the largest first; that one with its turn and its quality.
    static func faces(_ eye: VNImageRequestHandler, _ size: CGSize, dark: (CGRect) -> Bool) -> [FaceSeen] {
        let find = VNDetectFaceRectanglesRequest()
        try? eye.perform([find])
        guard let found = find.results?.sorted(by: { $0.boundingBox.width > $1.boundingBox.width }), let first = found.first else { return [] }
        let marks = VNDetectFaceLandmarksRequest(), good = VNDetectFaceCaptureQualityRequest()
        marks.inputFaceObservations = [first]; good.inputFaceObservations = [first]
        try? eye.perform([marks, good])
        var face = FaceSeen(box: FaceSeen.window(first.boundingBox, in: size), dark: dark(first.boundingBox), quality: Double(good.results?.first?.faceCaptureQuality ?? 0))
        if let on = marks.results?.first?.landmarks, let a = middle(on.leftEye, size), let b = middle(on.rightEye, size), let nose = middle(on.nose, size) {
            face.turn = FaceSeen.turn(eyes: a, b, nose: nose)
        }
        return [face] + found.dropFirst().map { FaceSeen(box: FaceSeen.window($0.boundingBox, in: size)) }
    }
    private static func middle(_ region: VNFaceLandmarkRegion2D?, _ size: CGSize) -> CGPoint? {
        guard let all = region?.pointsInImage(imageSize: size), !all.isEmpty else { return nil }
        return CGPoint(x: all.reduce(0) { $0 + $1.x } / CGFloat(all.count), y: all.reduce(0) { $0 + $1.y } / CGFloat(all.count))
    }
}

/// One scan, from asking for the camera to the picture it ends with.
@MainActor @Observable final class FaceScanner {
    /// `denied`: the person said no, now or before. `none`: this phone has no camera to use.
    enum State { case asking, running, denied, none }
    private(set) var state = State.asking
    private(set) var scan = FaceScan()
    /// The best picture, once the scan is over.
    private(set) var picture: FacePicture?
    @ObservationIgnored let camera = FaceCamera()
    #if DEBUG
    /// Where the drawn face of the simulator is looking, in degrees; nil with a real camera.
    private(set) var acted: Double?
    #endif

    /// Runs until the picture is there or the page is left; then the camera is off.
    func run() async {
        scan = FaceScan(); picture = nil
        #if DEBUG
        if FaceDump.without || FaceDump.denied { state = FaceDump.denied ? .denied : .none; return }
        if FaceDump.acts { await act(); return }
        #endif
        guard FaceCamera.device != nil else { state = .none; return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined: guard await AVCaptureDevice.requestAccess(for: .video) else { state = .denied; return }
        default: state = .denied; return
        }
        state = .running
        let sights = camera.start(); defer { camera.stop() }
        for await faces in sights {
            scan.look(faces, at: ProcessInfo.processInfo.systemUptime)
            if scan.finished { break }
        }
        guard !Task.isCancelled else { return }
        guard scan.finished else { state = .none; return }
        picture = await camera.take()
        // Never without a good look ahead, so never without a picture. If it happens all the same: from the start.
        if picture == nil { await run() }
    }

    #if DEBUG
    /// The simulator has no camera: a drawn oval looks ahead, left and right, as a person would.
    private func act() async {
        state = .running
        let turns: [(until: Double, turn: Double)] = [(1.6, 0), (3.2, -16), (5.2, 16), (7.5, 0)]
        let start = ProcessInfo.processInfo.systemUptime
        var turn = 0.0
        while !Task.isCancelled, !scan.finished {
            let t = ProcessInfo.processInfo.systemUptime - start, aim = turns.first { t < $0.until }?.turn ?? 0
            turn += (aim - turn) * 0.12; acted = turn
            // Held at one moment for a picture.
            if let stop = FaceDump.stop, scan.filled >= stop { try? await Task.sleep(for: .seconds(0.2)); continue }
            scan.look(t < 0.4 ? [] : [FaceSeen(box: CGRect(x: 0.28, y: 0.26, width: 0.44, height: 0.48), turn: turn)], at: t)
            try? await Task.sleep(for: .seconds(1 / 30))
        }
        if scan.finished { picture = FaceDump.drawn }
    }
    #endif
}
