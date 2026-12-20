import MetalKit
import SwiftUI

/// What a world knows about the run. The same layout as the uniforms in its .metal file:
///   struct WorldInput { float time, speed, heart, slope, turn, still; float2 size; };
/// `fragment half4 name(float4 position [[position]], constant WorldInput &in [[buffer(0)]])`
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
        let view = MTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.colorPixelFormat = .bgra8Unorm_srgb
        view.delegate = context.coordinator
        view.isUserInteractionEnabled = false
        context.coordinator.prepare(view, function)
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
        private var queue: MTLCommandQueue?, pipeline: MTLRenderPipelineState?, last = CACurrentMediaTime()

        func prepare(_ view: MTKView, _ function: String) {
            guard let device = view.device, let library = device.makeDefaultLibrary() else { return }
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: "worldPage")
            d.fragmentFunction = library.makeFunction(name: function)
            d.colorAttachments[0].pixelFormat = view.colorPixelFormat
            pipeline = try? device.makeRenderPipelineState(descriptor: d)
            queue = device.makeCommandQueue()
        }
        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
        func draw(in view: MTKView) {
            let now = CACurrentMediaTime()
            let time = view.isPaused ? clock : clock + Float(min(0.1, now - last))
            last = now; clock = time
            guard let pipeline, let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
                  let buffer = queue?.makeCommandBuffer(), let e = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
            input.time = time
            input.size = [Float(view.drawableSize.width), Float(view.drawableSize.height)]
            e.setRenderPipelineState(pipeline)
            e.setFragmentBytes(&input, length: MemoryLayout<WorldInput>.stride, index: 0)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            e.endEncoding()
            buffer.present(drawable)
            buffer.commit()
        }
        private var clock: Float = 0
    }
}
