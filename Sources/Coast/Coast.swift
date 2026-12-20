import AppKit

@MainActor public enum Coast {
  public static let unit: CGFloat = 16
  public static let gap = unit * 0.3
  public static let corner = unit * 0.37
  public static let expand = 0.28, flight = 0.32
  private static let descriptor: NSFontDescriptor = {
    let url = (Bundle.main.url(forResource: "Host", withExtension: "ttf") ?? Bundle.module.url(forResource: "Host", withExtension: "ttf")!) as CFURL
    CTFontManagerRegisterFontsForURL(url, .process, nil)
    return (CTFontManagerCreateFontDescriptorsFromURL(url) as! [NSFontDescriptor])[0]
  }()
  public static func symbol(_ name: String, color: NSColor = Paint.foreground) -> NSImage {
    let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)!
    return image.withSymbolConfiguration(.init(paletteColors: [color]))!
  }
  public static func font(_ size: CGFloat, _ weight: Int = 560) -> NSFont {
    let d = descriptor.addingAttributes([.variation: [0x7767_6874: weight]])
    return NSFont(descriptor: d, size: size)!
  }
  public static func ease(_ t: Double) -> Double {
    // Invert the x component of cubic-bezier(.24,.82,.27,1).
    if t <= 0 || t >= 1 { return min(1, max(0, t)) }
    var lo = 0.0
    var hi = 1.0
    for _ in 0..<16 {
      let u = (hi + lo) / 2
      let v = 1 - u
      if 3 * u * v * (0.24 * v + 0.27 * u) + u * u * u < t { lo = u } else { hi = u }
    }
    let u = (hi + lo) / 2
    return 3 * u * (1 - u) * (0.82 + 0.18 * u) + u * u * u
  }
}

public struct NotchGeometry {
  public let cutout: CGRect?
  public let anchor: CGPoint
  @MainActor public init(_ screen: NSScreen, flat: Bool = false) {
    let top = screen.frame.maxY
    let height = screen.safeAreaInsets.top
    if !flat, height > 0, let l = screen.auxiliaryTopLeftArea,
      let r = screen.auxiliaryTopRightArea, r.minX > l.maxX
    {
      cutout = CGRect(x: l.maxX, y: top - height, width: r.minX - l.maxX, height: height)
    } else {
      cutout = nil
    }
    anchor = CGPoint(x: cutout?.midX ?? screen.frame.midX, y: top)
  }
}

public final class Keycap: NSView {
  public override var isFlipped: Bool { true }
  public var paint = Paint() { didSet { needsDisplay = true } }
  public var keyState = Paint.Key.resting { didSet { needsDisplay = true } }
  public var name = "fn" { didSet { needsDisplay = true } }
  public override func draw(_ dirtyRect: NSRect) {
    let u = bounds.height / 3.2
    let shape = NSBezierPath(
      roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: u * 0.34, yRadius: u * 0.34)
    let style = paint.keyStyle(keyState)
    style.fill.setFill()
    shape.fill()
    style.border.setStroke()
    shape.lineWidth = u * 0.075
    shape.stroke()
    func label(_ value: String, _ size: CGFloat, _ x: CGFloat, _ y: CGFloat) {
      (value as NSString).draw(
        at: NSPoint(x: x, y: y),
        withAttributes: [.font: Coast.font(size), .foregroundColor: style.text])
    }
    let icons = ["control": "chevron.up", "fn": "globe", "command": "command"]
    if let icon = icons[name] {
      let fn = name == "fn"
      let image = Coast.symbol(icon, color: style.text)
      image.draw(
        in: CGRect(
          x: fn ? u * 0.45 : bounds.width - u * 1.25, y: fn ? u * 1.9 : u * 0.35, width: u * 0.86,
          height: u * 0.86))
      label(
        name, u * (fn ? 0.86 : 0.64), fn ? bounds.width - 1.22 * u : 0.38 * u, fn ? 0.2 * u : 2 * u)
    } else {
      let width = (name as NSString).size(withAttributes: [.font: Coast.font(u)]).width
      label(name, u, (bounds.width - width) / 2, 0.95 * u)
    }
  }
}

public final class SquareButton: NSButton {
  public override func draw(_ dirtyRect: NSRect) {
    Paint.button.setFill()
    NSBezierPath(roundedRect: bounds, xRadius: Coast.corner, yRadius: Coast.corner).fill()
    let attrs: [NSAttributedString.Key: Any] = [
      .font: Coast.font(16, 660), .foregroundColor: Paint.foreground,
    ]
    let size = (title as NSString).size(withAttributes: attrs)
    (title as NSString).draw(
      at: CGPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2),
      withAttributes: attrs)
  }
}

extension Coast {
  public static func menuIcon() -> NSImage {
    let url = Bundle.main.url(forResource: "menubar", withExtension: "svg")
      ?? Bundle.module.url(forResource: "menubar", withExtension: "svg")!
    let image = NSImage(contentsOf: url)!
    image.size = NSSize(width: 18, height: 18)
    image.isTemplate = true
    return image
  }
  public static let panelSize = CGSize(width: 400, height: 260)
  public static let ringDiameter: CGFloat = 43.2
  public static let elapsedSize: CGFloat = 13, detailSize: CGFloat = 12, copiedSize: CGFloat = 15
  public static func strokeWidth(_ width: CGFloat) -> CGFloat { max(3, width * 0.007) }
}
