import Foundation
import LoomCoreAnimation
import LoomCoreAnimationCA
import Metal
import QuartzCore

private struct SurfaceError: LocalizedError, CustomStringConvertible {
    let description: String
    var errorDescription: String? { description }
    init(_ description: String) { self.description = description }
}

@available(macOS 10.15, *)
final class AnimationSurface {
    let root = CALayer()
    private let texture: MTLTexture
    private let queue: MTLCommandQueue
    private let renderer: CARenderer
    private let clearPass = MTLRenderPassDescriptor()
    private var hasFrame = false
    var deviceID: UInt64 { texture.device.registryID }

    init(width: Int, height: Int) throws {
        guard (1...16384).contains(width), (1...16384).contains(height) else {
            throw SurfaceError("Invalid Metal surface size \(width) × \(height)")
        }
        guard let device = MTLCreateSystemDefaultDevice() else { throw SurfaceError("Animation rendering requires a Metal device") }
        guard let queue = device.makeCommandQueue() else { throw SurfaceError("Could not create the Metal command queue") }
        self.queue = queue
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = device.hasUnifiedMemory ? .shared : .managed
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            throw SurfaceError("Could not allocate the \(width) × \(height) Metal texture")
        }
        self.texture = texture
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { throw SurfaceError("Could not create the sRGB color space") }
        renderer = CARenderer(mtlTexture: texture, options: [kCARendererColorSpace: colorSpace, kCARendererMetalCommandQueue: queue])
        root.anchorPoint = .zero
        root.frame = CGRect(x: 0, y: 0, width: width, height: height)
        renderer.layer = root
        renderer.bounds = root.bounds
        clearPass.colorAttachments[0].texture = texture
        clearPass.colorAttachments[0].loadAction = .clear
        clearPass.colorAttachments[0].storeAction = .store
        clearPass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
    }

    func clear() {
        root.sublayers = nil
        CATransaction.flush()
    }

    func render() throws {
        hasFrame = false
        guard let clear = queue.makeCommandBuffer(), let encoder = clear.makeRenderCommandEncoder(descriptor: clearPass) else {
            throw SurfaceError("Could not encode the Metal surface clear")
        }
        encoder.endEncoding()
        clear.commit()
        CATransaction.flush()
        renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
        renderer.addUpdate(root.bounds)
        renderer.render()
        renderer.endFrame()
        guard let barrier = queue.makeCommandBuffer() else { throw SurfaceError("Could not create the Metal frame barrier") }
        barrier.commit()
        barrier.waitUntilCompleted()
        try check(clear, "Surface clear")
        try check(barrier, "Frame barrier")
        hasFrame = true
    }

    func pixels() throws -> [UInt8] {
        guard hasFrame else { throw SurfaceError("No completed animation frame to read") }
        if texture.storageMode == .managed {
            guard let buffer = queue.makeCommandBuffer(), let blit = buffer.makeBlitCommandEncoder() else {
                throw SurfaceError("Could not encode the Metal texture synchronization")
            }
            blit.synchronize(resource: texture)
            blit.endEncoding()
            buffer.commit()
            buffer.waitUntilCompleted()
            try check(buffer, "Texture synchronization")
        }
        let stride = texture.width * 4
        var bytes = [UInt8](repeating: 0, count: stride * texture.height)
        texture.getBytes(&bytes, bytesPerRow: stride, from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
        return bytes
    }

    private func check(_ buffer: MTLCommandBuffer, _ operation: String) throws {
        guard buffer.status == .completed else {
            throw SurfaceError("\(operation) failed: \(buffer.error?.localizedDescription ?? "Metal status \(buffer.status.rawValue)")")
        }
    }
}

@available(macOS 10.15, *)
final class AnimationScene {
    let surface: AnimationSurface
    private let clock = CALayer()
    private let timeline: LoomAnimationTimeline?

    init(_ mode: AnimationMode, layers: Int, surface: AnimationSurface) {
        self.surface = surface
        let renderer = mode == .loom ? LoomQuartzRenderer() : nil
        timeline = renderer.map { LoomAnimationTimeline(render: $0.render) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clock.frame = surface.root.bounds
        clock.speed = 0
        clock.timeOffset = 1
        surface.root.sublayers = [clock]
        let timing = LoomAnimationTiming(kind: .timing("linear"), duration: 1, delay: 0)
        var handles: [LoomAnimationLayer] = []
        for i in 0..<layers {
            let x = Double(8 + 40 * (i % 8))
            let y = Double(8 + 48 * (i / 8))
            let layer = CALayer()
            layer.anchorPoint = .zero
            layer.bounds = CGRect(x: 0, y: 0, width: 12, height: 12)
            layer.backgroundColor = CGColor(srgbRed: 0.2, green: 0.6, blue: 1, alpha: 1)
            clock.addSublayer(layer)
            if let timeline, let renderer {
                let handle = timeline.makeLayer(.init(positionX: x, positionY: y, opacity: 0.25))
                handles.append(handle)
                renderer.bind(handle, to: layer)
            } else {
                layer.position = CGPoint(x: x + 120, y: y)
                layer.opacity = 1
                for (key, from, to) in [("position.x", x, x + 120), ("opacity", 0.25, 1.0)] {
                    let animation = CABasicAnimation(keyPath: key)
                    animation.fromValue = from
                    animation.toValue = to
                    animation.timingFunction = CAMediaTimingFunction(controlPoints: 1.0 / 3, 1.0 / 3, 2.0 / 3, 2.0 / 3)
                    animation.beginTime = 1
                    animation.duration = 1
                    layer.add(animation, forKey: key)
                }
            }
        }
        timeline?.commit(at: 0) { transaction in
            for handle in handles {
                transaction.set(handle, .positionX, to: handle.model.positionX + 120, timing: timing)
                transaction.set(handle, .opacity, to: 1, timing: timing)
            }
        }
        CATransaction.commit()
        CATransaction.flush()
    }

    func draw(_ time: Double) throws {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        clock.timeOffset = 1 + time
        timeline?.advance(to: time)
        CATransaction.commit()
        try surface.render()
    }
}
