import MetalKit
import SwiftUI

/// Metal source from a text file, compiled once on the phone.
@MainActor enum Shader {
    static let device = MTLCreateSystemDefaultDevice()
    static let queue = device?.makeCommandQueue()
    private static var made: [String: MTLRenderPipelineState] = [:]
    /// One triangle that covers the view.
    private static let page = """

    vertex float4 wholePage(uint i [[vertex_id]]) { return float4(float2((i << 1) & 2, i & 2) * 2. - 1., 0., 1.); }
    """
    /// The fragment function `name` in `file`.txt.
    static func pipeline(_ name: String, in file: String, vertex: String = "wholePage") -> MTLRenderPipelineState? {
        if let p = made[name] { return p }
        guard let device, let url = Bundle.main.url(forResource: file, withExtension: "txt"), let source = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        do {
            let library = try device.makeLibrary(source: source + page, options: nil), d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: vertex)
            d.fragmentFunction = library.makeFunction(name: name)
            d.colorAttachments[0].pixelFormat = .bgra8Unorm
            made[name] = try device.makeRenderPipelineState(descriptor: d)
        } catch { assertionFailure("\(file): \(error)") }
        return made[name]
    }
    static func draw<Input>(_ pipeline: MTLRenderPipelineState?, _ input: Input, vertices: Int = 3, in view: MTKView) {
        guard let pipeline, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let buffer = queue?.makeCommandBuffer(), let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        e.setRenderPipelineState(pipeline)
        withUnsafeBytes(of: input) {
            e.setVertexBytes($0.baseAddress!, length: MemoryLayout<Input>.stride, index: 0)
            e.setFragmentBytes($0.baseAddress!, length: MemoryLayout<Input>.stride, index: 0)
        }
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: vertices)
        e.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }
}

/// What a world knows about the run. The same layout as the uniforms in its source file:
///   struct WorldInput { float time, speed, heart, slope, turn, still; float2 size; };
/// `fragment float4 name(float4 position [[position]], constant WorldInput &in [[buffer(0)]])`
struct WorldInput {
    var time: Float = 0      // seconds, stops with the run
    var speed: Float = 0     // metres per second
    var heart: Float = 0     // beats per minute, 0 when not known
    var slope: Float = 0     // rise over the last 50 m, 0.06 is 6 percent
    var turn: Float = 0      // the next turn: -1 left to 1 right, growing over its last 80 m
    var still: Float = 0     // 1 under Reduce Motion
    var size: SIMD2<Float> = .zero
}

/// A full-screen Metal view for a mode's Live screen. The numbers are laid over it.
struct WorldView: UIViewRepresentable {
    @Environment(\.accessibilityReduceMotion) private var still
    var function: String, input: WorldInput, paused: Bool

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: Shader.device)
        view.colorPixelFormat = .bgra8Unorm
        view.delegate = context.coordinator
        view.isUserInteractionEnabled = false
        context.coordinator.pipeline = Shader.pipeline(function, in: function)
        return view
    }
    func updateUIView(_ view: MTKView, context: Context) {
        context.coordinator.input = input
        context.coordinator.input.still = still ? 1 : 0
        // A run lasts an hour: draw less when the phone is hot or low on power.
        let spare = ProcessInfo.processInfo.thermalState.rawValue < 2 && !ProcessInfo.processInfo.isLowPowerModeEnabled
        view.preferredFramesPerSecond = spare ? 60 : 30
        view.enableSetNeedsDisplay = still || paused
        view.isPaused = still || paused
        if still || paused { view.setNeedsDisplay() }
    }
    func makeCoordinator() -> Renderer { Renderer() }

    @MainActor final class Renderer: NSObject, MTKViewDelegate {
        var input = WorldInput()
        var pipeline: MTLRenderPipelineState?
        private var last = CACurrentMediaTime()

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
        func draw(in view: MTKView) {
            let now = CACurrentMediaTime()
            let time = view.isPaused ? clock : clock + Float(min(0.1, now - last))
            last = now; clock = time
            input.time = time
            input.size = [Float(view.drawableSize.width), Float(view.drawableSize.height)]
            Shader.draw(pipeline, input, in: view)
        }
        private var clock: Float = 0
    }
}
