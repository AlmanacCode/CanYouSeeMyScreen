import AppKit
import Coast
import Metal

/// One temporal polyline. A maximum coverage union avoids accumulating opacity at joints.
@MainActor public final class Ink {
    private struct Sample { let p: SIMD2<Float>, time: Double, begins: Bool }
    private var points: [Sample] = []
    private var newStroke = false
    public func lift() { newStroke = true }
    private let frames = Drawable()
    private var layer: CAMetalLayer { frames.layer }
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    public var color = Paint().drawing
    public let width: CGFloat
    private let scale: CGFloat
    public var hasInk: Bool { !points.isEmpty }
    public var presented: (@Sendable (Double) -> Void)?
    public init(view: NSView, width: CGFloat, scale: CGFloat) {
        self.width = width
        self.scale = scale
        let layer = frames.layer
        let device = MTLCreateSystemDefaultDevice()!
        queue = device.makeCommandQueue()!
        layer.device = device
        layer.presentsWithTransaction = false
        layer.isOpaque = false
        layer.colorspace = Paint.space
        layer.frame = view.bounds
        layer.drawableSize = CGSize(
            width: view.bounds.width * scale, height: view.bounds.height * scale)
        view.layer!.addSublayer(layer)
        let lib = try! device.makeLibrary(
            source: """
                #include <metal_stdlib>
                using namespace metal;
                struct V { float4 pos [[position]]; float4 ends [[flat]]; float2 ages [[flat]]; };
                vertex V ribbon(uint i [[vertex_id]], uint j [[instance_id]], const device float4 *v [[buffer(0)]],
                                                constant float4 &size [[buffer(1)]]) {
                    float4 a=v[2*j], b=v[2*j+1];
                    float2 uv=float2(i&1,i>>1);
                    float2 pos=mix(min(a.xy,b.xy)-size.z-1,max(a.xy,b.xy)+size.z+1,uv);
                    return {float4(pos/size.xy*float2(2,-2)+float2(-1,1),0,1),float4(a.xy,b.xy),float2(a.z,b.z)};
                }
                fragment float4 coverage(V in [[stage_in]], constant float4 &paint [[buffer(0)]]) {
                    float2 ab=in.ends.zw-in.ends.xy, ap=in.pos.xy-in.ends.xy;
                    float u=saturate(dot(ap,ab)/max(.00001f,dot(ab,ab)));
                    float coverage=saturate(paint.w+.5-length(ap-u*ab));
                    float age=mix(in.ages.x,in.ages.y,u);
                    return float4(paint.rgb,1)*coverage*(1-smoothstep(.28f,.94f,age));
                }
                """, options: nil)
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = lib.makeFunction(name: "ribbon")
        desc.fragmentFunction = lib.makeFunction(name: "coverage")
        let a = desc.colorAttachments[0]!
        a.pixelFormat = layer.pixelFormat
        a.isBlendingEnabled = true
        a.rgbBlendOperation = .max
        a.alphaBlendOperation = .max
        a.destinationRGBBlendFactor = .one
        a.destinationAlphaBlendFactor = .one
        pipeline = try! device.makeRenderPipelineState(descriptor: desc)
    }
    public func clear() {
        guard hasInk else { return }
        points.removeAll()
        layer.isHidden = true
        layer.drawableSize = CGSize(width: 1, height: 1)
    }
    public func append(_ now: Double, _ p: CGPoint) {
        if layer.isHidden {
            layer.drawableSize = CGSize(width: layer.bounds.width * scale, height: layer.bounds.height * scale)
            layer.isHidden = false
        }
        let v = SIMD2<Float>(Float(p.x * scale), Float(layer.drawableSize.height - p.y * scale))
        if newStroke || points.last?.p != v {
            let firstSegment = !newStroke && points.last?.begins == true
            points.append(Sample(p: v, time: now, begins: newStroke))
            newStroke = false
            // Submit as soon as the stroke has a line. The display link
            // drives subsequent motion and fading at the screen cadence.
            if firstSegment { draw(now) }
        }
    }
    public func draw(_ now: Double) {
        while !points.isEmpty && now - points[min(1, points.count - 1)].time > 0.96 {
            points.removeFirst()
        }
        if points.isEmpty {
            layer.isHidden = true
            layer.drawableSize = CGSize(width: 1, height: 1)
            return
        }
        frames.request { [weak self] drawable in
            self?.render(drawable, at: CACurrentMediaTime())
        }
    }

    private func render(_ drawable: CAMetalDrawable, at now: Double) {
        guard hasInk, let cmd = queue.makeCommandBuffer() else { return }
        let pass = MTLRenderPassDescriptor()
        let a = pass.colorAttachments[0]!
        a.texture = drawable.texture
        a.loadAction = .clear
        a.storeAction = .store
        a.clearColor = MTLClearColorMake(0, 0, 0, 0)
        let enc = cmd.makeRenderCommandEncoder(descriptor: pass)!
        if points.count > 1 {
            var verts = [SIMD4<Float>]()
            let snap = reduced
            for i in 1..<points.count where !points[i].begins {
                for j in (i - 1)...i {
                    let s = points[j]
                    verts.append(SIMD4(s.p.x, s.p.y, snap ? 0 : Float(now - s.time), 0))
                }
            }
            if !verts.isEmpty {
                var size = SIMD4(
                    Float(drawable.texture.width), Float(drawable.texture.height), Float(width * scale / 2), 0
                )
                var paint = SIMD4(
                    Float(color.redComponent), Float(color.greenComponent), Float(color.blueComponent), size.z
                )
                enc.setRenderPipelineState(pipeline)
                let buffer = queue.device.makeBuffer(
                    bytes: verts, length: verts.count * 16, options: .storageModeShared)!
                enc.setVertexBuffer(buffer, offset: 0, index: 0)
                enc.setVertexBytes(&size, length: 16, index: 1)
                enc.setFragmentBytes(&paint, length: 16, index: 0)
                enc.drawPrimitives(
                    type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: verts.count / 2)
            }
        }
        enc.endEncoding()
        if let presented { drawable.addPresentedHandler { @Sendable drawable in presented(drawable.presentedTime) } }
        // Ink has its own overlay. The keyboard tap and window actions
        // share this run loop, so never wait here for GPU scheduling.
        cmd.present(drawable)
        cmd.commit()
    }
}
