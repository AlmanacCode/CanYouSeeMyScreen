import AppKit
import Coast
import MetalKit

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
    guard let device = MTLCreateSystemDefaultDevice() else { throw CocoaError(.featureUnsupported) }
    let source = """
      #include <metal_stdlib>
      using namespace metal;
      kernel void fold(texture2d<float,access::sample> photo [[texture(0)]],
                       texture2d<float,access::write> out [[texture(1)]],
                       constant float &t [[buffer(0)]], uint2 p [[thread_position_in_grid]]) {
          float2 extent(out.get_width(),out.get_height());
          float2 uv = (float2(p)+.5)/extent;
          float ratio = float(photo.get_height())/photo.get_width()*extent.x/extent.y;
          float top = (1-ratio)*pow(1-t,2.0);
          float bottom = 1-t*(.45+.55*t);
          float y = (uv.y-top)/max(.00001,bottom-top);
          float neck = smoothstep(0.,1.,t+1.15*t*(1-t)*(1-2*clamp(y,0.,1.)));
          float x = (uv.x-.5)/(1-.84*neck)+.5;
          constexpr sampler s(coord::normalized,address::clamp_to_zero,filter::linear);
          out.write(photo.sample(s,float2(x,y)),p);
      }
      """
    let library = try device.makeLibrary(source: source, options: nil)
    return Compiled(
      pipeline: try device.makeComputePipelineState(function: library.makeFunction(name: "fold")!))
  }
  init(_ image: CGImage, frame: CGRect, scale: CGFloat) throws {
    pipeline = try Self.compiled.get().pipeline
    let device = pipeline.device
    guard let commands = device.makeCommandQueue() else { throw CocoaError(.featureUnsupported) }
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
    layer.frame = frame
    layer.drawableSize = CGSize(width: frame.width * scale, height: frame.height * scale)
    layer.presentsWithTransaction = false
  }
  public func render(_ t: Double, _ presented: (@Sendable (Double) -> Void)?) {
    guard let drawable = layer.nextDrawable(), let cmd = queue.makeCommandBuffer(),
      let enc = cmd.makeComputeCommandEncoder()
    else { return }
    encode(enc, into: drawable.texture, at: t)
    cmd.commit()
    cmd.waitUntilScheduled()
    if let presented {
      drawable.addPresentedHandler { @Sendable drawable in presented(drawable.presentedTime) }
    }
    drawable.present()
  }
  private func encode(_ enc: MTLComputeCommandEncoder, into output: MTLTexture, at t: Double) {
    var value = Float(t)
    enc.setComputePipelineState(pipeline)
    enc.setTexture(input, index: 0)
    enc.setTexture(output, index: 1)
    enc.setBytes(&value, length: 4, index: 0)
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
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: Paint.space,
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
  public static func frames(_ image: CGImage, count: Int) throws -> [CGImage] {
    let warp = try Warp(image, frame: CGRect(x: 0, y: 0, width: 800, height: 740), scale: 2)
    return try (0..<count).map { i in
      let t = Double(i) / Double(count - 1)
      return try warp.still(t * t * (3 - 2 * t))
    }
  }
  public let window: NSWindow
  public let card = NSView(frame: CGRect(x: 0, y: 0, width: 800, height: 484))
  public let snapshot = CALayer()
  var warp: Warp?
  public var began: Double?
  public var link: CADisplayLink?
  public var useMetal = true
  public let height: CGFloat
  public init(screen: NSScreen) {
    height = round((screen.frame.height + card.frame.height) / 2)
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
    link = screen.displayLink(target: self, selector: #selector(Flight.frame))
    let rate = Float(screen.maximumFramesPerSecond)
    link?.preferredFrameRateRange = .init(minimum: rate, maximum: rate, preferred: rate)
    link?.isPaused = true
    link?.add(to: .main, forMode: .common)
  }
  public var presented: (@Sendable (Double) -> Void)?
  public var frameTimes: [Double] = []
  public func warm() {
    Task.detached(priority: .utility) { _ = Warp.compiled }
  }
  private func prepare(_ image: CGImage) {
    snapshot.contents = image
    snapshot.bounds = card.bounds
    snapshot.anchorPoint = CGPoint(x: 0.5, y: 1)
    snapshot.position = CGPoint(x: 400, y: 484)
    snapshot.cornerRadius = 16
    snapshot.masksToBounds = true
    do {
      warp = try Warp(
        image, frame: CGRect(x: 0, y: 0, width: 800, height: height),
        scale: window.backingScaleFactor)
    } catch { print("Metal unavailable", error) }
  }
  public func fly(_ image: @autoclosure () -> CGImage) {
    guard began == nil else { return }
    if reduced {
      window.orderOut(nil)
      link?.invalidate()
      link = nil
      return
    }
    prepare(image())
    window.ignoresMouseEvents = true
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    window.setFrame(
      CGRect(origin: window.frame.origin, size: CGSize(width: 800, height: height)), display: false)
    card.isHidden = true
    let surface = useMetal ? warp?.layer ?? snapshot : snapshot
    window.contentView!.layer!.addSublayer(surface)
    if surface !== snapshot { warp?.render(0, presented) }
    CATransaction.commit()
    began = CACurrentMediaTime()
    frameTimes = [began!]
    link?.isPaused = false
  }
  @objc public func frame() {
    guard let began else { return }
    frameTimes.append(CACurrentMediaTime())
    let t = min(1, (CACurrentMediaTime() - began) / Coast.flight)
    let p = t * t * (3 - 2 * t)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    if t >= 1 {
      window.orderOut(nil)
      link?.invalidate()
      link = nil
      snapshot.removeFromSuperlayer()
      warp?.layer.removeFromSuperlayer()
      snapshot.transform = CATransform3DIdentity
      snapshot.position.y = 484
      card.isHidden = false
      self.began = nil
    } else if useMetal, let warp {
      warp.render(p, presented)
    } else {
      var tr = CATransform3DIdentity
      tr.m34 = -1 / 1280
      tr = CATransform3DRotate(tr, -sin(p * .pi) * 19 * .pi / 180, 1, 0, 0)
      snapshot.transform = CATransform3DScale(tr, 1 - 0.858 * p, 1 - p, 1)
      snapshot.position.y = 484 + (height - 484) * p
    }
    CATransaction.commit()
  }
}
