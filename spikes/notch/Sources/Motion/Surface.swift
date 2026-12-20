import AppKit
import Coast

public final class Surface {
  public let panel: Overlay, ink: Overlay, pill: Pill, screen: NSScreen
  public let trail: Ink
  public var hasInk: Bool { trail.hasInk }
  public func clearInk() { trail.clear() }
  public let hud: Overlay
  public let edge = CALayer(), ring = CALayer()
  public func apply(_ paint: Paint) {
    pill.paint = paint
    trail.color = paint.drawing
    if trail.hasInk { trail.draw(CACurrentMediaTime(), nil) }
    edge.borderColor = paint.edge.cgColor
    ring.borderColor = paint.ring.cgColor
    ring.backgroundColor = paint.ringFill.cgColor
  }
  public init(_ screen: NSScreen, flat: Bool, rows: [Recent]) {
    self.screen = screen
    let geometry = NotchGeometry(screen, flat: flat)
    let anchor = geometry.anchor
    let width = max(400, (geometry.cutout?.width ?? 0) + 220)
    panel = Overlay(CGRect(x: anchor.x - width / 2, y: anchor.y - 260, width: width, height: 260))
    pill = Pill(frame: CGRect(x: 0, y: 0, width: width, height: 260))
    panel.contentView = pill
    pill.mount(geometry)
    pill.rows = rows
    ink = Overlay(screen.frame, above: 0)
    ink.contentView!.wantsLayer = true
    hud = Overlay(screen.frame, above: 0)
    hud.contentView!.wantsLayer = true
    edge.frame = hud.contentView!.bounds
    edge.frame.size.height += 16
    edge.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
    edge.cornerRadius = 12
    edge.borderWidth = Coast.unit * 0.2
    ring.bounds = CGRect(x: 0, y: 0, width: 43.2, height: 43.2)
    ring.borderWidth = Coast.unit * 0.17
    ring.cornerRadius = 21.6
    ring.isHidden = true
    edge.isHidden = true
    hud.contentView!.layer!.addSublayer(edge)
    hud.contentView!.layer!.addSublayer(ring)
    trail = Ink(
      view: ink.contentView!, width: max(3, screen.frame.width * 0.007),
      scale: screen.backingScaleFactor)
    hud.orderFrontRegardless()
    ink.orderFrontRegardless()
    panel.orderFrontRegardless()
  }
  public func draw(_ now: Double, _ point: CGPoint?) {
    trail.draw(now, point.map { ink.convertPoint(fromScreen: $0) })
  }
}
