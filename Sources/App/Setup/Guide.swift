import AppKit
import Coast

/// The words and the app's icon on the card. The card itself is the setup window.
@MainActor final class PermissionCard: NSView, NSDraggingSource {
    static let size = CGSize(width: 416, height: 108)
    // For the narrow strip beside Settings on a small display.
    static let tall = CGSize(width: 220, height: 224)
    /// Dims the picture behind the words, whatever the hour of its sky.
    static let shade = NSColor(srgbRed: 0.03, green: 0.09, blue: 0.18, alpha: 0.86)
    private var stacked: Bool { bounds.width < Self.size.width }
    var icon: CGRect {
        CGRect(x: stacked ? bounds.midX - 38 : 10, y: stacked ? 8 : 16, width: 76, height: 76)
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
    private var bounce: Task<Void, Never>?
    private var lift = 0.0

    func emphasize() {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        bounce?.cancel()
        bounce = Task { [weak self] in
            let start = CACurrentMediaTime()
            while !Task.isCancelled, let self {
                let t = min(1, (CACurrentMediaTime() - start) / 0.65)
                lift = 9 * abs(sin(2 * .pi * t)) * (1 - t)
                needsDisplay = true
                if t >= 1 { break }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }
    override func draw(_ dirtyRect: NSRect) {
        appIcon.draw(in: icon.offsetBy(dx: 0, dy: -lift), from: .zero, operation: .sourceOver,
                     fraction: 1, respectFlipped: true, hints: nil)
        let style = NSMutableParagraphStyle()
        style.alignment = stacked ? .center : .left
        style.paragraphSpacing = 4
        let text = NSMutableAttributedString(string: message + "\n", attributes: [
            .font: Coast.font(19, 670), .foregroundColor: NSColor.white, .paragraphStyle: style])
        text.append(NSAttributedString(string: detail, attributes: [
            .font: Coast.font(15, 500), .foregroundColor: NSColor(white: 1, alpha: 0.87),
            .paragraphStyle: style]))
        let x = stacked ? 10.0 : 95.0
        let width = bounds.width - x - 12
        let height = ceil(text.boundingRect(with: CGSize(width: width, height: 200),
                                            options: .usesLineFragmentOrigin).height)
        text.draw(with: CGRect(x: x, y: stacked ? 87 : round((bounds.height - height) / 2),
                               width: width, height: height + 2), options: .usesLineFragmentOrigin)
    }
    override func mouseDown(with event: NSEvent) {
        NSApp.preventWindowOrdering()
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.contains(point), Bundle.main.bundleURL.pathExtension == "app" else { return }
        let item = NSDraggingItem(pasteboardWriter: Bundle.main.bundleURL as NSURL)
        item.setDraggingFrame(CGRect(x: point.x - 38, y: point.y - 38, width: 76, height: 76), contents: appIcon)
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
    /// A place that never covers Settings: right, left, below, above, then another display.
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
                CGPoint(x: frame.maxX + gap, y: y),
                CGPoint(x: frame.minX - size.width - gap, y: y),
                CGPoint(x: x, y: frame.minY - size.height - gap),
                CGPoint(x: x, y: frame.maxY + gap),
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
