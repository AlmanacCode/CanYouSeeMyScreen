import AppKit
import Coast
import MetalKit

// Inverse map a tapered sheet. At t=0 the coordinates are the original snapshot.
final class Warp {
  public let layer = CAMetalLayer()
  private let queue: MTLCommandQueue
  private let pipeline: MTLComputePipelineState
  private let input: MTLTexture
  public init(_ image: CGImage, frame: CGRect, scale: CGFloat) throws {
    let device = MTLCreateSystemDefaultDevice()!
    queue = device.makeCommandQueue()!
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
    pipeline = try device.makeComputePipelineState(function: library.makeFunction(name: "fold")!)
    input = try MTKTextureLoader(device: device).newTexture(cgImage: image, options: [.SRGB: false])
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
    var value = Float(t)
    enc.setComputePipelineState(pipeline)
    enc.setTexture(input, index: 0)
    enc.setTexture(drawable.texture, index: 1)
    enc.setBytes(&value, length: 4, index: 0)
    enc.dispatchThreads(
      MTLSize(width: drawable.texture.width, height: drawable.texture.height, depth: 1),
      threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
    enc.endEncoding()
    cmd.commit()
    cmd.waitUntilScheduled()
    if let presented { drawable.addPresentedHandler { @Sendable drawable in presented(drawable.presentedTime) } }
    drawable.present()
  }
}

final class SetupWindow: NSWindow {
  public override var canBecomeKey: Bool { true }
  public override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}
@MainActor public final class Flight {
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
  public func prepare() {
    let bitmap = card.bitmapImageRepForCachingDisplay(in: card.bounds)!
    card.cacheDisplay(in: card.bounds, to: bitmap)
    let original = bitmap.cgImage!
    let context = CGContext(
      data: nil, width: original.width, height: original.height, bitsPerComponent: 8,
      bytesPerRow: 0, space: Paint.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(original, in: CGRect(x: 0, y: 0, width: original.width, height: original.height))
    let image = context.makeImage()!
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
  @objc public func fly() {
    guard began == nil else { return }
    if reduced {
      window.orderOut(nil)
      return
    }
    if snapshot.contents == nil { prepare() }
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
      link?.invalidate(); link = nil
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
