import AppKit
import Coast

/// The words and the app's icon on the card. The card itself is the setup window.
@MainActor final class PermissionCard: NSView, NSDraggingSource {
    static let size = CGSize(width: 380, height: 76)
    // For the narrow strip beside Settings on a small display.
    static let tall = CGSize(width: 212, height: 148)
    /// Dims the picture behind the words, whatever the hour of its sky.
    static let shade = Paint.guide.withAlphaComponent(0.34)
    private var stacked: Bool { bounds.width < Self.size.width }
    var icon: CGRect {
        CGRect(x: stacked ? bounds.midX - 25 : 14, y: 13, width: 50, height: 50)
    }
    var appIcon = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
    var message = "" { didSet { if message != oldValue { changed() } } }
    var detail = "" { didSet { if detail != oldValue { changed() } } }
    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
    }
    required init?(coder: NSCoder) { nil }
    private func changed() {
        setAccessibilityLabel(message + " " + detail)
        needsDisplay = true
    }
    override var isFlipped: Bool { true }
    override func setFrameSize(_ newSize: NSSize) {
        if newSize != frame.size { needsDisplay = true }
        super.setFrameSize(newSize)
    }
    // A drag from the card must not bring setup forward and take System Settings' focus.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func shouldDelayWindowOrdering(for event: NSEvent) -> Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        appIcon.draw(
            in: icon, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
            hints: nil)
        guard stacked else {
            Canvas.text(message, .init(15, 600), 78, bounds.midY - 10, left: true)
            Canvas.text(detail, .init(12.5, 520), 78, bounds.midY + 12, Paint.words, left: true)
            return
        }
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        let text = NSMutableAttributedString(
            string: message + "\n",
            attributes: [.font: Coast.font(15, 600), .foregroundColor: NSColor.white])
        text.append(
            NSAttributedString(
                string: detail,
                attributes: [.font: Coast.font(12.5, 520), .foregroundColor: Paint.words]))
        text.addAttribute(
            .paragraphStyle, value: centered, range: NSRange(location: 0, length: text.length))
        text.draw(
            with: CGRect(x: 12, y: 74, width: bounds.width - 24, height: 68),
            options: .usesLineFragmentOrigin)
    }
    override func mouseDown(with event: NSEvent) {
        NSApp.preventWindowOrdering()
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

/// Finds the card's place beside System Settings, and outlines the app's row when it can.
@MainActor final class PermissionGuide {
    private let ring = NSPanel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
        defer: false)
    private(set) var row: CGRect?
    private(set) var frame: CGRect?
    private var search: Task<Void, Never>?
    private var lastSearch = ContinuousClock.now - .seconds(1)
    init() {
        ring.level = .floating
        ring.hidesOnDeactivate = false
        ring.isOpaque = false
        ring.backgroundColor = .clear
        ring.hasShadow = false
        ring.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        ring.ignoresMouseEvents = true
        ring.contentView?.wantsLayer = true
        ring.contentView?.layer?.cornerRadius = 9
        ring.contentView?.layer?.borderWidth = 3
        ring.contentView?.layer?.borderColor = Paint().drawing.cgColor
    }
    func hide() {
        ring.orderOut(nil)
        search?.cancel()
        search = nil
        row = nil
        frame = nil
    }
    func look(on page: String, in frame: CGRect, desk: any SetupDesk, ring shown: Bool) {
        if let last = self.frame, frame != last {
            // The row travels with the window. A new size can lay the list out again.
            row =
                frame.size == last.size
                ? row?.offsetBy(dx: frame.minX - last.minX, dy: frame.minY - last.minY) : nil
        }
        self.frame = frame
        if search == nil && ContinuousClock.now - lastSearch > .milliseconds(650) {
            lastSearch = .now
            search = Task { [weak self] in
                let result = await desk.row(on: page)?.intersection(frame)
                guard !Task.isCancelled, let self else { return }
                search = nil
                if self.frame == frame { row = result.flatMap { $0.isEmpty ? nil : $0 } }
            }
        }
        if shown, let row {
            ring.setFrame(row.insetBy(dx: -2, dy: -2), display: true)
            if !ring.isVisible { ring.orderFrontRegardless() }
        } else if ring.isVisible {
            ring.orderOut(nil)
        }
    }
    /// A place that never covers Settings: below, above, right, left, then another display.
    /// `areas` starts with the display Settings is on. Nil when nothing is free.
    static func place(_ frame: CGRect, _ areas: [CGRect], _ target: CGRect?) -> CGRect? {
        let gap = 10.0
        guard let area = areas.first else { return nil }
        func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
            min(max(value, low + 8), high - 8)
        }
        for size in [PermissionCard.size, PermissionCard.tall] {
            let x = clamp(
                (target?.midX ?? frame.midX + 95) - size.width / 2, area.minX,
                area.maxX - size.width)
            let y = clamp(
                (target?.midY ?? frame.midY) - size.height / 2, area.minY, area.maxY - size.height)
            let spots = [
                CGPoint(x: x, y: frame.minY - size.height - gap),
                CGPoint(x: x, y: frame.maxY + gap),
                CGPoint(x: frame.maxX + gap, y: y),
                CGPoint(x: frame.minX - size.width - gap, y: y),
            ]
            for spot in spots {
                let card = CGRect(origin: CGPoint(x: round(spot.x), y: round(spot.y)), size: size)
                if area.contains(card) && !card.intersects(frame) { return card }
            }
        }
        for other in areas.dropFirst() {
            let size = PermissionCard.size
            let card = CGRect(
                x: round(clamp(frame.midX - size.width / 2, other.minX, other.maxX - size.width)),
                y: round(clamp(frame.midY - size.height / 2, other.minY, other.maxY - size.height)),
                width: size.width, height: size.height)
            if !card.intersects(frame) { return card }
        }
        return nil
    }
}
