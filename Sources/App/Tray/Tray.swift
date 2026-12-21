import AppKit
import Coast
import Motion

private final class TrayPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
@MainActor final class Tray: NSObject {
    unowned let owner: AppWindows
    let panel: NSPanel = TrayPanel(
        contentRect: .init(x: 0, y: 0, width: 400, height: 260), styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered, defer: false)
    let content = TrayView(frame: CGRect(x: 0, y: 0, width: 400, height: 260))
    var link: CADisplayLink?
    var start = 0.0, from = 0.0, target = 0.0
    init(owner: AppWindows) {
        self.owner = owner
        super.init()
        content.owner = owner
        content.progress = 0
        content.visibility = 0
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.colorSpace = .sRGB
        panel.level = .init(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        panel.collectionBehavior = [
            .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle, .canJoinAllApplications,
        ]
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.contentView = content
    }
    func toggle() {
        guard !owner.coordinator.phase.live else { return }
        if target == 1 {
            close()
            return
        }
        content.issue = nil
        reveal()
    }
    func repair(_ stage: Stage) {
        content.issue = stage
        reveal()
    }
    func reveal() {
        content.focused = nil
        position()
        move(1)
        panel.orderFrontRegardless()
        panel.makeKey()
        panel.makeFirstResponder(content)
        owner.refresh()
    }
    func position() {
        let screen = NSScreen.pointer
        let geometry = NotchGeometry(screen)
        content.cut = geometry.cutout?.size ?? .zero
        let top = geometry.cutout == nil ? screen.visibleFrame.maxY - 5 : screen.frame.maxY
        panel.setFrame(
            CGRect(
                x: geometry.anchor.x - content.size.width / 2, y: top - content.size.height,
                width: content.size.width, height: content.size.height), display: false)

    }
    func hide() {
        target = 0
        finish()
    }
    func close() { if target != 0 { move(0) } }
    func move(_ value: Double) {
        target = value
        from = content.progress
        start = CACurrentMediaTime()
        link?.invalidate()
        panel.ignoresMouseEvents = true
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            finish()
            return
        }
        link = content.displayLink(target: self, selector: #selector(frame))
        link?.add(to: .main, forMode: .common)
        frame()
    }
    @objc func frame() {
        let p = (CACurrentMediaTime() - start) / Coast.expand
        if p >= 1 {
            finish()
            return
        }
        content.progress = from + (target - from) * Coast.ease(p)
        content.slide = target == 1 ? Layout.traySlide(p * Coast.expand) : 0
        content.visibility = target == 1 ? TrayView.reveal(p) : 0
    }
    func finish() {
        link?.invalidate()
        link = nil
        content.progress = target
        content.visibility = target
        content.slide = target
        if target == 0 {
            panel.orderOut(nil)
        } else {
            panel.ignoresMouseEvents = false
        }
    }
}
final class TrayView: ActionCanvas, NSViewToolTipOwner {
    weak var owner: AppWindows!
    var issue: Stage?
    var progress = 1.0 { didSet { needsDisplay = true } }
    var visibility = 1.0, slide = 1.0
    static func reveal(_ fraction: Double) -> Double {
        let elapsed = fraction * Coast.expand
        return Layout.ease((elapsed - 0.1) / 0.2)
    }
    var cut = CGSize(width: 180, height: 30)

    var size: CGSize {
        CGSize(
            width: issue == nil ? 344 : 384,
            height: cut.height + (issue != nil ? 53 : owner.clips.isEmpty ? 90 : 205))
    }
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let index = targets.lastIndex(where: { $0.frame.contains(point) }) {
            invoke(index)
        } else {
            owner.tray.close()
        }
    }
    func view(
        _ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData: UnsafeMutableRawPointer?
    ) -> String {
        guard let i = targets.firstIndex(where: { $0.frame.contains(point) }),
            owner.clips.indices.contains(i) else { return "" }
        return owner.clips[i].note
    }
    func actions() {
        targets = []
        if let issue {
            hit(
                .init(x: 259, y: cut.height + 13, width: 109, height: 27),
                "Open System Settings for "
                    + (issue == .screen ? "screen recording" : issue == .keys ? "Accessibility" : "microphone")
            ) { [unowned self] in
                Task {
                    do {
                        try await owner.services.request(issue)
                        owner.tray.close()
                    } catch {
                        owner.open(.general)
                        owner.view.notice = "Open Privacy & Security in System Settings."
                    }
                }
            }
            return
        }
        for (i, clip) in owner.clips.prefix(3).enumerated() {
            hit(
                .init(x: 11, y: cut.height + 8 + CGFloat(i) * 50, width: 322, height: 50),
                owner.retention.moving.contains(clip.url) ? "" :
                    "Copy " + clip.day + " " + clip.time + ", " + clip.length + clip.spokenNote
            ) { [unowned self] in owner.copy(clip) }
        }
        let y = size.height - (owner.clips.isEmpty ? 46 : 39)
        hit(.init(x: 11, y: y, width: 158, height: 29), "Recordings") { [unowned self] in owner.open(.library) }
        hit(.init(x: 175, y: y, width: 158, height: 29), "Settings") { [unowned self] in owner.open(.general) }
    }
    override func draw(_ dirtyRect: NSRect) {
        actions()
        removeAllToolTips()
        defer { ring() }
        let w = cut.width + (size.width - cut.width) * progress
        let h = cut.height + (size.height - cut.height) * progress
        let r = CGRect(x: bounds.midX - w / 2, y: 0, width: w, height: h)
        Canvas.group {
            Canvas.box(r, 13.6 + 9.6 * progress, .black)
            if cut != .zero { Canvas.box(CGRect(x: r.minX, y: 0, width: w, height: min(23.2, h / 2)), 0, .black) }
            NSBezierPath(rect: r).addClip()
            Canvas.context.translateBy(x: bounds.midX - size.width / 2, y: cut.height)
            if let issue {
                Canvas.box(.init(x: 19, y: 22, width: 9, height: 10), 4.5, .clear, Paint().drawing, 2)
                Canvas.label(
                    issue == .screen
                        ? "Screen recording is off"
                        : issue == .keys ? "Accessibility is off" : "Microphone is off", 39.5, 17, 14.08, 600,
                    .white)
                Canvas.label("Nothing was recorded", 39.5, 36.5, 12.64, 450, Paint.detail)
                Canvas.box(.init(x: 259, y: 13, width: 109, height: 27), Coast.corner, .white)
                Canvas.label("Open Settings", 313.5, 26.5, 13.08, 650, .black, center: true)
                return
            }
            Canvas.group(visibility) {
                Canvas.context.translateBy(x: 0, y: -5.6 * (1 - slide))
                if owner.clips.isEmpty {
                    Canvas.label("No recordings yet", 172, 25, 14, 480, Paint.secondary, center: true)
                }
                for (i, clip) in owner.clips.prefix(3).enumerated() {
                    let y = Double(i) * 50 + 13
                    owner.view.photo(clip, .init(x: 17, y: y, width: 67, height: 40))
                    if !clip.note.isEmpty {
                        Canvas.issueMark(at: .init(x: 63, y: y + 2))
                        if progress == 1 {
                            addToolTip(targets[i].frame, owner: self, userData: nil)
                        }
                    }
                    if owner.retention.moving.contains(clip.url) {
                        Canvas.label("Moving to Trash…", 215, y + 20, 11.84, 400, Paint.metadata)
                    } else {
                        Canvas.label("Copy", 294, y + 20, 11.84, 400, Paint.metadata)
                    }
                    Canvas.label(clip.time, 95, y + 12, 13.44, 600, .white)
                    Canvas.label(clip.length, 95, y + 27.5, 11.84, 400, Paint.metadata)
                }
                for (i, name) in ["Recordings", "Settings"].enumerated() {
                    let rect = CGRect(
                        x: 11 + 164 * Double(i), y: size.height - cut.height - (owner.clips.isEmpty ? 46 : 39),
                        width: 158, height: 29)
                    Canvas.box(rect, Coast.corner, Paint.action)
                    Canvas.label(name, rect.midX, rect.midY, 13.12, 560, .white, center: true)
                }
            }
        }
    }
}
