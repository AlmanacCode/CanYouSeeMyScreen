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

@MainActor final class Indicator: NSObject {
    private var surfaces = [Surface]()
    private var current: Surface!
    private var link: CADisplayLink?
    private var reveal: Task<Void, Never>?
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var mode = Mode.idle
    private var began = 0.0
    var level = 0.0
    var stopRegion: CGRect? { current.pill.stopRegion }
    var display: UInt32 { current.screen.id }
    var excluded: Set<CGWindowID> {
        Set(surfaces.flatMap { [CGWindowID($0.panel.windowNumber), CGWindowID($0.hud.windowNumber)] })
    }
    var onDisplay: ((UInt32) -> Void)?
    var onStop: (() -> Void)?
    var demo = false
    var onMenu: (() -> Void)?
    var onMode: ((Mode) -> Void)?
    var menuWindow: NSWindow? { status.button?.window }
    var showingCopy: Bool { mode == .copied }
    func repaint() {
        surfaces.forEach { $0.apply(Paint()) }
        updateMenu()
    }
    private lazy var idleIcon = Coast.menuIcon()
    private func updateMenu() {
        status.button?.image = mode == .locked || mode == .recording
            ? Coast.recordingIcon(idleIcon, paint: Paint()) : idleIcon
    }

    func mount() {
        link?.invalidate()
        link = nil
        reveal?.cancel()
        for s in surfaces { s.panel.orderOut(nil); s.ink.orderOut(nil); s.hud.orderOut(nil) }
        surfaces = NSScreen.screens.map { screen in
            let s = Surface(screen, flat: false)
            s.apply(Paint())
            s.pill.level = { [weak self] _ in self?.level ?? 0 }
            s.pill.warm()
            s.panel.orderOut(nil)
            return s
        }
        updateMenu()
        status.button?.target = self
        status.button?.action = #selector(openMenu)
        current = nil
        follow()
    }

    @objc private func openMenu() {
        if mode == .idle, let onMenu { onMenu(); return }
        let menu = NSMenu()
        if mode == .locked {
            menu.addItem(withTitle: "Stop recording", action: #selector(stop), keyEquivalent: "").target = self
        }
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
    @objc private func stop() { onStop?() }

    func follow(location: CGPoint? = nil) {
        let id = location.flatMap { point in
            surfaces.first { CGDisplayBounds($0.screen.id).contains(point) }?.screen.id
        } ?? NSScreen.pointer.id
        guard let next = surfaces.first(where: { $0.screen.id == id }), current !== next else { return }
        inkLog.notice("display \(id, privacy: .public)")
        let old = current
        old?.panel.orderOut(nil)
        old?.edge.isHidden = true
        old?.clearInk()
        link?.invalidate()
        link = nil
        current = next
        status.isVisible = next.pill.flat
        next.pill.recordStart = began
        next.pill.change(mode, immediate: true)
        next.edge.isHidden = mode != .recording
        reveal?.cancel()
        reveal = Task {
            if let old {
                do { try await Task.sleep(for: .seconds(1.0 / Double(max(1, old.screen.maximumFramesPerSecond)))) }
                catch { return }
            }
            guard !Task.isCancelled else { return }
            next.panel.orderFrontRegardless()
            if mode != .idle { animate() }
        }
        onDisplay?(id)
    }

    func show(_ next: Mode, notice: String? = nil, delivery: Pill.Delivery = .copied) {
        current.pill.delivery = delivery
        current.pill.notice = notice
        if next == .recording { began = CACurrentMediaTime(); level = 0 }
        mode = next
        current.pill.recordStart = began
        current.pill.change(next)
        if next == .recording {
            // Submit the first visible change without waiting for a display-link callback.
            current.pill.tick(began + 1 / Double(max(1, current.screen.maximumFramesPerSecond)))
            current.pill.displayIfNeeded()
        }
        current.edge.isHidden = next != .recording
        updateMenu()
        onMode?(next)
        if next != .recording { current.trail.lift() }
        if next == .idle { current.clearInk() }
        animate()
    }

    func draw(_ point: CGPoint, begins: Bool) {
        if begins { current.trail.lift() }
        current.trail.append(CACurrentMediaTime(), current.ink.convertPoint(fromScreen: point))
    }

    private func animate() {
        guard link == nil else { return }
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
        current.pill.tick(now)
        if current.hasInk { current.trail.draw(now) }
        CATransaction.commit()
        if !current.pill.moving && !current.hasInk && mode != .recording && mode != .locked {
            link?.invalidate()
            link = nil
        }
    }

    func monitorPresentation(_ report: @escaping @Sendable (String, Double) -> Void) {
        current.pill.presented = { @Sendable in report("pill", $0) }
        current.trail.presented = { @Sendable in report("ink", $0) }
    }
}
