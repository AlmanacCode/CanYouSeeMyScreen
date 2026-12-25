import AppKit
import Coast
import Motion
import os

private let inkLog = Logger(subsystem: "dev.almanac.cysms", category: "ink")

extension NSScreen {
    var id: CGDirectDisplayID {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! CGDirectDisplayID
    }
    static var pointer: NSScreen {
        screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? screens[0]
    }
}

/// A single indicator follows the pointer during capture. Keep a surface ready on
/// each display so moving across a screen boundary never requires creating a window.
@MainActor final class Indicator: NSObject {
    private var surfaces = [Surface]()
    private var current: Surface!
    private var link: CADisplayLink?
    private(set) var mode = Mode.idle
    private var face = Face.idle
    private var began = 0.0
    var level = 0.0
    /// In the coordinates of a mouse event, whose origin is the top left of the first display.
    var stopRegion: CGRect? {
        guard mode == .locked else { return nil }
        let frame = current.place(current.pill.stopRegion)
        return CGRect(
            x: frame.minX, y: CGDisplayBounds(CGMainDisplayID()).height - frame.maxY, width: frame.width,
            height: frame.height)
    }
    var display: UInt32 { current.screen.id }
    var excluded: Set<CGWindowID> {
        Set(surfaces.flatMap { surface in
            [surface.panel, surface.hud, surface.touch].map(\.windowNumber).filter { $0 > 0 }.map { CGWindowID($0) }
        })
    }
    var onDisplay: ((UInt32) -> Void)?
    var onStop: (() -> Void)?
    var demo = false
    /// Someone clicked the idle notch.
    var onMenu: (() -> Void)?
    var onMode: ((Mode) -> Void)?
    /// There is no menu bar item. The notch is in the same place on every display.
    var menuWindow: NSWindow? { nil }
    /// The message and the idle camera both lead to the same menu. A
    /// pending dismissal only resets the message, never the opened menu.
    var acceptsMenu: Bool { mode == .recording || mode == .idle || mode == .copied || mode == .unavailable }
    func repaint() { surfaces.forEach { $0.apply(Paint()) } }

    func mount() {
        link?.invalidate()
        link = nil
        dropMenu()
        if mode == .idle { face = .idle }
        surfaces.forEach { $0.takeDown() }
        surfaces = NSScreen.screens.map { screen in
            let s = Surface(screen, flat: false)
            s.apply(Paint())
            s.pill.level = { [weak self] in Self.loudness(self?.level ?? 0) }
            s.pill.warm()
            s.touch.onHover = { [weak self, weak s] inside in
                guard let self, let s else { return }
                s.pill.hovered = inside
                updateVisibility()
            }
            s.touch.onClick = { [weak self, weak s] in
                guard let self, let s else { return }
                if s === current, mode == .locked { onStop?(); return }
                guard acceptsMenu else { return }
                move(to: s)
                onMenu?()
            }
            return s
        }
        current = nil
        follow()
        Coast.readyOpenSound()
    }

    /// The level comes in as eight times the peak. Speech fills the mark, and a quiet room leaves it still.
    static func loudness(_ level: Double) -> Double {
        let peak = 20 * log10(max(level, 1e-6) / 8)
        return min(1, max(0, (peak + 44) / 26))
    }

    func follow(location: CGPoint? = nil) {
        let id = location.flatMap { point in
            surfaces.first { CGDisplayBounds($0.screen.id).contains(point) }?.screen.id
        } ?? NSScreen.pointer.id
        guard let next = surfaces.first(where: { $0.screen.id == id }) else { return }
        move(to: next)
    }

    private func move(to next: Surface) {
        guard current !== next else { return }
        inkLog.notice("display \(next.screen.id, privacy: .public)")
        let old = current
        if menu != nil { closeMenu() }
        link?.invalidate()
        link = nil
        old?.pill.hovered = false
        current = next
        if let old {
            old.showEdge(false)
            old.clearInk()
            if face != .idle { old.pill.change(.idle, immediate: true) }
        }
        next.showEdge(mode == .recording || mode == .locked)
        if face != .idle { next.pill.change(face, immediate: true) }
        arrangeSurfaces()
        animate()
        onDisplay?(next.screen.id)
    }

    private func face(_ mode: Mode, _ notice: String?, _ delivery: Pill.Delivery) -> Face {
        switch mode {
        case .idle: .idle
        case .recording: .listening
        case .locked: .handsFree
        case .finishing: .transcribing
        case .unavailable: .problem(notice ?? "")
        case .copied:
            switch delivery {
            case .pasted: .done(notice)
            case .copied: .copied(notice)
            case .saved: .saved(notice)
            case .quiet: .quiet(notice)
            case .update: .update(notice ?? "")
            }
        }
    }

    func show(_ next: Mode, notice: String? = nil, delivery: Pill.Delivery = .copied) {
        if next == .recording { began = CACurrentMediaTime(); level = 0 }
        mode = next
        // A message that runs out while the panel is open must not close the panel.
        if next == .idle && menu != nil { return }
        face = face(next, notice, delivery)
        dropMenu()
        let now = CACurrentMediaTime()
        current.pill.change(face, at: now)
        if next == .recording || next == .locked {
            // Submit the first visible change without waiting for a display-link callback.
            current.pill.tick(now + 1 / Double(max(1, current.screen.maximumFramesPerSecond)))
            current.pill.displayIfNeeded()
        }
        current.showEdge(next == .recording || next == .locked)
        arrangeSurfaces()
        onMode?(next)
        if next != .recording { current.trail.lift() }
        if next == .idle { current.clearInk() }
        animate()
    }

    /// Rest at the physical camera (or on the primary screen with no camera).
    /// Other screens expose the same control only when pointed at.
    private func updateVisibility() {
        guard let current else { return }
        let visible: Surface?
        if mode == .idle && menu == nil && !current.pill.moving {
            visible = surfaces.first { $0.pill.hovered } ?? surfaces.first { !$0.pill.flat } ?? surfaces.first
        } else {
            visible = current
        }
        for surface in surfaces {
            let hidden = surface !== visible
            if surface.pill.isHidden != hidden {
                surface.pill.isHidden = hidden
                // A face change while hidden skips the Metal draw.
                if !hidden { surface.pill.needsDisplay = true }
            }
        }
    }

    private func arrangeSurfaces() {
        updateVisibility()
        surfaces.forEach { arrangeTouch($0) }
    }

    /// While holding the keys, the menu leaves the capture running. The whole pill stops a hands-free recording. Otherwise clicks go through.
    private func arrangeTouch(_ surface: Surface) {
        if surface === current && mode == .locked {
            surface.touch.cover(surface.place(surface.pill.stopRegion), "Stop recording")
        } else if acceptsMenu && (surface !== current || menu == nil) {
            surface.touch.cover(surface.place(surface.pill.openRegion), "Open recordings and settings")
        } else {
            surface.touch.orderOut(nil)
        }
    }

    // MARK: The open panel

    private weak var menu: (any NotchMenu)?
    private var onMenuClosed: (() -> Void)?
    var menuTop: Double { current.pill.menuTop }

    /// Grows the notch into the panel under the pointer. `closed` runs once, however the panel goes away.
    func openMenu(_ menu: any NotchMenu, closed: @escaping () -> Void) {
        dropMenu()
        if mode != .recording { mode = .idle }
        self.menu = menu
        onMenuClosed = closed
        face = .menu
        surfaces.forEach { $0.pill.contents = menu }
        current.pill.change(.menu)
        arrangeSurfaces()
        animate()
    }
    func closeMenu() {
        guard menu != nil else { return }
        dropMenu()
        face = mode == .recording ? .listening : .idle
        current.pill.change(face)
        arrangeSurfaces()
        animate()
    }
    private func dropMenu() {
        guard menu != nil else { return }
        menu = nil
        let closed = onMenuClosed
        onMenuClosed = nil
        closed?()
    }
    func redrawMenu() {
        guard menu != nil else { return }
        current.pill.resizeMenu()
        current.pill.needsDisplay = true
        animate()
    }
    /// Where the panel is on the screen, once it is open.
    func menuFrame(_ height: Double) -> CGRect { current.place(current.pill.menuRegion(height)) }

    // MARK: Frames

    func draw(_ point: CGPoint, begins: Bool) {
        if begins { current.trail.lift() }
        current.trail.append(CACurrentMediaTime(), current.ink.convertPoint(fromScreen: point))
    }

    private var busy: Bool { mode == .recording || current.hasInk || surfaces.contains { $0.pill.live } }
    private func animate() {
        guard link == nil, busy else { return }
        link = current.screen.displayLink(target: self, selector: #selector(frame))
        link?.add(to: .main, forMode: .common)
    }

    @objc private func frame() {
        let now = CACurrentMediaTime()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if demo && mode == .recording {
            let t = now - began
            level = 0.55 + 0.4 * sin(10 * t)
            let frame = current.screen.frame
            draw(CGPoint(x: frame.midX + frame.width * 0.1 * cos(5 * t),
                         y: frame.midY + frame.height * 0.1 * sin(5 * t)), begins: false)
        }
        surfaces.forEach { $0.pill.tick(now) }
        if mode == .idle && menu == nil && !current.pill.moving { updateVisibility() }
        if current.hasInk { current.trail.draw(now) }
        CATransaction.commit()
        if !busy {
            link?.invalidate()
            link = nil
        }
    }

    func monitorPresentation(_ report: @escaping @Sendable (String, Double) -> Void) {
        for surface in surfaces {
            surface.pill.presented = { @Sendable in report("pill", $0) }
            surface.trail.presented = { @Sendable in report("ink", $0) }
        }
    }
}
