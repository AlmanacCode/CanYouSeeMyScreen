import AppKit
import Coast

@MainActor public enum MotionSettings { public static var reduce = false }
@MainActor var reduced: Bool {
  MotionSettings.reduce || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
}
public final class Overlay: NSPanel {
  public init(_ frame: CGRect, above: Int = 1) {
    super.init(
      contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    isOpaque = false
    backgroundColor = Paint.clear
    colorSpace = .sRGB
    hasShadow = false
    level = .init(rawValue: NSWindow.Level.statusBar.rawValue + above)
    collectionBehavior = [
      .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle, .canJoinAllApplications,
    ]
    ignoresMouseEvents = true
    hidesOnDeactivate = false
    animationBehavior = .none
  }
  public override var canBecomeKey: Bool { false }
  public override var canBecomeMain: Bool { false }
  public override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}

public enum Mode { case idle, recording, locked, finishing, copied, unavailable }

/// What fills the notch when it is open. The pill draws it, so the shape and its contents are one image.
@MainActor public protocol NotchMenu: AnyObject {
  /// Under the camera.
  var height: Double { get }
  var moving: Bool { get }
  /// `bottom` is the lower edge of the panel, which travels when its height changes.
  func paint(bottom: Double)
}

/// The notch on one display.
public final class Pill: NSView {
  public override var isFlipped: Bool { true }
  public enum Delivery: String {
    case pasted = "Pasted", copied = "Copied", saved = "Saved"
    case quiet = "Didn’t hear anything"
    case update = "Update available"
    /// How long each one is meant to stay before the notch goes idle, in seconds.
    public var seconds: Double { self == .pasted ? 1.25 : self == .copied ? 3.5 : self == .update ? 8 : 2.35 }
  }

  private var notch = Notch()
  private var since = 0.0, length = 0.0
  private var queued: Face?
  /// The size of the open panel, and the one it is travelling from.
  private var room = (from: 0.0, to: 0.0, since: 0.0)
  public weak var contents: (any NotchMenu)?
  public var presented: (@Sendable (Double) -> Void)?
  public var level: () -> Double = { 0 }
  /// The last voice levels, newest first. There is one more than is drawn, so they can slide.
  private var levels = [Double](repeating: 0, count: 6)
  private var sampled = 0.0
  private static let interval = 0.03

  private let frames = Drawable()
  private var body: CAMetalLayer { frames.layer }
  private let queue = MTLCreateSystemDefaultDevice()!.makeCommandQueue()!

  public var flat: Bool { notch.flat }
  public var face: Face { queued ?? notch.to }
  var shape: Notch.Extent { notch.shape }
  public var hovered: Bool {
    get { notch.hovered }
    set {
      guard notch.hovered != newValue else { return }
      notch.hovered = newValue
      needsDisplay = true
    }
  }
  /// On its way from one face to another.
  public var moving: Bool { notch.from != notch.to || queued != nil }
  /// Needs another frame.
  public var live: Bool {
    if moving { return true }
    switch notch.to {
    case .listening, .handsFree: return true
    case .transcribing: return !reduced
    case .menu: return room.from != room.to || contents?.moving == true
    default: return false
    }
  }

  static func size(_ camera: CGSize) -> CGSize {
    .init(width: max(Notch.menuWidth + 2 * Notch.flare, camera.width + 2 * 176), height: camera.height + 414)
  }
  public func mount(_ geometry: NotchGeometry) {
    notch.camera = geometry.cutout?.size ?? .zero
    wantsLayer = true
    body.device = queue.device
    body.frame = bounds
    body.isOpaque = false
    body.colorspace = Paint.space
    body.framebufferOnly = false
    body.presentsWithTransaction = false
    layer!.addSublayer(body)
  }

  // MARK: Where people click

  /// From the top of the screen, measured in this view.
  public var openRegion: CGRect {
    let s = notch.extent(face)
    let height = face == .idle ? s.height + 9 : notch.top + s.height
    return .init(x: bounds.midX - s.left, y: 0, width: s.left + s.right, height: height)
  }
  /// The whole width stops a hands-free recording.
  public var stopRegion: CGRect {
    let s = notch.extent(.handsFree)
    return .init(
      x: bounds.midX - s.left, y: 0, width: s.left + s.right, height: flat ? 42 : notch.camera.height + 4)
  }
  /// The open panel, from the top of the screen.
  public func menuRegion(_ height: Double) -> CGRect {
    .init(x: bounds.midX - Notch.menuWidth / 2, y: 0, width: Notch.menuWidth, height: notch.menuTop + height)
  }
  public var menuTop: Double { notch.menuTop }

  // MARK: Changing

  public func change(_ next: Face, immediate: Bool = false, at now: Double = CACurrentMediaTime()) {
    needsDisplay = true
    notch.hovered = false
    notch.still = reduced
    if immediate || reduced {
      queued = nil
      begin(next, at: now)
      notch.from = next
      notch.p = 1
      return
    }
    if next == notch.to {
      queued = nil
      return
    }
    let done = length > 0 ? min(1, max(0, (now - since) / length)) : 1
    if notch.from == notch.to || done >= 1 {
      notch.from = notch.to
      begin(next, at: now)
    } else if notch.p < 0.02 {
      // Nothing of the change can be seen yet, so go straight to the newer one.
      begin(next, at: now)
    } else {
      // Finish this change quickly and go on from there. Two changes never share the screen.
      queued = next
      let left = min((1 - done) * length, 0.09)
      length = left / (1 - done)
      since = now - done * length
    }
  }
  private func begin(_ next: Face, at now: Double) {
    if next == .menu {
      let height = contents?.height ?? 0
      room = (height, height, now)
      notch.menuHeight = height
    }
    if (next == .listening || next == .handsFree) && notch.to != .listening && notch.to != .handsFree {
      levels = .init(repeating: 0, count: levels.count)
      sampled = now
    }
    notch.to = next
    notch.p = 0
    since = now
    length = Notch.seconds(notch.from, next)
  }
  /// The open panel has a different height now.
  public func resizeMenu(at now: Double = CACurrentMediaTime()) {
    guard notch.to == .menu, let height = contents?.height, height != room.to else { return }
    room = (reduced || notch.from != .menu ? height : notch.menuHeight, height, now)
    notch.menuHeight = room.from
    needsDisplay = true
  }

  public func tick(_ now: Double) {
    guard live else { return }
    if notch.from != notch.to {
      let u = (now - since) / length
      notch.p = Notch.spring(u)
      if u >= 1 {
        notch.from = notch.to
        notch.p = 1
        if let next = queued {
          queued = nil
          if next != notch.to { begin(next, at: now) }
        }
      }
    }
    if room.from != room.to {
      let u = (now - room.since) / 0.28
      notch.menuHeight = room.from + (room.to - room.from) * Notch.spring(u)
      if u >= 1 { room.from = room.to }
    }
    while now - sampled >= Self.interval {
      levels.insert(level(), at: 0)
      levels.removeLast()
      sampled = now - sampled > 1 ? now : sampled + Self.interval
    }
    let part = max(0, now - sampled) / Self.interval
    for i in 0..<5 {
      let older = levels[i + 1]
      notch.levels[i] = older + (levels[i] - older) * part
    }
    notch.time = now * 1000
    needsDisplay = true
  }

  // MARK: Drawing

  // Publish one immutable backing image. AppKit dirty rectangles previously
  // exposed a partial tray when a sublayer changed in the same transaction.
  public override var wantsUpdateLayer: Bool { true }
  /// Fonts and gradients are slow the first time, so draw every face once before it is needed.
  public func warm() {
    var trial = notch
    for face in [Face.listening, .handsFree, .transcribing, .done(nil), .copied(nil), .idle] {
      trial.from = face
      trial.to = face
      _ = bitmap(trial)
    }
  }
  public override func updateLayer() {
    guard !isHidden else { return }
    let scale = window?.backingScaleFactor ?? 1
    let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
    if body.drawableSize != size { body.drawableSize = size }
    frames.request { [weak self] drawable in self?.render(drawable) }
  }
  private func render(_ d: CAMetalDrawable) {
    guard !isHidden, let c = bitmap(notch), let cmd = queue.makeCommandBuffer(),
      let buffer = queue.device.makeBuffer(
        bytes: c.data!, length: c.bytesPerRow * c.height, options: .storageModeShared)
    else { return }
    // Only the rows with something in them are drawn. The rest of the image is cleared.
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = d.texture
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].storeAction = .store
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
    cmd.makeRenderCommandEncoder(descriptor: pass)?.endEncoding()
    guard let enc = cmd.makeBlitCommandEncoder() else { return }
    enc.copy(
      from: buffer, sourceOffset: 0, sourceBytesPerRow: c.bytesPerRow,
      sourceBytesPerImage: c.bytesPerRow * c.height,
      sourceSize: MTLSize(
        width: min(c.width, d.texture.width), height: min(c.height, d.texture.height), depth: 1),
      to: d.texture, destinationSlice: 0, destinationLevel: 0,
      destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0))
    enc.endEncoding()
    if let presented { d.addPresentedHandler { @Sendable drawable in presented(drawable.presentedTime) } }
    cmd.present(d)
    cmd.commit()
  }
  private func bitmap(_ notch: Notch) -> CGContext? {
    let scale = window?.backingScaleFactor ?? 1
    let width = Int(ceil(bounds.width * scale))
    let height = Int(ceil(min(bounds.height, notch.shape.height + notch.top + 1) * scale))
    guard
      let c = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: ((width * 4 + 255) / 256) * 256,
        space: Paint.space,
        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
          | CGBitmapInfo.byteOrder32Little.rawValue)
    else { return nil }
    c.translateBy(x: 0, y: CGFloat(height))
    c.scaleBy(x: scale, y: -scale)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
    paintBody(notch)
    NSGraphicsContext.restoreGraphicsState()
    return c
  }
  /// The same drawing for the screen, the gallery and the tests.
  public func paintBody() { paintBody(notch) }
  private func paintBody(_ notch: Notch) {
    Canvas.group {
      Canvas.context.translateBy(x: bounds.midX, y: 0)
      notch.draw { [contents] in contents?.paint(bottom: notch.menuTop + notch.menuHeight) }
    }
  }
}
