import AppKit
import Coast

@MainActor final class PermissionCard: NSView, NSDraggingSource {
    static let size = CGSize(width: 380, height: 76)
    let icon = CGRect(x: 13, y: 10, width: 56, height: 56)
    var appIcon = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
    var message = "" {
        didSet {
            setAccessibilityLabel(message)
            needsDisplay = true
        }
    }
    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        Canvas.box(bounds, 14, Paint.guide.withAlphaComponent(0.96), Paint.keyBorder)
        appIcon.draw(
            in: icon, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
            hints: nil)
        Canvas.text(message, .init(15, 550), 78, bounds.midY, left: true)
    }
    override func mouseDown(with event: NSEvent) {
        guard icon.contains(convert(event.locationInWindow, from: nil)),
            Bundle.main.bundleURL.pathExtension == "app"
        else { return }
        let item = NSDraggingItem(pasteboardWriter: Bundle.main.bundleURL as NSURL)
        item.setDraggingFrame(icon, contents: appIcon)
        beginDraggingSession(with: [item], event: event, source: self)
    }
    func draggingSession(
        _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation { .copy }
}

@MainActor final class PermissionGuide {
    private let card = PermissionCard(frame: CGRect(origin: .zero, size: PermissionCard.size))
    private let panel = makePanel()
    private let ring = makePanel()
    private var row: CGRect?
    private var lastFrame: CGRect?
    private var search: Task<Void, Never>?
    private var lastSearch = ContinuousClock.now - .seconds(1)
    private static func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        return panel
    }
    init() {
        panel.setContentSize(PermissionCard.size)
        panel.contentView = card
        card.setAccessibilityElement(true)
        card.setAccessibilityRole(.image)
        ring.ignoresMouseEvents = true
        ring.contentView?.wantsLayer = true
        ring.contentView?.layer?.cornerRadius = 9
        ring.contentView?.layer?.borderWidth = 3
        ring.contentView?.layer?.borderColor = Paint().drawing.cgColor
    }
    func hide() {
        panel.orderOut(nil)
        ring.orderOut(nil)
        search?.cancel()
        search = nil
        row = nil
        lastFrame = nil
    }
    func follow(_ permission: SetupPermission) {
        guard let settings = NSWorkspace.shared.frontmostApplication,
            settings.bundleIdentifier == SetupSettings.bundleID,
            !SetupSettings.promptShowing(), let frame = SetupSettings.windowFrame(),
            let area = NSScreen.screens.max(by: { overlap($0, frame) < overlap($1, frame) })?
                .visibleFrame
        else {
            hide()
            return
        }
        if frame != lastFrame {
            row = nil
            lastFrame = frame
        }
        if search == nil && AXIsProcessTrusted()
            && ContinuousClock.now - lastSearch > .milliseconds(650)
        {
            lastSearch = .now
            let pid = settings.processIdentifier
            let names: Set<String> = [
                "Can You See My Screen",
                Bundle.main.bundleURL.deletingPathExtension().lastPathComponent,
                Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                    ?? "Can You See My Screen Dev",
            ]
            search = Task { [weak self] in
                let result = await Task.detached(priority: .utility) {
                    SetupSettings.row(pid: pid, title: permission.rawValue, names: names)
                }.value
                guard !Task.isCancelled, let self else { return }
                search = nil
                if lastFrame == frame { row = result?.intersection(frame) }
            }
        }
        let target = row.flatMap { $0.isEmpty ? nil : $0 }
        let message = permission.guidance(found: target != nil)
        if card.message != message { card.message = message }
        panel.setFrameOrigin(Self.origin(frame, area, target))
        if !panel.isVisible { panel.orderFrontRegardless() }
        if let target {
            ring.setFrame(target.insetBy(dx: -2, dy: -2), display: true)
            if !ring.isVisible { ring.orderFrontRegardless() }
        } else if ring.isVisible {
            ring.orderOut(nil)
        }
    }
    private func overlap(_ screen: NSScreen, _ frame: CGRect) -> CGFloat {
        let part = screen.frame.intersection(frame)
        return part.width * part.height
    }
    static func origin(_ frame: CGRect, _ area: CGRect, _ target: CGRect?) -> CGPoint {
        let size = PermissionCard.size
        let x = min(
            max((target?.midX ?? frame.midX + 95) - size.width / 2, area.minX + 8),
            area.maxX - size.width - 8)
        if frame.minY - size.height - 10 >= area.minY {
            return CGPoint(x: x, y: frame.minY - size.height - 10)
        }
        let y = min(
            max((target?.midY ?? frame.midY) - size.height / 2, area.minY + 8),
            area.maxY - size.height - 8)
        if frame.maxX + size.width + 10 <= area.maxX { return CGPoint(x: frame.maxX + 10, y: y) }
        if frame.minX - size.width - 10 >= area.minX {
            return CGPoint(x: frame.minX - size.width - 10, y: y)
        }
        return CGPoint(x: area.minX + 8, y: area.minY + 8)
    }
}
