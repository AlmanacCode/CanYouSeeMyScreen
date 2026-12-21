import AppKit
import Coast
import MetalKit
import Synchronization

// Inverse map a tapered sheet. At t=0 the coordinates are the original snapshot.
final class Warp {
    public let layer = CAMetalLayer()
    private let queue: MTLCommandQueue
    private let pipeline: MTLComputePipelineState
    private let input: MTLTexture
    // Metal pipeline states are immutable after compilation. The SDK does
    // not yet mark the protocol Sendable. Command encoders stay on their owner.
    struct Compiled: @unchecked Sendable { let pipeline: MTLComputePipelineState }
    static let compiled = Result<Compiled, Error> {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw CocoaError(.featureUnsupported)
        }
        let source = """
            #include <metal_stdlib>
            using namespace metal;
            kernel void fold(texture2d<float,access::sample> photo [[texture(0)]],
                             texture2d<float,access::write> out [[texture(1)]],
                             constant float &t [[buffer(0)]], constant float4 &rect [[buffer(1)]], constant float2 &goal [[buffer(2)]], uint2 p [[thread_position_in_grid]]) {
                float2 extent(out.get_width(),out.get_height());
                float2 uv = (float2(p)+.5)/extent;
                float top = mix(goal.y,rect.y,pow(1-t,2.0));
                float bottom = mix(rect.y+rect.w,goal.y,t*(.45+.55*t));
                float y = (uv.y-top)/max(.00001,bottom-top);
                float neck = smoothstep(0.,1.,t+1.15*t*(1-t)*(1-2*clamp(y,0.,1.)));
                float center = mix(rect.x+.5*rect.z,goal.x,neck);
                float x = (uv.x-center)/(rect.z*(1-.84*neck))+.5;
                if (t>=1.) { out.write(float4(0.),p); return; }
                constexpr sampler s(coord::normalized,address::clamp_to_zero,filter::linear);
                out.write(photo.sample(s,float2(x,y)),p);
            }
            """
        let library = try device.makeLibrary(source: source, options: nil)
        return Compiled(
            pipeline: try device.makeComputePipelineState(
                function: library.makeFunction(name: "fold")!))
    }
    private let rect: SIMD4<Float>
    private let goal: SIMD2<Float>
    init(_ image: CGImage, frame: CGRect, scale: CGFloat, source: CGRect, target: CGPoint) throws {
        rect = SIMD4(
            Float((source.minX - frame.minX) / frame.width),
            Float((frame.maxY - source.maxY) / frame.height), Float(source.width / frame.width),
            Float(source.height / frame.height))
        goal = SIMD2(
            Float((target.x - frame.minX) / frame.width),
            Float((frame.maxY - target.y) / frame.height))
        pipeline = try Self.compiled.get().pipeline
        let device = pipeline.device
        guard let commands = device.makeCommandQueue() else {
            throw CocoaError(.featureUnsupported)
        }
        queue = commands
        // The setup renderer already supplies premultiplied RGBA8 in sRGB.
        // Upload the bytes directly, without an image decode or colour conversion.
        let source = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: image.width, height: image.height, mipmapped: false)
        source.storageMode = .shared
        source.usage = .shaderRead
        guard image.alphaInfo == .premultipliedLast, image.bitsPerPixel == 32,
            let data = image.dataProvider?.data, let bytes = CFDataGetBytePtr(data),
            let texture = device.makeTexture(descriptor: source)
        else { throw CocoaError(.fileReadCorruptFile) }
        texture.replace(
            region: MTLRegionMake2D(0, 0, image.width, image.height), mipmapLevel: 0,
            withBytes: bytes, bytesPerRow: image.bytesPerRow)
        input = texture
        // Byte-preserving warp, both textures are unorm with sRGB-encoded values.
        layer.colorspace = Paint.space
        layer.pixelFormat = .bgra8Unorm
        layer.device = device
        layer.isOpaque = false
        layer.framebufferOnly = false
        layer.frame = CGRect(origin: .zero, size: frame.size)
        layer.drawableSize = CGSize(width: frame.width * scale, height: frame.height * scale)
        layer.presentsWithTransaction = false
    }
    public func render(_ t: Double, _ presented: (@Sendable (Double) -> Void)?) {
        guard let drawable = layer.nextDrawable(), let cmd = queue.makeCommandBuffer(),
            let enc = cmd.makeComputeCommandEncoder()
        else { return }
        encode(enc, into: drawable.texture, at: t)

        if let presented {
            drawable.addPresentedHandler { @Sendable drawable in presented(drawable.presentedTime) }
        }
        cmd.present(drawable)
        cmd.commit()
    }
    private func encode(_ enc: MTLComputeCommandEncoder, into output: MTLTexture, at t: Double) {
        var value = Float(t)
        enc.setComputePipelineState(pipeline)
        enc.setTexture(input, index: 0)
        enc.setTexture(output, index: 1)
        enc.setBytes(&value, length: 4, index: 0)
        var bounds = rect
        var destination = goal
        enc.setBytes(&bounds, length: 16, index: 1)
        enc.setBytes(&destination, length: 8, index: 2)
        enc.dispatchThreads(
            MTLSize(width: output.width, height: output.height, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
        enc.endEncoding()
    }
    func still(_ t: Double) throws -> CGImage {
        let w = Int(layer.drawableSize.width)
        let h = Int(layer.drawableSize.height)
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: false)
        descriptor.usage = .shaderWrite
        descriptor.storageMode = .shared
        guard let out = queue.device.makeTexture(descriptor: descriptor),
            let command = queue.makeCommandBuffer(),
            let encoder = command.makeComputeCommandEncoder(),
            let c = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: Paint.space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw CocoaError(.fileWriteUnknown) }
        encode(encoder, into: out, at: t)
        command.commit()
        command.waitUntilCompleted()
        if let error = command.error { throw error }
        out.getBytes(c.data!, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        return c.makeImage()!
    }
}

final class SetupWindow: NSWindow {
    public override var canBecomeKey: Bool { true }
    public override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}
@MainActor public final class Flight {
    public static func frames(
        _ image: CGImage, count: Int, display: CGRect = CGRect(x: 0, y: 0, width: 800, height: 740),
        source: CGRect = Canvas.bounds, target: CGPoint = CGPoint(x: 400, y: 740)
    ) throws -> [CGImage] {
        let warp = try Warp(image, frame: display, scale: 2, source: source, target: target)
        return try (0..<count).map { i in
            let t = Double(i) / Double(count - 1)
            return try warp.still(t * t * (3 - 2 * t))
        }
    }
    public let window: NSWindow
    public let card = NSView(frame: CGRect(x: 0, y: 0, width: 800, height: 484))
    private var warp: Warp?
    private var began: Double?
    private var link: CADisplayLink?
    private var completion: (() -> Void)?
    private let visible = Mutex(false)
    private var requested = 0.0
    public private(set) var preparation = 0.0
    public init(screen: NSScreen) {
        let height = round((screen.frame.height + card.frame.height) / 2)
        let frame = CGRect(
            x: screen.frame.midX - 400, y: screen.frame.maxY - height, width: 800, height: height)
        window = SetupWindow(
            contentRect: CGRect(origin: frame.origin, size: card.frame.size),
            styleMask: [.borderless, .miniaturizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = .init(rawValue: NSWindow.Level.statusBar.rawValue - 1)
        window.isOpaque = false
        window.colorSpace = .sRGB
        window.backgroundColor = Paint.clear
        window.hasShadow = false
        window.animationBehavior = .none
        window.contentView!.wantsLayer = true
        window.contentView!.addSubview(card)
        card.wantsLayer = true
        card.layer!.cornerRadius = 16
        card.layer!.masksToBounds = true
    }
    public var presented: (@Sendable (Double) -> Void)?
    public func warm() {
        Task.detached(priority: .utility) { _ = Warp.compiled }
    }
    public static func destination(on screen: NSScreen, menu: NSWindow?) -> CGPoint {
        let geometry = NotchGeometry(screen)
        guard geometry.cutout == nil, let menu, let host = menu.screen else {
            return geometry.anchor
        }
        return CGPoint(
            x: screen.frame.maxX - (host.frame.maxX - menu.frame.midX),
            y: screen.frame.maxY - (host.frame.maxY - menu.frame.midY))
    }
    public func fly(
        _ image: @autoclosure () -> CGImage, menu: NSWindow? = nil,
        completion: @escaping () -> Void = {}
    ) {
        guard link == nil else { return }
        self.completion = completion
        guard !reduced, let screen = window.screen else {
            finish()
            return
        }
        requested = CACurrentMediaTime()
        let source = window.frame
        let target = Self.destination(on: screen, menu: menu)
        // Even at the narrowest point the sheet spans 16% of its original width.
        let half = source.width * 0.08
        let neck = CGRect(x: target.x - half, y: target.y, width: 2 * half, height: 0)
        let frame = source.union(neck).integral
        do {
            let surface = try Warp(
                image(), frame: frame, scale: window.backingScaleFactor, source: source,
                target: target)
            warp = surface
            window.ignoresMouseEvents = true
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            window.setFrame(frame, display: false)
            card.isHidden = true
            window.contentView!.layer!.addSublayer(surface.layer)
            visible.withLock { $0 = false }
            hold()
            CATransaction.commit()
            let clock = screen.displayLink(target: self, selector: #selector(Flight.frame))
            let rate = Float(screen.maximumFramesPerSecond)
            clock.preferredFrameRateRange = .init(minimum: rate, maximum: rate, preferred: rate)
            link = clock
            clock.add(to: .main, forMode: .common)
        } catch {
            print("Metal unavailable", error)
            finish()
        }
    }
    private func hold() {
        warp?.render(0) { [weak self] time in
            if time > 0 { self?.visible.withLock { $0 = true } }
        }
    }
    private func finish() {
        window.orderOut(nil)
        link?.invalidate()
        link = nil
        warp?.layer.removeFromSuperlayer()
        warp = nil
        began = nil
        let done = completion
        completion = nil
        done?()
    }
    @objc private func frame() {
        let now = CACurrentMediaTime()
        // A newly attached drawable can be discarded while WindowServer resizes.
        // Hold the unwarped image until it is visible, even on a busy display.
        if began == nil {
            guard visible.withLock({ $0 }) || now - requested > Coast.flight else {
                hold()
                return
            }
            began = now
            preparation = now - requested
        }
        let t = (now - began!) / Coast.flight
        if t >= 1 { finish() } else { warp?.render(t * t * (3 - 2 * t), presented) }
    }
}
