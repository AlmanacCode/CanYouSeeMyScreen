import AppKit
import Coast
import Motion

/// Takes the pointer, the keys and VoiceOver while the notch is open. The notch itself draws everything.
private final class TrayPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

extension Preferences {
    /// Whether anyone has ever made a recording here. An empty library does not say, because
    /// recordings are deleted after a while.
    var hasRecorded: Bool {
        get { defaults.bool(forKey: "hasRecorded") }
        set { if newValue != hasRecorded { defaults.set(newValue, forKey: "hasRecorded") } }
    }
}

@MainActor final class Tray: NotchMenu {
    unowned let owner: AppWindows
    let panel: NSPanel = TrayPanel(
        contentRect: .init(x: 0, y: 0, width: Notch.menuWidth, height: 260),
        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    let content = TrayView(frame: CGRect(x: 0, y: 0, width: Notch.menuWidth, height: 260))
    private(set) var isOpen = false
    private var indicator: Indicator { owner.coordinator.indicator }

    init(owner: AppWindows) {
        self.owner = owner
        content.owner = owner
        content.onChange = { [weak self] in self?.changed() }
        panel.isOpaque = false
        panel.backgroundColor = Paint.hit
        panel.hasShadow = false
        panel.level = .init(rawValue: NSWindow.Level.statusBar.rawValue + 3)
        panel.collectionBehavior = [
            .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle, .canJoinAllApplications,
        ]
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.ignoresMouseEvents = false
        panel.acceptsMouseMovedEvents = true
        panel.allowsToolTipsWhenApplicationIsInactive = true
        panel.contentView = content
    }

    private(set) var sharing: SharePreview?
    var height: Double { sharing == nil ? content.height : SharePreview.height }

    func share(_ clip: Clip) {
        guard isOpen, owner.available(clip), sharing == nil else { return }
        let preview = SharePreview(clip: clip, tray: self)
        sharing = preview
        content.reset()
        changed()
        content.addSubview(preview.player)
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            preview.player.alphaValue = 0
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.22
                preview.player.animator().alphaValue = 1
            }
        }
    }

    func back() {
        guard let sharing else { return }
        sharing.stop()
        self.sharing = nil
        panel.makeFirstResponder(content)
        content.reset()
        changed()
    }
    var moving: Bool { content.moving }
    func paint(bottom: Double) { content.paint(bottom: bottom) }

    /// A click on the notch.
    func toggle() {
        if isOpen {
            close()
            return
        }
        guard indicator.acceptsMenu else { return }
        content.issue = nil
        Coast.playOpenSound()
        open()
    }
    /// Something needs fixing before the next recording. Nobody clicked, so this makes no sound.
    func repair(_ stage: Stage) {
        content.issue = stage
        open()
    }
    private func open() {
        content.reset()
        owner.refresh()
        indicator.follow()
        content.top = indicator.menuTop
        isOpen = true
        indicator.openMenu(self) { [weak self] in self?.closed() }
        position()
        panel.orderFrontRegardless()
        panel.makeKey()
        panel.makeFirstResponder(content)
    }
    func close() { if isOpen { indicator.closeMenu() } }
    private func closed() {
        isOpen = false
        panel.orderOut(nil)
        back()
    }
    private func position() {
        let frame = indicator.menuFrame(height)
        if panel.frame != frame { panel.setFrame(frame, display: false) }
        content.layOut()
    }
    private func changed() {
        guard isOpen else { return }
        position()
        indicator.redrawMenu()
    }
}

/// The open notch. Its coordinates start at the top left corner of the panel.
final class TrayView: ActionCanvas, NSViewToolTipOwner {
    weak var owner: AppWindows!
    var issue: Stage?
    /// The height of the camera, or the gap above the panel on a display without one.
    var top = 32.0
    var onChange: () -> Void = {}
    /// The gallery and the tests hold the clock still.
    var clock: Double?
    var pointer: CGPoint? { didSet { if hovered(oldValue) != hovered(pointer) { needsDisplay = true } } }
    private var confirmation: (url: URL, start: Double)?
    private var tips = [CGRect]()

    private static let pitch = 48.0, firstRow = 57.0, footer = 36.0, banner = 46.0
    private var now: Double { clock ?? CACurrentMediaTime() }
    private var rows: ArraySlice<Clip> { owner.clips.prefix(3) }

    // This transparent view handles input. The notch draws the actual pixels in another window.
    // AppKit can report a clean view immediately after invalidation, so forward the request itself.
    override var needsDisplay: Bool {
        get { super.needsDisplay }
        set {
            super.needsDisplay = newValue
            if newValue { onChange() }
        }
    }
    override func draw(_ dirtyRect: NSRect) {}

    /// Under the camera.
    var height: Double {
        if issue != nil { return 62 }
        let news = waiting == nil ? 0 : Self.banner
        if showsKeys { return 14 + 2 * Self.key + 12 + 16 + Self.footer + 14 + news }
        return news + (rows.isEmpty ? 124 : Self.firstRow + Self.pitch * Double(rows.count - 1) + 33 + Self.footer + 14)
    }
    func reset() {
        focused = nil
        pointer = nil
        confirmation = nil
    }

    // MARK: Copied

    private static let roll = 0.21
    var moving: Bool {
        guard let confirmation else { return false }
        return now - confirmation.start < Self.roll
    }
    /// AppWindows calls this only after the pasteboard accepts the recording. Leave the
    /// latest confirmation in place until another copy or the next opening of the tray.
    func confirmCopy(_ clip: Clip) {
        confirmation = (clip.url, now)
        needsDisplay = true
        NSAccessibility.post(
            element: self, notification: .announcementRequested,
            userInfo: [.announcement: "Copied", .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
    // MARK: Pointer

    private func hovered(_ p: CGPoint?) -> Int? { p.flatMap { p in targets.lastIndex { $0.frame.contains(p) } } }
    func over(_ r: CGRect) -> Bool { pointer.map(r.contains) ?? false }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(
            .init(rect: bounds, options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited], owner: self))
    }
    override func mouseMoved(with event: NSEvent) { pointer = convert(event.locationInWindow, from: nil) }
    override func mouseExited(with event: NSEvent) { pointer = nil }
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        focused = nil
        if let index = hovered(point) {
            invoke(index)
        } else if point.y < top {
            // The notch itself closes what it opened. Space between the buttons does nothing.
            owner.tray.close()
        }
    }
    func view(
        _ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData: UnsafeMutableRawPointer?
    ) -> String {
        rows.first { row($0).contains(point) }?.note ?? ""
    }

    // MARK: Layout

    private func row(_ clip: Clip) -> CGRect {
        let i = rows.firstIndex { $0.url == clip.url } ?? 0
        return .init(x: 13, y: top + Self.firstRow + Self.pitch * Double(i) - 22, width: 226, height: 44)
    }
    private func copyFrame(_ clip: Clip) -> CGRect {
        .init(x: 239, y: row(clip).midY - 21, width: 78, height: 42)
    }
    private func shareFrame(_ clip: Clip) -> CGRect {
        .init(x: 317, y: row(clip).midY - 21, width: 44, height: 42)
    }
    private static let pages: [(name: String, symbol: String, page: Desk.Page)] = [
        ("Recordings", "play.rectangle", .library), ("Settings", "gearshape", .general),
    ]
    private func button(_ i: Int, bottom: Double) -> CGRect {
        .init(x: 13 + 177 * Double(i), y: bottom - 14 - Self.footer, width: 171, height: Self.footer)
    }
    /// The new version, above the two buttons.
    private var waiting: String? { owner.updates.waiting }
    private func updateFrame(bottom: Double) -> CGRect {
        .init(x: 281, y: button(0, bottom: bottom).minY - Self.banner + 5, width: 80, height: 32)
    }
    private var repairFrame: CGRect { .init(x: 239, y: top + 13, width: 122, height: 36) }
    private func title(_ clip: Clip) -> String {
        // This label is also read by VoiceOver. Neither the animation nor
        // the accessibility tree needs a whole transcript on every frame.
        let words = clip.text.prefix(100).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return !words.isEmpty ? words : clip.note.isEmpty ? "No speech detected" : "No transcript"
    }
    private func when(_ clip: Clip) -> String { clip.day == "Today" ? clip.time : clip.day }

    /// Everything that can be clicked, where it comes to rest.
    func layOut() {
        targets = []
        // Setting the same notes again would hide the one being read.
        let noted = issue == nil && owner.tray.sharing == nil ? rows.filter { !$0.note.isEmpty }.map { row($0) } : []
        if noted != tips {
            tips = noted
            removeAllToolTips()
            for r in noted { addToolTip(r, owner: self, userData: nil) }
        }
        if let preview = owner.tray.sharing {
            preview.layout(in: self)
            return
        }
        if let issue {
            hit(
                repairFrame,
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
        for clip in rows {
            guard !owner.retention.moving.contains(clip.url) else { continue }
            let spoken = title(clip) + ", " + when(clip) + ", " + clip.length
            hit(row(clip), "Open recording: " + spoken + clip.spokenNote, clip: clip.url) { [unowned self] in
                owner.open(.library)
                owner.view.play(clip)
            }
            let action = owner.copying == clip.url ? "Preparing video" : confirmation?.url == clip.url ? "Copied" : "Copy recording"
            hit(copyFrame(clip), action + ": " + spoken, clip: clip.url) { [unowned self] in owner.copy(clip) }
            hit(shareFrame(clip), "Share recording: " + spoken, clip: clip.url) { [unowned self] in
                owner.tray.share(clip)
            }
        }
        if let waiting {
            hit(updateFrame(bottom: top + height), "Update to version \(waiting)") { [unowned self] in owner.update() }
        }
        for (i, item) in Self.pages.enumerated() {
            hit(button(i, bottom: top + height), item.name) { [unowned self] in owner.open(item.page) }
        }
    }

    // MARK: Drawing

    private static let bright = Notch.ink(0xf6f6f7), quiet = Notch.ink(0xb5b5bc), faint = Notch.ink(0xa1a1a8)

    func paint(bottom: Double) {
        defer { if clock == nil { ring() } }
        if let preview = owner.tray.sharing {
            preview.paint(in: self)
            return
        }
        if let issue {
            Notch.text(
                issue == .screen ? "Screen recording is off" : issue == .keys ? "Accessibility is off" : "Microphone is off",
                21, top + 21, 14, 590, Self.bright)
            Notch.text("Nothing was recorded.", 21, top + 41, 12.5, 430, Self.quiet)
            Canvas.box(repairFrame, 10, Notch.ink(over(repairFrame) ? 0xdfe6f0 : 0xf6f6f7))
            Notch.text("Open Settings", repairFrame.midX, repairFrame.midY, 13, 600, Notch.ink(0x18181a), .middle)
            return
        }
        let edge = button(0, bottom: bottom).minY - (waiting == nil ? 0 : Self.banner)
        Canvas.group {
            Canvas.context.clip(to: .init(x: 0, y: 0, width: bounds.width, height: max(0, edge)))
            if rows.isEmpty { empty() } else { list() }
        }
        if let waiting {
            let r = updateFrame(bottom: bottom)
            Notch.text("Version \(waiting) is available", 21, r.midY, 13, 520, Self.bright)
            Canvas.box(r, 9, Notch.ink(over(r) ? 0xdfe6f0 : 0xf6f6f7))
            Notch.text("Update", r.midX, r.midY, 13, 600, Notch.ink(0x18181a), .middle)
        }
        for (i, item) in Self.pages.enumerated() {
            let r = button(i, bottom: bottom)
            Canvas.box(r, 10, Notch.ink(over(r) ? 0x343437 : 0x1e1e20))
            let icon = Self.symbol(item.symbol)
            let width = 18 + 7 + Notch.width(item.name, 13, 530), x = r.midX - width / 2
            icon.draw(
                in: .init(
                    x: x + 9 - icon.size.width / 2, y: r.midY - icon.size.height / 2, width: icon.size.width,
                    height: icon.size.height),
                from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            Notch.text(item.name, x + 25, r.midY, 13, 530, Notch.ink(0xeeeeee))
        }
    }
    private static var symbols = [String: NSImage]()
    private static func symbol(_ name: String) -> NSImage {
        if let image = symbols[name] { return image }
        let style = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
            .applying(.init(paletteColors: [Notch.ink(0xc8c8cf)]))
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)!.withSymbolConfiguration(style)!
        symbols[name] = image
        return image
    }
    /// Until the first recording, the panel is the lesson. Longer custom shortcuts are written out.
    private var showsKeys: Bool { rows.isEmpty && !owner.prefs.hasRecorded && owner.prefs.labels.count <= 2 }
    private static let key = 48.0
    private func keys() {
        let lines = [("Record", "Hold both keys", false), ("Hands-free", "Hold, then tap space", true)]
        for (i, line) in lines.enumerated() {
            let y = top + 14 + Double(i) * (Self.key + 12)
            var x = 21.0
            for name in owner.prefs.labels + (line.2 ? ["space"] : []) {
                let width = name == "space" ? Self.key * 1.75 : Self.key
                Canvas.key(name, in: .init(x: x, y: y, width: width, height: Self.key), state: .hot)
                x += width + 5
            }
            let left = 21 + 2 * (Self.key + 5) + Self.key * 1.75 + 16
            Notch.text(line.0, left, y + Self.key / 2 - 9, 14, 590, Self.bright)
            Notch.text(line.1, left, y + Self.key / 2 + 10, 12, 430, Self.quiet)
        }
    }
    private func empty() {
        if owner.coordinator.indicator.mode == .recording {
            Notch.text("Recording", 21, top + 26, 14, 590, Self.bright)
            Notch.text("Release the keys to save.", 21, top + 47, 12.5, 430, Self.quiet)
            return
        }
        if showsKeys { keys(); return }
        if owner.prefs.hasRecorded {
            Notch.text("No recent recordings", 21, top + 26, 14, 590, Self.bright)
            if owner.prefs.hours > 0 {
                Notch.text(
                    "Recordings are deleted after \(span(owner.prefs.hours)).", 21, top + 47, 12.5, 430, Self.quiet)
            }
        } else {
            Notch.text(
                "Hold " + owner.prefs.labels.joined(separator: " + ") + " to record", 21, top + 26, 14, 590, Self.bright)
            Notch.text("Press space while holding for hands-free.", 21, top + 47, 12.5, 430, Self.quiet)
        }
    }
    private func list() {
        let heading = owner.coordinator.indicator.mode == .recording ? "Recording · Recent recordings" : "Recent recordings"
        Notch.text(heading, 21, top + 20, 12.5, 520, Self.faint)
        for clip in rows {
            let r = row(clip), copy = copyFrame(clip), leaving = owner.retention.moving.contains(clip.url)
            if over(r) && !leaving { Canvas.box(r, 10, Notch.ink(0x1c1c1e)) }
            let picture = CGRect(x: 21, y: r.midY - 18, width: 58, height: 36)
            owner.view.photo(clip, picture, corner: 6)
            if !clip.note.isEmpty { Canvas.issueMark(at: .init(x: picture.maxX - 16, y: picture.minY - 3)) }
            let words = title(clip)
            Notch.text(
                Self.fit(words, 142), 90, r.midY - 8.5, 13, 520, Notch.ink(clip.text.isEmpty ? 0xc3c3ca : 0xf4f4f5))
            Notch.text(when(clip) + "   ·   " + clip.length, 90, r.midY + 8.5, 11.5, 430, Self.faint)
            if leaving {
                Notch.text("Deleting…", 353, r.midY, 11.5, 430, Self.faint, .right)
                continue
            }
            let share = shareFrame(clip)
            Canvas.box(share.insetBy(dx: 3, dy: 7), 9, Notch.ink(over(share) ? 0x37373a : 0x202023))
            let icon = Self.symbol("square.and.arrow.up")
            icon.draw(in: CGRect(x: share.midX - icon.size.width / 2, y: share.midY - icon.size.height / 2,
                                 width: icon.size.width, height: icon.size.height),
                      from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            let face = copy.insetBy(dx: 4, dy: 7)
            if owner.copying == clip.url {
                Canvas.box(face, 9, Paint.sidebar)
                Notch.text("Copying…", face.midX, face.midY, 11.5, 540, Paint.label, .middle)
            } else if let confirmation, confirmation.url == clip.url {
                let age = now - confirmation.start
                let progress = clock == nil && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                    ? 1 : Notch.spring(age / Self.roll)
                let pulse = 1.6 * sin(progress * .pi)
                Canvas.box(face.insetBy(dx: -pulse, dy: -pulse), 9, Notch.ink(0x78dfba))
                Notch.text("✓ Copied", face.midX, face.midY, 12, 620, Notch.ink(0x08251c), .middle)
            } else {
                Canvas.box(face, 9, Notch.ink(over(copy) ? 0x37373a : 0x202023))
                Notch.text("Copy", face.midX, face.midY, 12.5, 540, Notch.ink(0xf4f4f5), .middle)
            }
        }
    }
    /// One line, cut between words where that leaves enough to read.
    static func fit(_ text: String, _ width: Double) -> String {
        // No line this narrow holds more, and a transcript can be very long.
        let start = String(text.prefix(80))
        if start.count == text.count && Notch.width(text, 13, 520) <= width { return text }
        var lower = 0, upper = start.count
        while lower < upper {
            let middle = (lower + upper + 1) / 2
            if Notch.width(String(start.prefix(middle)) + "…", 13, 520) <= width {
                lower = middle
            } else {
                upper = middle - 1
            }
        }
        var cut = String(start.prefix(lower))
        if let space = cut.lastIndex(of: " "), cut.distance(from: cut.startIndex, to: space) > 10,
            !text.dropFirst(cut.count).hasPrefix(" ") { cut = String(cut[..<space]) }
        while let last = cut.last, last.isWhitespace || last.isPunctuation { cut.removeLast() }
        return cut + "…"
    }
}
