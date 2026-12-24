import AppKit
import Coast

extension Desk {
    private static let edge = 14.0, titleX = 86.0

    /// Three rows on one strip: selecting, Recordings, the player. The strip slides, so two never overlap.
    func header() {
        let strip = CGRect(x: 0, y: 0, width: bounds.width, height: Self.headerHeight)
        let empty = owner.clips.isEmpty && shown == nil
        Canvas.box(strip, 0, (empty ? Paint.night : Paint.window).withAlphaComponent(empty ? 0.35 : 0.82))
        let current = detail != nil ? 2 : selecting ? 0 : 1
        let position = glide.value("header", Double(current), 0.34)
        Canvas.group {
            NSBezierPath(rect: strip).addClip()
            for i in 0...2 {
                let y = (Double(i) - position) * Self.headerHeight
                guard abs(y) < Self.headerHeight else { continue }
                let before = targets.count
                switch i {
                case 0: selectionRow(y)
                case 1: titleRow(y)
                default: if let shown { playerRow(shown, y) }
                }
                if i != current { targets.removeSubrange(before...) }
            }
        }
        Canvas.box(.init(x: 0, y: strip.maxY - 1, width: strip.width, height: 1), 0, Paint.divider)
    }
    private func trailing(_ y: Double) -> Shelf {
        Shelf(x: bounds.width - Self.edge, y: y + 10, leftward: true)
    }
    private func titleRow(_ y: Double) {
        Canvas.text("Recordings", .init(16, 660, -0.32), Self.titleX, y + 24, Paint.label, left: true)
        var shelf = trailing(y)
        let waiting = owner.openClash != nil
        button("", on: &shelf, icon: .gear, spoken: waiting ? "Settings, shortcut needs attention" : "Settings") {
            [unowned self] in owner.open(.general)
        }
        if waiting { dot(.init(x: bounds.width - Self.edge - 1.5, y: y + 13.5), ring: Paint.window) }
        guard !owner.clips.isEmpty else { return }
        button("Select", on: &shelf) { [unowned self] in choosing(true) }
        button(owner.clips.size, on: &shelf, icon: .storage, spoken: "Storage, " + owner.clips.size) {
            [unowned self] in navigate(.storage)
        }
        let names = ["Newest", "Largest"]
        segment(names, largest ? 1 : 0, x: shelf.x - Self.segmentWidth(names), y: y + 8) { [unowned self] index in
            largest = index == 1
            offset = 0
            reload()
        }
    }
    private func selectionRow(_ y: Double) {
        let strip = CGRect(x: 0, y: y, width: bounds.width, height: Self.headerHeight)
        NSGradient(
            starting: Paint.selection.withAlphaComponent(0.3), ending: Paint.selection.withAlphaComponent(0.16))!
            .draw(in: strip, angle: 0)
        let picked = owner.clips.filter { chosen.contains($0.url) }
        let any = !picked.isEmpty
        var shelf = trailing(y)
        button("Cancel", on: &shelf) { [unowned self] in choosing(false) }
        let all = picked.count == owner.clips.count
        button(all ? "Select none" : "Select all", on: &shelf) { [unowned self] in
            chosen = all ? [] : Set(owner.clips.map(\.url))
            if all { owner.refresh() }
        }
        let kept = any && picked.allSatisfy(\.kept)
        let keep = kept ? "Stop keeping" : "Keep"
        let icon: Canvas.AppIcon = kept ? .kept : .keep
        let width = buttonWidth(keep, icon: icon) + 8 + buttonWidth("Delete")
        let open = glide.value("picked", any ? 1 : 0, 0.3)
        if open > 0 {
            let left = shelf.x - width * open
            let before = targets.count
            Canvas.group {
                NSBezierPath(rect: .init(x: left, y: y, width: width * open, height: Self.headerHeight)).addClip()
                var row = Shelf(x: left, y: y + 10)
                button(keep, on: &row, icon: icon) { [unowned self] in
                    owner.keep(picked, !kept)
                    choosing(false)
                }
                button("Delete", on: &row, .red) { [unowned self] in
                    owner.remove(picked)
                    choosing(false)
                }
            }
            if !any { targets.removeSubrange(before...) }
        }
        if any { summary = "\(picked.count) selected, \(picked.size)" }
        let roll = glide.value("roll", any ? 1 : 0, 0.28)
        Canvas.group {
            let r = CGRect(x: Self.titleX, y: y + 13, width: shelf.x - width * open - 8 - Self.titleX, height: 22)
            NSBezierPath(rect: r).addClip()
            for (text, dy) in [("Select recordings", -22 * roll), (summary, 22 * (1 - roll))] where abs(dy) < 22 {
                Canvas.text(text, .init(15, 620, -0.15), r.minX, r.midY + dy, Paint.label, left: true)
            }
        }
    }
    private func playerRow(_ clip: Clip, _ y: Double) {
        var row = Shelf(x: Self.titleX, y: y + 10)
        button("", on: &row, icon: .back, spoken: "Back to Recordings") { [unowned self] in close() }
        let title = clip.day + ", " + clip.time, style = TypeStyle(15, 660, -0.3)
        Canvas.text(title, style, row.x, y + 24, Paint.label, left: true)
        Canvas.text(
            clip.size, .init(13, 450), row.x + Canvas.width(title, style) + 10, y + 24.5, Paint.secondary, left: true)
        var shelf = trailing(y)
        copyButton(clip, on: &shelf)
        button("Delete", on: &shelf, .red) { [unowned self] in close { [owner] in owner?.remove([clip]) } }
        button("Show in Finder", on: &shelf) { NSWorkspace.shared.activateFileViewerSelecting([clip.url]) }
        keepButton(owner.clips.first { $0.url == clip.url } ?? clip, on: &shelf)
    }
    func keepButton(_ clip: Clip, on shelf: inout Shelf) {
        button(
            clip.kept ? "Kept" : "Keep", on: &shelf, icon: clip.kept ? .kept : .keep,
            spoken: clip.kept ? "Kept, stop keeping" : "Keep"
        ) { [unowned self] in owner.keep([clip], !clip.kept) }
    }
    func copyWidth(_ clip: Clip) -> Double { owner.copying == clip.url ? buttonWidth("Copying…") : copied == clip.url ? 68 : buttonWidth("Copy") }
    func copyButton(_ clip: Clip, on shelf: inout Shelf) {
        let done = copied == clip.url
        let r = shelf.take(copyWidth(clip))
        button(owner.copying == clip.url ? "Copying…" : done ? "Copied" : "Copy", r, .white, spoken: done ? "Copied" : "Copy recording") {
            [unowned self] in owner.copy(clip)
        }
    }
    /// Say Copied on the button itself for a moment.
    func confirmCopy(_ clip: Clip) {
        copied = clip.url
        announce("Copied")
        needsDisplay = true
        clearCopy?.cancel()
        clearCopy = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(1500)) } catch { return }
            self?.copied = nil
            self?.needsDisplay = true
        }
    }
    /// Something in Settings waits for an answer.
    func dot(_ center: CGPoint, radius: Double = 4.5, ring: NSColor? = nil) {
        func circle(_ r: Double, _ color: NSColor) {
            Canvas.box(.init(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r), r, color)
        }
        if let ring { circle(radius, ring) }
        circle(ring == nil ? radius : radius - 2, Paint.lantern)
    }
}
