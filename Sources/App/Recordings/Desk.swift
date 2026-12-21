import AVFoundation
import AppKit
import Coast
import CoreImage
import Shortcut

final class Desk: ActionCanvas, NSViewToolTipOwner {
    enum Page: Int, CaseIterable { case general, recording, drawing, connections, storage, library }
    weak var owner: AppWindows!
    var page = Page.library
    var notice = "" {
        didSet {
            needsDisplay = true
            if !notice.isEmpty && notice != oldValue {
                NSAccessibility.post(
                    element: self, notification: .announcementRequested,
                    userInfo: [.announcement: notice, .priority: NSAccessibilityPriorityLevel.high.rawValue])
            }
        }
    }
    var shortcutRead: Task<Void, Never>?
    var shortcutNote = "" { didSet { needsDisplay = true } }
    var bindingHint: String? { didSet { needsDisplay = true } }
    var binding = false
    var flags = CGEventFlags()
    var key: UInt16?
    var chosen = Set<URL>()
    var selecting = false, largest = false
    var offset = 0.0, limit = 0.0
    var blurTask: Task<Void, Never>?
    var blur: NSImage?
    var detail: Clip?
    var confirmation = [Clip]()
    var player: (any ClipPlayer)?
    var playback: Task<Void, Never>?
    var thumbnails = NSCache<NSURL, NSImage>()
    var pending = Set<URL>(), failed = Set<URL>()
    var color = Paint.selectedIndex
    var motion: CADisplayLink?
    var began = 0.0, progress = 1.0, duration = 0.0
    var points = [CGPoint]()
    var arranged = [(Clip, CGRect, String?)]()
    override func handleKey(_ event: NSEvent) -> Bool {
        if event.type == .keyDown, [123, 124].contains(event.keyCode), let focused,
            targets.indices.contains(focused), targets[focused].keyboardOnly, let player
        {
            player.keyDown(with: event)
            return true
        }
        return super.handleKey(event)
    }
    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        notice = ""
        focused = nil
        targets.last { !$0.keyboardOnly && $0.frame.contains(p) }?.run()
        needsDisplay = true
    }
    func button(
        _ title: String, _ r: CGRect, _ color: NSColor = Paint.label, spoken: String? = nil,
        _ f: @escaping () -> Void
    ) {
        Canvas.cap(title, r, color)
        hit(r, spoken ?? title, f)
    }
    func navigate(_ next: Page) {
        dismiss()
        page = next
        if next == .connections && !owner.fixture {
            Task {
                await owner.refreshAgents()
                if page == .connections, let error = owner.connectionErrors.values.first { notice = error }
            }
        }
        offset = 0
        choosing(false)
        notice = ""
        points = []
        checkShortcut()
        stopMotion()
    }
    func choosing(_ value: Bool) {
        selecting = value
        chosen = []
        reload()
    }
    func dismiss() {
        focused = nil
        cancelBinding()
        confirmation = []
        playback?.cancel()
        player?.stop()
        player?.removeFromSuperview()
        player = nil
        detail = nil
        setAccessibilityHelp(nil)
        removeAllToolTips()
        blurTask?.cancel()
        blurTask = nil
        blur = nil
        needsDisplay = true
    }
    override func advance(backward: Bool) {
        // Keep only the visible tile targets. Scroll the next keyboard destination into view.
        if let focused, targets.indices.contains(focused), let url = targets[focused].clip,
            let i = arranged.firstIndex(where: { $0.0.url == url })
        {
            let next = i + (backward ? -1 : 1)
            if arranged.indices.contains(next) {
                let (clip, rect, _) = arranged[next]
                let top = selecting ? 85.0 : 49
                if rect.minY - offset < top || rect.maxY + 24 - offset > bounds.maxY {
                    offset = min(limit, max(0, rect.minY - top - 35))
                    needsDisplay = true
                    displayIfNeeded()
                }
                if let index = targets.firstIndex(where: { $0.clip == clip.url }) {
                    focus(index)
                    return
                }
            }
        }
        super.advance(backward: backward)
    }
    func view(
        _ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData: UnsafeMutableRawPointer?
    ) -> String {
        detail?.note ?? ""
    }
    override func scrollWheel(with event: NSEvent) {
        guard page == .library, detail == nil, confirmation.isEmpty else { return }
        focused = nil
        offset = min(limit, max(0, offset - event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 16)))
        needsDisplay = true
    }
    func animate(_ seconds: Double) {
        stopMotion()
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, window != nil else {
            needsDisplay = true
            return
        }
        duration = seconds
        began = CACurrentMediaTime()
        progress = 0
        motion = displayLink(target: self, selector: #selector(tick))
        motion?.add(to: .main, forMode: .common)
    }
    @objc func tick() {
        progress = min(1, (CACurrentMediaTime() - began) / duration)
        needsDisplay = true
        if progress == 1 { stopMotion() }
    }
    func stopMotion() {
        progress = 1
        motion?.invalidate()
        motion = nil
    }
    override func draw(_ dirtyRect: NSRect) {
        targets = []
        Canvas.box(bounds, 15, Paint.window)
        if page == .library { library() } else { settings() }
        if owner.fixture {
            for (i, c) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() {
                Canvas.box(.init(x: 16 + Double(i) * 19, y: 17, width: 12, height: 12), 6, c)
            }
        }
        if let detail {
            Canvas.group(confirmation.isEmpty ? Layout.ease(min(1, progress * 0.3 / 0.22)) : 1) { sheet(detail) }
        }
        if !confirmation.isEmpty { confirm() }
        ring()
        if !notice.isEmpty {
            let rect = CGRect(x: 128, y: 470, width: 620, height: 36)
            Canvas.box(rect, Coast.corner, Paint.control)
            Canvas.notice(notice, in: rect, style: Layout.status)
        }
    }
}
