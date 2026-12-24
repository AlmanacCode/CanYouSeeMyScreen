import AppKit
import Coast
import Motion

/// Controls use the same hit map, keyboard focus and drawing surface as the recent list.
@MainActor final class SharePreview {
    static let height = 368.0
    private weak var tray: Tray?
    private let clip: Clip
    let player = RecordingPlayer(frame: .zero, transport: .window)
    private let caption = NSTextField(labelWithString: "")
    private(set) var subtitles: Bool
    private(set) var cues: [SharedVideo.Cue] = []
    private(set) var status = ""
    private var busy = true
    private(set) var copied = false
    private(set) var operation: Task<Void, Never>?
    private var picker: NSSharingServicePicker?

    init(clip: Clip, tray: Tray) {
        self.clip = clip
        self.tray = tray
        subtitles = tray.owner.prefs.shareSubtitles
        player.frame = CGRect(x: 14, y: tray.content.top + 40, width: Notch.menuWidth - 28, height: 226)
        caption.font = .systemFont(ofSize: 12, weight: .semibold)
        caption.textColor = .white
        caption.alignment = .center
        caption.backgroundColor = NSColor(white: 0.085, alpha: 1)
        caption.drawsBackground = true
        caption.wantsLayer = true
        caption.layer?.cornerRadius = 4
        caption.layer?.masksToBounds = true
        caption.isHidden = true
        player.addSubview(caption)
        player.onTime = { [weak self] time in self?.updateCaption(at: time) }
        operation = Task { [weak self] in
            guard let self else { return }
            defer { busy = false; refresh() }
            do {
                async let phrases = Task.detached { try SharedVideo.cues(folder: clip.url) }.value
                try await player.open(folder: clip.url, autoplay: false)
                cues = try await phrases
                if cues.isEmpty { subtitles = false }
                updateCaption(at: 0)
            } catch {
                subtitles = false
                status = "Preview unavailable"
            }
        }
    }

    private func refresh() {
        if tray?.sharing === self { tray?.content.needsDisplay = true }
    }

    private var lastSpoken = 0
    private func updateCaption(at time: Double) {
        guard subtitles, let cue = cues.first(where: { $0.start <= time && time < $0.end }) else {
            caption.isHidden = true
            return
        }
        let spoken = cue.spokenLength(at: time)
        guard caption.isHidden || caption.stringValue != cue.text || lastSpoken != spoken else { return }
        lastSpoken = spoken
        caption.isHidden = false
        let styled = NSMutableAttributedString(attributedString: cue.styled(spoken: spoken, size: 12))
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        styled.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: styled.length))
        caption.attributedStringValue = styled
        let picture = player.videoBounds
        let width = min(picture.width - 12, caption.intrinsicContentSize.width + 12)
        caption.frame = CGRect(x: picture.midX - width / 2, y: picture.maxY - 35, width: width, height: 18)
    }

    func stop() {
        operation?.cancel()
        player.onTime = nil
        player.stop()
        player.removeFromSuperview()
        picker = nil
    }

    func deliver(copy: Bool) {
        guard !busy else { return }
        guard let tray, tray.owner.available(clip) else {
            status = "Recording unavailable"
            refresh()
            return
        }
        player.pause()
        copied = false
        busy = true
        status = "Preparing video…"
        refresh()
        let revision = tray.owner.coordinator.clipboard.changeCount
        operation = Task { [weak self] in
            guard let self else { return }
            defer { busy = false; refresh() }
            do {
                let url = try await SharedVideo.prepare(folder: clip.url, subtitles: subtitles)
                try Task.checkCancellation()
                guard tray.sharing === self, tray.owner.available(clip), let view = tray.panel.contentView else {
                    status = "Recording unavailable"
                    return
                }
                if copy {
                    let board = tray.owner.coordinator.clipboard
                    guard board.changeCount == revision else {
                        status = "Clipboard changed. Copy again."
                        return
                    }
                    try await VideoClipboard.copyVideo(url, to: board)
                    copied = true
                } else {
                    let picker = NSSharingServicePicker(items: [url])
                    self.picker = picker
                    let y = view.isFlipped ? view.bounds.maxY - 34 : 34
                    picker.show(relativeTo: CGRect(x: view.bounds.width * 0.75, y: y, width: 1, height: 1),
                                of: view, preferredEdge: .minY)
                }
                status = ""
            } catch {
                if !Task.isCancelled {
                    NSLog("Video sharing failed: %@", (error as NSError).domain + " " + String((error as NSError).code))
                    status = "Couldn’t prepare video. Try again."
                }
            }
        }
    }

    func toggle() {
        subtitles.toggle()
        updateCaption(at: player.progress * (player.media?.duration ?? 0))
        copied = false
        status = ""
    }

    private var top: CGFloat { player.frame.minY - 40 }
    private var back: CGRect { CGRect(x: 12, y: top, width: 36, height: 40) }
    private var close: CGRect { CGRect(x: Notch.menuWidth - 48, y: top, width: 36, height: 40) }
    private var option: CGRect { CGRect(x: 14, y: player.frame.maxY, width: Notch.menuWidth - 28, height: 46) }
    private func button(_ copy: Bool) -> CGRect {
        let width = (option.width - 8) / 2
        return CGRect(x: copy ? option.minX : option.maxX - width, y: option.maxY, width: width, height: 42)
    }

    func layout(in view: TrayView) {
        view.hit(back, "Back to recent recordings") { [weak self] in self?.tray?.back() }
        view.hit(close, "Close") { [weak self] in self?.tray?.close() }
        guard !busy else { return }
        if !cues.isEmpty {
            view.hit(option, subtitles ? "Turn off subtitles" : "Turn on subtitles") { [weak self] in self?.toggle() }
        }
        view.hit(button(true), copied ? "Copied" : "Copy video") { [weak self] in self?.deliver(copy: true) }
        view.hit(button(false), "Share…") { [weak self] in self?.deliver(copy: false) }
    }

    func paint(in view: TrayView) {
        func icon(_ name: String, _ center: CGFloat, _ y: CGFloat, size: CGFloat = 16) {
            Canvas.icon(name, CGRect(x: center - size / 2, y: y - size / 2, width: size, height: size), Paint.label)
        }
        for (rect, name) in [(back, "chevron.left"), (close, "xmark")] {
            if view.over(rect) { Canvas.box(rect.insetBy(dx: 2, dy: 4), 9, Paint.sidebar) }
            icon(name, rect.midX, rect.midY, size: 13)
        }
        let error = !busy && !cues.isEmpty && !status.isEmpty
        Notch.text(error ? status : "Share recording", option.midX, back.midY, error ? 13 : 15, 600, Paint.label, .middle)
        if busy || cues.isEmpty {
            let message = status.isEmpty ? (busy ? "Loading preview…" : "No subtitles available") : status
            Notch.text(message, option.midX, option.midY, 13, 480, Paint.secondary, .middle)
        } else {
            icon("captions.bubble", option.minX + 10, option.midY)
            Notch.text("Show subtitles on this video", Double(option.minX) + 27, option.midY, 13, 480, Paint.label)
            Canvas.toggle(subtitles ? 1 : 0, CGRect(x: option.maxX - 35, y: option.midY - 10, width: 35, height: 20))
        }
        for copy in [true, false] {
            let r = button(copy)
            let title = copy ? (copied ? "Copied" : "Copy video") : "Share…"
            let symbol = copy ? (copied ? "checkmark" : "doc.on.doc") : "square.and.arrow.up"
            Canvas.box(r, 11, !busy && view.over(r) ? Paint.control : Paint.sidebar)
            let x = Double(r.midX) - (Notch.width(title, 13, 560) + 24) / 2
            icon(symbol, x + 8, r.midY)
            Notch.text(title, x + 24, r.midY, 13, 560, busy ? Paint.tertiary : Paint.label)
        }
    }
}
