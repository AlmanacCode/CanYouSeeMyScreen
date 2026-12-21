import AppKit
import Coast

@MainActor public enum MotionSettings { public static var reduce = false }
@MainActor var reduced: Bool {
  MotionSettings.reduce || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
}
public struct Recent {
  public let title, metadata: String
  public let picture: NSImage
  public let point: CGPoint
  public init(_ title: String, _ metadata: String, _ picture: NSImage, _ point: CGPoint) {
    self.title = title
    self.metadata = metadata
    self.picture = picture
    self.point = point
  }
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

public enum Mode { case idle, recording, locked, finishing, copied, panel }
public final class Pill: NSView {
  public override var isFlipped: Bool { true }
  public var paint = Paint() {
    didSet {
      dot.backgroundColor = paint.drawing.cgColor
      dot.shadowColor = paint.drawing.cgColor
      bars.forEach { $0.backgroundColor = paint.drawing.cgColor }
      needsDisplay = true
      if oldValue.drawing != paint.drawing && (mode == .recording || mode == .locked) {
        // The glow is in the body bitmap. Publish it in the same CA transaction as the dot and bars.
        body.presentsWithTransaction = true
        displayIfNeeded()
        body.presentsWithTransaction = false
      }
    }
  }
  public var notice: String?
  public private(set) var mode = Mode.idle
  private var size = CGSize.zero, originSize = CGSize.zero, target = CGSize.zero
  private var since = 0.0, second = -1
  public var liveTray = false
  public var presented: (@Sendable (Double) -> Void)?
  private let body = CAMetalLayer()
  private let queue = MTLCreateSystemDefaultDevice()!.makeCommandQueue()!
  private let dot = CALayer()
  private var bars = [CALayer]()
  public var rows: [Recent] = []
  public var cut = CGSize.zero
  public var flat: Bool { cut.width == 0 }
  private var visibleMode = Mode.idle
  private var drop: Double = 0
  private var fromDrop: Double = 0
  public var moving: Bool { size != target || drop != 0 }
  public var stopRegion: CGRect? {
    guard mode == .locked, let window else { return nil }
    let x = window.frame.midX - target.width / 2
    let y = CGDisplayBounds(CGMainDisplayID()).height - window.frame.maxY + (flat ? 6 : 0)
    return CGRect(origin: CGPoint(x: x, y: y), size: target)
  }
  public var recordStart = 0.0
  public var level: (Double) -> Double = { _ in 0 }

  public func mount(_ geometry: NotchGeometry) {
    cut = geometry.cutout?.size ?? .zero
    wantsLayer = true
    body.device = queue.device
    body.frame = bounds
    body.isOpaque = false
    body.colorspace = Paint.space
    body.framebufferOnly = false
    body.presentsWithTransaction = false
    layer!.addSublayer(body)
    dot.bounds = CGRect(x: 0, y: 0, width: 8, height: 8)
    dot.cornerRadius = 4
    dot.shadowRadius = 4
    dot.shadowOpacity = 1
    dot.shadowOffset = .zero
    dot.isHidden = true
    layer!.addSublayer(dot)
    for i in 0..<12 {
      let bar = CALayer()
      bar.backgroundColor = paint.drawing.cgColor
      bar.cornerRadius = 1.2
      bar.position = CGPoint(
        x: bounds.midX + cut.width / 2 + 14 + Double(i) * 4.6,
        y: CGFloat(max(38, cut.height + 6)) * 0.5)
      bar.isHidden = true
      layer!.addSublayer(bar)
      bars.append(bar)
    }
    size = cut
    target = cut
  }

  public func change(_ next: Mode, immediate: Bool = false) {
    let h = max(38, cut.height + 6)
    let width = max(344, cut.width + 150)
    switch next {
    case .idle: target = cut
    case .recording: target = CGSize(width: cut.width + 156, height: h)
    case .locked: target = CGSize(width: cut.width + 198, height: h)
    case .finishing, .copied: target = CGSize(width: width, height: cut.height + 72)
    case .panel: target = CGSize(width: width, height: cut.height + 205)
    }
    if liveTray { target = CGSize(width: width, height: cut.height + (flat ? 243 : 205)) }
    if next != .idle { visibleMode = next }
    fromDrop = flat && mode == .idle && !immediate && !reduced ? -target.height - 6 : 0
    drop = fromDrop
    if drop != 0 { size = target }
    mode = next
    originSize = size
    since = CACurrentMediaTime()
    if immediate || reduced { size = target }
    if next != .recording && next != .locked {
      dot.isHidden = true
      dot.removeAllAnimations()
    }
    if next != .recording { bars.forEach { $0.isHidden = true } }
    if !moving { needsDisplay = true }
  }

  public func tick(_ now: Double) {
    if moving {
      let u = Coast.ease((now - since) / Coast.expand)
      drop = fromDrop * (1 - u)
      size =
        u == 1
        ? target
        : CGSize(
          width: originSize.width + (target.width - originSize.width) * u,
          height: originSize.height + (target.height - originSize.height) * u)
      needsDisplay = true
    }
    guard mode == .recording || mode == .locked else { return }
    if size.width >= cut.width + 50 {
      dot.position = CGPoint(
        x: bounds.midX - size.width / 2 + 18,
        y: max(38, Double(cut.height) + 6) / 2 + drop + (flat ? 6 : 0))
      if dot.isHidden {
        dot.isHidden = false
        if !reduced {
          for (key, value) in [("opacity", Paint.dotMinimum), ("transform.scale", Float(0.86))] {
            let pulse = CABasicAnimation(keyPath: key)
            pulse.fromValue = 1
            pulse.toValue = value
            pulse.duration = 0.75
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            dot.add(pulse, forKey: key)
          }
        }
      }
    }
    let t = now - recordStart
    if second != Int(t) {
      second = Int(t)
      needsDisplay = true
    }
    guard mode == .recording, size.width >= cut.width + 148 else { return }
    let gain = level(t)
    for (i, b) in bars.enumerated() {
      let n = Double(i)
      let height = 2.6 + 16 * sin(.pi * (n + 0.5) / 12) * abs(sin(t * (7 + n * 0.9) + n)) * gain
      b.position.y = max(38.0, Double(cut.height) + 6) * 0.5 + drop + (flat ? 6 : 0)
      b.bounds = CGRect(x: 0, y: 0, width: 2.4, height: height)
      if b.isHidden { b.isHidden = false }
    }
  }

  // Publish one immutable backing image. AppKit dirty rectangles previously
  // exposed a partial tray when a sublayer changed in the same transaction.
  public override var wantsUpdateLayer: Bool { true }
  public func warm() {
    for state in [Mode.recording, .locked, .copied, .panel, .idle] {
      change(state, immediate: true)
      _ = bitmap()
    }
  }
  public override func updateLayer() {
    guard !isHidden, let c = bitmap() else { return }
    let size = CGSize(width: c.width, height: c.height)
    if body.drawableSize != size { body.drawableSize = size }
    guard let d = body.nextDrawable(), let cmd = queue.makeCommandBuffer(),
      let buffer = queue.device.makeBuffer(
        bytes: c.data!, length: c.bytesPerRow * c.height, options: .storageModeShared),
      let enc = cmd.makeBlitCommandEncoder()
    else { return }
    enc.copy(
      from: buffer, sourceOffset: 0, sourceBytesPerRow: c.bytesPerRow,
      sourceBytesPerImage: c.bytesPerRow * c.height,
      sourceSize: MTLSize(width: c.width, height: c.height, depth: 1), to: d.texture,
      destinationSlice: 0, destinationLevel: 0,
      destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0))
    enc.endEncoding()
    if let presented { d.addPresentedHandler { @Sendable drawable in presented(drawable.presentedTime) } }
    if body.presentsWithTransaction {
      cmd.commit()
      cmd.waitUntilScheduled()
      d.present()
    } else {
      cmd.present(d)
      cmd.commit()
    }
  }
  private func bitmap() -> CGContext? {
    let scale = window?.backingScaleFactor ?? 1
    let width = Int(ceil(bounds.width * scale))
    let height = Int(ceil(bounds.height * scale))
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
    paintBody()
    NSGraphicsContext.restoreGraphicsState()
    return c
  }
  public func paintBody() {
    Paint.clear.setFill()
    bounds.fill(using: .copy)
    guard size.width > 1 else { return }
    if flat { NSGraphicsContext.current!.cgContext.translateBy(x: 0, y: drop + 6) }
    let w = size.width
    let h = size.height
    let rect = CGRect(x: bounds.midX - w / 2, y: 0, width: w, height: h)
    let r = min(h / 2, 17 + min(6, max(0, h - 38) * 0.1))
    let path = NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r)
    path.windingRule = .nonZero
    if !flat {
      let a = rect.minX
      let b = rect.maxX
      path.move(to: CGPoint(x: a - 8, y: 0))
      path.line(to: CGPoint(x: b + 8, y: 0))
      path.curve(
        to: CGPoint(x: b, y: 8), controlPoint1: CGPoint(x: b + 3.6, y: 0),
        controlPoint2: CGPoint(x: b, y: 3.6))
      path.line(to: CGPoint(x: b, y: r))
      path.line(to: CGPoint(x: a, y: r))
      path.line(to: CGPoint(x: a, y: 8))
      path.curve(
        to: CGPoint(x: a - 8, y: 0), controlPoint1: CGPoint(x: a, y: 3.6),
        controlPoint2: CGPoint(x: a - 3.6, y: 0))
      path.close()
    }
    let context = NSGraphicsContext.current!.cgContext
    context.saveGState()
    if (mode == .recording || mode == .locked) && size.width > cut.width {
      context.setShadow(
        offset: CGSize(width: 0, height: 4), blur: 22.4, color: paint.recordingGlow.cgColor)
    }
    Paint.hardware.setFill()
    path.fill()
    context.restoreGState()
    path.addClip()
    guard mode != .idle || moving else { return }
    let layout = mode == .idle ? originSize : target
    let x = bounds.midX - layout.width / 2
    let y = cut.height + (liveTray && flat ? 38 : 0)
    func text(
      _ value: String, _ dx: Double, _ dy: Double, _ pt: Double = Coast.elapsedSize,
      _ color: NSColor = Paint.foreground
    ) {
      (value as NSString).draw(
        at: CGPoint(x: x + dx, y: dy),
        withAttributes: [
          .font: Coast.font(pt), .foregroundColor: color,
        ])
    }
    func photo(_ i: Int, _ top: Double) {
      let box = CGRect(x: x + 15, y: top, width: 67, height: 40)
      NSGraphicsContext.saveGraphicsState()
      NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6).addClip()
      guard rows.indices.contains(i) else {
        NSGraphicsContext.restoreGraphicsState()
        return
      }
      rows[i].picture.draw(
        in: box, from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
      let point = rows[i].point
      let ring = NSBezierPath(
        ovalIn: CGRect(
          x: box.minX + (point.x - 27) * 67 / 640, y: top + (point.y - 27) * 40 / 384, width: 5.65,
          height: 5.65))
      paint.thumbnailFill.setFill()
      ring.fill()
      paint.ring.setStroke()
      ring.lineWidth = 0.52
      ring.stroke()
      NSGraphicsContext.restoreGraphicsState()
    }
    if liveTray {
      text(String(format: "%d:%02d", max(0, second) / 60, max(0, second) % 60), 29, 10)
    }
    switch liveTray ? Mode.panel : visibleMode {
    case .recording, .locked:
      guard w >= cut.width + 50 else { return }
      let edge = bounds.midX - w / 2

      let lock = visibleMode == .locked && w > cut.width + 184
      guard w >= cut.width + 130 else { return }
      if lock {
        Coast.symbol("lock.fill").draw(in: CGRect(x: x + 28, y: 12, width: 12, height: 14))
        text("Click to stop", layout.width - 87, 10, Coast.detailSize, Paint.stop)
      }
      text(
        String(format: "%d:%02d", max(0, second) / 60, max(0, second) % 60),
        edge - x
          + (visibleMode == .locked ? min(47, 29 + max(0, (w - cut.width - 156) * 0.48)) : 29),
        layout.height / 2 - 9)
    case .finishing:
      text("Finishing…", 20, y + 24, Coast.copiedSize)
    case .copied:
      if !flat {
        Paint.copiedDot.setFill()
        NSBezierPath(ovalIn: CGRect(x: x + 14, y: 15, width: 8, height: 8)).fill()
        text(String(format: "%d:%02d", max(0, second) / 60, max(0, second) % 60), 29, 10)
      }
      photo(0, y + 15)
      text(notice.map { "Copied · " + $0 } ?? "Copied", 95, y + 5, Coast.copiedSize)
      text(rows.first?.title ?? "", 95, y + 25, Coast.elapsedSize, Paint.detail)
      text(
        "Screen recording · " + (rows.first?.metadata.components(separatedBy: " · ").last ?? ""),
        95, y + 43, Coast.detailSize, Paint.detail)
    case .panel:
      for (i, recent) in rows.prefix(3).enumerated() {
        let row = y + 8 + Double(i) * 51
        photo(i, row)
        text(recent.title, 93, row + 2)
        text(recent.metadata, 93, row + 21, Coast.detailSize, Paint.metadata)
      }
      for (i, title) in ["Recordings", "Settings"].enumerated() {
        let dx = 12 + Double(i) * (layout.width / 2 - 9)
        Paint.action.setFill()
        NSBezierPath(
          roundedRect: CGRect(x: x + dx, y: y + 163, width: layout.width / 2 - 15, height: 31),
          xRadius: 6, yRadius: 6
        ).fill()
        text(
          title,
          dx
            + (layout.width / 2 - 15
              - (title as NSString).size(withAttributes: [.font: Coast.font(Coast.elapsedSize)]).width) / 2,
          y + 169)
      }
    case .idle: break
    }
  }
}
