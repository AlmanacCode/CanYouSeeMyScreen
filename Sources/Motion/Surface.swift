import AppKit
import Coast

@MainActor public final class Surface {
    public let panel: Overlay, ink: Overlay, pill: Pill, screen: NSScreen
    public let trail: Ink
    public var hasInk: Bool { trail.hasInk }
    public func clearInk() { trail.clear() }
    public let hud: Overlay
    /// Takes the clicks. The pill itself never does, so its empty corners cannot get in the way.
    public let touch: Touch
    public let edge = CALayer(), ring = CALayer()
    public func apply(_ paint: Paint) {
        trail.color = paint.drawing
        if trail.hasInk { trail.draw(CACurrentMediaTime()) }
        edge.borderColor = paint.edge.cgColor
        ring.borderColor = paint.ring.cgColor
        ring.backgroundColor = paint.ringFill.cgColor
    }
    public init(_ screen: NSScreen, flat: Bool) {
        self.screen = screen
        let geometry = NotchGeometry(screen, flat: flat)
        let anchor = geometry.anchor
        let size = Pill.size(geometry.cutout?.size ?? .zero)
        panel = Overlay(CGRect(x: anchor.x - size.width / 2, y: anchor.y - size.height, width: size.width, height: size.height))
        pill = Pill(frame: CGRect(origin: .zero, size: size))
        touch = Touch()
        panel.contentView = pill
        pill.mount(geometry)
        ink = Overlay(screen.frame, above: 0)
        ink.contentView!.wantsLayer = true
        hud = Overlay(screen.frame, above: 0)
        hud.contentView!.wantsLayer = true
        edge.frame = hud.contentView!.bounds
        edge.frame.size.height += 16
        edge.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        edge.cornerRadius = 12
        edge.borderWidth = Coast.unit * 0.2
        ring.bounds = CGRect(x: 0, y: 0, width: Coast.ringDiameter, height: Coast.ringDiameter)
        ring.borderWidth = Coast.unit * 0.17
        ring.cornerRadius = Coast.ringDiameter / 2
        ring.isHidden = true
        edge.isHidden = true
        hud.contentView!.layer!.addSublayer(edge)
        hud.contentView!.layer!.addSublayer(ring)
        trail = Ink(
            view: ink.contentView!, width: Coast.strokeWidth(screen.frame.width),
            scale: screen.backingScaleFactor)
        hud.orderFrontRegardless()
        ink.orderFrontRegardless()
        panel.orderFrontRegardless()
    }
    /// A rectangle in the pill, on the screen.
    public func place(_ rect: CGRect) -> CGRect { panel.convertToScreen(pill.convert(rect, to: nil)) }
    public func takeDown() {
        for window in [panel, ink, hud, touch] { window.orderOut(nil) }
    }
}

/// An invisible button over part of the notch.
public final class Touch: NSPanel {
    public var onClick: (() -> Void)?
    public var onHover: ((Bool) -> Void)?
    private let view = TouchView(frame: .zero)
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = Paint.hit
        hasShadow = false
        level = .init(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        collectionBehavior = [
            .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle, .canJoinAllApplications,
        ]
        hidesOnDeactivate = false
        animationBehavior = .none
        ignoresMouseEvents = false
        contentView = view
    }
    public override var canBecomeKey: Bool { false }
    public override var canBecomeMain: Bool { false }
    public override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    /// `name` is what VoiceOver says.
    public func cover(_ frame: CGRect, _ name: String) {
        view.setAccessibilityLabel(name)
        setFrame(frame, display: false)
        orderFrontRegardless()
    }
}

private final class TouchView: NSView {
    private var owner: Touch? { window as? Touch }
    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }
    required init?(coder: NSCoder) { nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { owner?.onClick?() }
    override func accessibilityPerformPress() -> Bool {
        owner?.onClick?()
        return true
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(.init(rect: bounds, options: [.activeAlways, .mouseEnteredAndExited], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { owner?.onHover?(true) }
    override func mouseExited(with event: NSEvent) { owner?.onHover?(false) }
}
