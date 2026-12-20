import AppKit
import Coast

var reduced: Bool {
  NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    || CommandLine.arguments.contains("--reduce")
}
func asset(_ name: String) -> NSImage {
  NSImage(contentsOf: Bundle.module.url(forResource: name, withExtension: "png")!)!
}
final class Overlay: NSPanel {
  init(_ frame: CGRect, above: Int = 1) {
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
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    frameRect
  }
}

enum Mode { case idle, recording, locked, copied, panel }
final class Pill: NSView {
  override var isFlipped: Bool { true }
  var paint = Paint() {
    didSet {
      dot.backgroundColor = paint.indicator.cgColor
      dot.shadowColor = paint.indicator.cgColor
      bars.forEach { $0.backgroundColor = paint.indicator.cgColor }
      needsDisplay = true
    }
  }
  private(set) var mode = Mode.idle
  private var size = CGSize.zero, originSize = CGSize.zero, target = CGSize.zero
  private var since = 0.0, second = -1
  private let dot = CALayer()
  private var bars = [CALayer]()
  private let pictures = ["juniper", "chart", "code"].map(asset)
  var cut = CGSize.zero
  var flat: Bool { cut.width == 0 }
  private var visibleMode = Mode.idle
  private var drop: Double = 0
  private var fromDrop: Double = 0
  var moving: Bool { size != target || drop != 0 }
  var recordStart = 0.0
  var level: (Double) -> Double = { _ in 0 }

  func mount(_ geometry: NotchGeometry) {
    cut = geometry.cutout?.size ?? .zero
    wantsLayer = true
    dot.bounds = CGRect(x: 0, y: 0, width: 8, height: 8)
    dot.cornerRadius = 4
    dot.shadowRadius = 4
    dot.shadowOpacity = 1
    dot.shadowOffset = .zero
    dot.isHidden = true
    layer!.addSublayer(dot)
    for i in 0..<12 {
      let bar = CALayer()
      bar.backgroundColor = paint.indicator.cgColor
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

  func change(_ next: Mode, immediate: Bool = false) {
    let h = max(38, cut.height + 6)
    let width = max(344, cut.width + 150)
    switch next {
    case .idle: target = cut
    case .recording: target = CGSize(width: cut.width + 156, height: h)
    case .locked: target = CGSize(width: cut.width + 198, height: h)
    case .copied: target = CGSize(width: width, height: cut.height + 72)
    case .panel: target = CGSize(width: width, height: cut.height + 205)
    }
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
    needsDisplay = true
  }

  func tick(_ now: Double) {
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
        x: bounds.midX - size.width / 2 + 18, y: target.height / 2 + drop + (flat ? 6 : 0))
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
    guard mode == .recording, size.width >= target.width - 8 else { return }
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
  override var wantsUpdateLayer: Bool { true }
  override func updateLayer() {
    let scale = window?.backingScaleFactor ?? 1
    let width = Int(ceil(bounds.width * scale))
    let height = Int(ceil(bounds.height * scale))
    guard
      let c = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: Paint.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return }
    c.translateBy(x: 0, y: CGFloat(height))
    c.scaleBy(x: scale, y: -scale)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
    paintBody()
    NSGraphicsContext.restoreGraphicsState()
    layer?.contents = c.makeImage()
  }
  func paintBody() {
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
    Paint.hardware.setFill()
    path.fill()
    path.addClip()
    guard mode != .idle || moving else { return }
    let layout = mode == .idle ? originSize : target
    let x = bounds.midX - layout.width / 2
    let y = cut.height
    func text(
      _ value: String, _ dx: Double, _ dy: Double, _ pt: Double = 13,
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
      pictures[i].draw(
        in: box, from: .zero, operation: .copy, fraction: 1, respectFlipped: true, hints: nil)
      let point = [(90.0, 291.0), (396.0, 204.0), (468.0, 240.0)][i]
      let ring = NSBezierPath(
        ovalIn: CGRect(
          x: box.minX + (point.0 - 27) * 67 / 640, y: top + (point.1 - 27) * 40 / 384, width: 5.65,
          height: 5.65))
      paint.thumbnailFill.setFill()
      ring.fill()
      paint.ring.setStroke()
      ring.lineWidth = 0.52
      ring.stroke()
      NSGraphicsContext.restoreGraphicsState()
    }
    switch visibleMode {
    case .recording, .locked:
      guard w >= cut.width + 50 else { return }
      let edge = bounds.midX - w / 2

      let lock = visibleMode == .locked && w > cut.width + 184
      guard w >= cut.width + 130 else { return }
      if lock {
        Coast.symbol("lock.fill").draw(in: CGRect(x: x + 28, y: 12, width: 12, height: 14))
        text("Click to stop", layout.width - 87, 10, 12, Paint.stop)
      }
      text(
        String(format: "%d:%02d", max(0, second) / 60, max(0, second) % 60),
        edge - x
          + (visibleMode == .locked ? min(47, 29 + max(0, (w - cut.width - 156) * 0.48)) : 29),
        layout.height / 2 - 9)
    case .copied:
      if !flat {
        Paint.copiedDot.setFill()
        NSBezierPath(ovalIn: CGRect(x: x + 14, y: 15, width: 8, height: 8)).fill()
        text(String(format: "%d:%02d", max(0, second) / 60, max(0, second) % 60), 29, 10)
      }
      photo(0, y + 15)
      text("Copied", 95, y + 5, 15)
      text("Make this button bigger.", 95, y + 25, 13, Paint.detail)
      text("Screen recording · 0:05", 95, y + 43, 12, Paint.detail)
    case .panel:
      for (i, title) in [
        "Make this button bigger.", "The sort menu jumps.", "Move this check before save.",
      ].enumerated() {
        let row = y + 8 + Double(i) * 51
        photo(i, row)
        text(title, 93, row + 2)
        text(
          ["Just now · 0:05", "9:28 AM · 0:12", "9:04 AM · 0:31"][i], 93, row + 21, 12,
          Paint.metadata)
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
              - (title as NSString).size(withAttributes: [.font: Coast.font(13)]).width) / 2,
          y + 169)
      }
    case .idle: break
    }
  }
}
