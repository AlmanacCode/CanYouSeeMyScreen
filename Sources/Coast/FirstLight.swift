import AppKit
import Compression
import MetalPerformanceShaders
import Synchronization

public struct SkyFrame: Equatable {
    public var altitude: Float
    var time: Float
    var flash: Float
    var shade: Float
    var shadeAmount: Float = 1
    var rows: [CGRect]
    var available: Set<Int>?
    public init(
        _ name: String, clock: Double = 0, celebration: Double = 10, available: Set<Int>? = nil
    ) {
        self.available = name == "agents" ? available : nil
        altitude =
            switch name {
            case "mic": 0.068
            case "screen": 0.13
            case "keys": 0.19
            case "voice": 0.246
            case "agents", "skill": 0.30
            case "tryHold", "tryReplay": 0.36
            case "drawAsk", "juniperHold", "bridge": 0.42
            case "handsHold": 0.48
            case "login": 0.539
            case "ready": 0.604
            default: 0
            }
        // Only the stars and the sunlit water sample time in the shader.
        time = altitude < 0.46 || altitude > 0.518 ? Float(clock) : 0
        func smooth(_ x: Double) -> Double {
            let v = min(1, max(0, x))
            return v * v * (3 - 2 * v)
        }
        flash = Float(smooth(celebration / 0.36) * (1 - smooth((celebration - 0.36) / 0.69)))
        shade = altitude >= 0.48 ? 2 : ["tryHold", "drawAsk", "bridge"].contains(name) ? 1 : 0
        rows =
            name == "voice"
            ? [Layout.wispr, Layout.apple]
            : name == "agents" ? Layout.agents.indices.map(Layout.agent) : []
    }
    public mutating func travel(from: String, to: String, fraction: Double) {
        let a = SkyFrame(from)
        let b = SkyFrame(to)
        if a.shade != b.shade {
            if a.shade == 0 {
                shade = b.shade
                shadeAmount = Float(fraction)
            } else if b.shade == 0 {
                shade = a.shade
                shadeAmount = Float(1 - fraction)
            }
        }
        altitude = a.altitude + (b.altitude - a.altitude) * Float(fraction)
    }
}

@MainActor public final class FirstLight {
    let queue: MTLCommandQueue
    let pipeline: MTLComputePipelineState
    let frost: MTLComputePipelineState
    let masks: [MTLTexture]
    var scratch: [MTLTexture] = []
    var blur: MPSImageGaussianBlur?
    public let layer = CAMetalLayer()
    // Start loading while AppKit creates the window. The first draw consumes
    // the prepared resources exactly once, even when it wins the race.
    private nonisolated static let prepared = Mutex<Resources?>(Resources())
    public nonisolated static func warm() {
        Task.detached(priority: .userInitiated) { prepared.withLock { _ in } }
    }
    // Compile the first blur off the UI thread while Welcome is up. Neither
    // texture is attached to a layer and the live renderer owns its own encoder.
    public nonisolated static func warmRows(scale: CGFloat) {
        Task.detached(priority: .utility) {
            guard let device = MTLCreateSystemDefaultDevice(),
                let queue = device.makeCommandQueue(), let command = queue.makeCommandBuffer()
            else { return }
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm, width: Int(800 * scale), height: Int(484 * scale),
                mipmapped: false)
            descriptor.usage = [.shaderRead, .shaderWrite]
            guard let source = device.makeTexture(descriptor: descriptor),
                let output = device.makeTexture(descriptor: descriptor)
            else { return }
            let filter = MPSImageGaussianBlur(device: device, sigma: Float(scale * 12))
            filter.edgeMode = .clamp
            filter.encode(commandBuffer: command, sourceTexture: source, destinationTexture: output)
            command.commit()
        }
    }
    private struct Resources {
        let queue: MTLCommandQueue
        let pipeline: MTLComputePipelineState
        let frost: MTLComputePipelineState
        let masks: [MTLTexture]
        init() {
            let device = MTLCreateSystemDefaultDevice()!
            queue = device.makeCommandQueue()!
            do {
                let library = try device.makeLibrary(source: FirstLightShader.source, options: nil)
                pipeline = try device.makeComputePipelineState(
                    function: library.makeFunction(name: "coast")!)
                frost = try device.makeComputePipelineState(
                    function: library.makeFunction(name: "frost")!)
                let url =
                    Bundle.main.url(forResource: "FirstLight", withExtension: "bin") ?? Bundle
                    .module
                    .url(forResource: "FirstLight", withExtension: "bin")!
                let data = try (NSData(contentsOf: url) as NSData).decompressed(using: .zlib)
                precondition(data.length == 12_840_000)
                func texture(_ size: Int, _ height: Int, _ offset: Int, _ format: MTLPixelFormat)
                    -> MTLTexture
                {
                    let desc = MTLTextureDescriptor.texture2DDescriptor(
                        pixelFormat: format, width: size, height: height, mipmapped: false)
                    desc.storageMode = .shared
                    let tex = device.makeTexture(descriptor: desc)!
                    tex.replace(
                        region: MTLRegionMake2D(0, 0, size, height), mipmapLevel: 0,
                        withBytes: data.bytes.advanced(by: offset),
                        bytesPerRow: size * (format == .r8Unorm ? 1 : 4))
                    return tex
                }
                masks = [
                    texture(1600, 1000, 0, .rgba8Uint), texture(1600, 1000, 6_400_000, .rgba8Uint),
                    texture(200, 200, 12_800_000, .r8Unorm),
                ]
            } catch { fatalError("First Light: \(error)") }
        }
    }
    public init() {
        let resources = Self.prepared.withLock { cache in
            let value = cache
            cache = nil
            return value
        } ?? Resources()
        queue = resources.queue
        pipeline = resources.pipeline
        frost = resources.frost
        masks = resources.masks
        let device = queue.device
        layer.device = device
        layer.colorspace = Paint.space
        layer.pixelFormat = .bgra8Unorm
        layer.framebufferOnly = false
        layer.frame = Canvas.bounds
        layer.actions = ["drawableSize": NSNull(), "contents": NSNull()]
    }
    private func encode(_ frame: SkyFrame, output: MTLTexture) -> MTLCommandBuffer {
        let cmd = queue.makeCommandBuffer()!
        let e = cmd.makeComputeCommandEncoder()!
        e.setComputePipelineState(pipeline)
        for (i, tex) in masks.enumerated() { e.setTexture(tex, index: i) }
        e.setTexture(output, index: 3)
        var parameters = SIMD4(
            frame.altitude, frame.time, frame.flash,
            frame.shade == 1 ? -frame.shadeAmount : frame.shade == 2 ? frame.shadeAmount : 0)
        e.setBytes(&parameters, length: 16, index: 0)
        e.dispatchThreads(
            .init(width: output.width, height: output.height, depth: 1),
            threadsPerThreadgroup: .init(width: 16, height: 16, depth: 1))
        e.endEncoding()
        if !frame.rows.isEmpty {
            let k = Double(output.width) / Canvas.bounds.width
            if scratch.first?.width != output.width
                || scratch.first?.pixelFormat != output.pixelFormat
            {
                let desc = MTLTextureDescriptor.texture2DDescriptor(
                    pixelFormat: output.pixelFormat, width: output.width, height: output.height,
                    mipmapped: false)
                desc.usage = [.shaderRead, .shaderWrite]
                scratch = [queue.device.makeTexture(descriptor: desc)!]
                blur = MPSImageGaussianBlur(device: queue.device, sigma: Float(k * 12))
                blur?.edgeMode = .clamp
            }
            blur?.encode(commandBuffer: cmd, sourceTexture: output, destinationTexture: scratch[0])
            let blend = cmd.makeComputeCommandEncoder()!
            blend.setComputePipelineState(frost)
            blend.setTexture(output, index: 0)
            blend.setTexture(scratch[0], index: 1)
            for (index, r) in frame.rows.enumerated() {
                var rect = SIMD4(
                    Float(r.minX * k), Float(r.minY * k), Float(r.width * k), Float(r.height * k))
                var style = SIMD2(
                    Float(12 * k), frame.available?.contains(index) == false ? 0.5 : 1)
                blend.setBytes(&rect, length: 16, index: 0)
                blend.setBytes(&style, length: 8, index: 1)
                blend.dispatchThreads(
                    .init(
                        width: Int(ceil(r.width * k)) + 1, height: Int(ceil(r.height * k)) + 1,
                        depth: 1), threadsPerThreadgroup: .init(width: 16, height: 16, depth: 1))
            }
            blend.endEncoding()
        }
        return cmd
    }
    public func present(
        _ frame: SkyFrame, scale: CGFloat, report: (@Sendable (Double) -> Void)? = nil
    ) {
        let dimensions = CGSize(
            width: Canvas.bounds.width * scale, height: Canvas.bounds.height * scale)
        if layer.drawableSize != dimensions { layer.drawableSize = dimensions }
        guard let drawable = layer.nextDrawable() else { return }
        let cmd = encode(frame, output: drawable.texture)
        if let report {
            drawable.addPresentedHandler { @Sendable drawable in report(drawable.presentedTime) }
        }
        cmd.present(drawable)
        cmd.commit()
    }
    public func draw(_ frame: SkyFrame, scale: CGFloat = 2) {
        let w = Int(Canvas.bounds.width * scale)
        let h = Int(Canvas.bounds.height * scale)
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: false)
        desc.storageMode = .shared
        desc.usage = [.shaderRead, .shaderWrite]
        let texture = queue.device.makeTexture(descriptor: desc)!
        let cmd = encode(frame, output: texture)
        cmd.commit()
        cmd.waitUntilCompleted()
        let c = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 4 * w,
            space: Paint.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        texture.getBytes(
            c.data!, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        Canvas.group {
            Canvas.context.translateBy(x: 0, y: Canvas.bounds.height)
            Canvas.context.scaleBy(x: 1, y: -1)
            Canvas.context.draw(c.makeImage()!, in: Canvas.bounds)
        }
    }
}
