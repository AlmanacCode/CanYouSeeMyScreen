import AVFoundation
import AppKit
import Coast

/// The same player hosts full-size recordings and the compact lesson reviews.
@MainActor final class RecordingPlayer: NSView {
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    // Dragging along the waveform must not drag the window.
    override var mouseDownCanMoveWindow: Bool { transport == .window ? false : super.mouseDownCanMoveWindow }
    private lazy var play = AccessibleControl { [weak self] _ in self?.toggle() }
    private lazy var position = AccessibleControl { [weak self] direction in
        guard let self, let media else { return }
        seek(progress + direction / media.duration)
    }
    private let player = AVPlayer()
    private lazy var video = AVPlayerLayer(player: player)
    private let cursor = CALayer()
    private(set) var media: RecordingMedia?
    /// Called with the time in seconds whenever it changes.
    var onTime: ((Double) -> Void)?
    /// Only the picture, while the window moves it back to its place in the grid.
    var bare = false { didSet { needsDisplay = true } }
    private var revision = 0
    private var link: CADisplayLink?
    private(set) var progress = 0.0
    private var paused = true
    private var dragging = false
    let transport: Transport
    let metrics: Metrics
    var videoBounds: CGRect { bare ? bounds : metrics.video(in: bounds) }
    var bar: CGRect { metrics.bar(in: bounds) }
    var seekBounds: CGRect { metrics.seek(in: bounds) }
    init(frame: NSRect, transport: Transport = .waveform) {
        self.transport = transport
        metrics = transport.metrics
        super.init(frame: frame)
        wantsLayer = true
        video.videoGravity = .resizeAspect
        video.cornerRadius = metrics.radius
        video.masksToBounds = true
        layer?.addSublayer(video)
        cursor.contents = NSCursor.arrow.image.cgImage(
            forProposedRect: nil, context: nil, hints: nil)
        cursor.contentsGravity = .resizeAspect
        video.addSublayer(cursor)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Recording player")
    }
    required init?(coder: NSCoder) { nil }
    override func layout() {
        super.layout()
        CATransaction.begin()
        // Every frame of that move is already timed, so Core Animation must not add its own.
        CATransaction.setDisableActions(bare)
        video.frame = videoBounds
        CATransaction.commit()
        updateCursor()
    }
    func open(folder: URL, autoplay: Bool) async throws {
        stop()
        let token = revision
        let take = try await RecordingMedia.read(folder)
        guard revision == token else { throw CancellationError() }
        media = take
        player.replaceCurrentItem(with: AVPlayerItem(url: take.movie))
        needsLayout = true
        link = displayLink(target: self, selector: #selector(refreshPlayback))
        link?.isPaused = !autoplay
        link?.add(to: .main, forMode: .common)
        if autoplay { player.play() }
        needsDisplay = true
    }
    func stop() {
        revision += 1
        link?.invalidate()
        link = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        media = nil
        cursor.isHidden = true
        progress = 0
        paused = true
    }
    func toggle() {
        if player.rate == 0 {
            if progress >= 0.999 { seek(0) }
            player.play()
            link?.isPaused = false
        } else {
            pause()
        }
    }
    func stepForward() {
        guard let media else { return }
        seek(progress + 1 / media.duration)
    }
    func seek(_ fraction: Double) {
        guard let media else { return }
        progress = min(1, max(0, fraction))
        player.seek(
            to: .init(seconds: progress * media.duration, preferredTimescale: 600),
            toleranceBefore: .zero, toleranceAfter: .zero)
        updateCursor()
        needsDisplay = true
    }
    @objc private func refreshPlayback() {
        guard let media else { return }
        let changed = paused != (player.rate == 0)
        paused = player.rate == 0
        if paused { link?.isPaused = true }
        let t = player.currentTime().seconds
        guard t.isFinite else {
            needsDisplay = changed || player.currentItem?.status == .failed
            return
        }
        if !dragging && (t / media.duration != progress || changed) {
            progress = t / media.duration
            updateCursor()
            needsDisplay = true
        }
    }
    private func updateCursor() {
        updateAccessibility()
        if let media { onTime?(progress * media.duration) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let media, let p = media.point(at: progress * media.duration, in: videoBounds) else {
            cursor.isHidden = true
            return
        }
        cursor.isHidden = false
        cursor.frame = cursorRect(p)
    }
    private func cursorRect(_ p: CGPoint) -> CGRect {
        let w = max(6, videoBounds.width * 0.016)
        return .init(x: p.x, y: p.y, width: w, height: w * 1.55)
    }
    override func draw(_ dirtyRect: NSRect) {
        guard let media, !bare else { return }
        if player.currentItem?.status == .failed {
            Canvas.text("Reopen the recording to try again.", Layout.label, bar.midX, bar.midY)
            return
        }
        controls(media, progress, paused)
    }
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let p = convert(event.locationInWindow, from: nil)
        if seekBounds.contains(p) {
            dragging = true
            mouseDragged(with: event)
        } else if metrics.play(in: bounds).contains(p) || videoBounds.contains(p) {
            toggle()
        }
    }
    override func mouseDragged(with event: NSEvent) {
        if dragging {
            seek(
                (convert(event.locationInWindow, from: nil).x - seekBounds.minX) / seekBounds.width)
        }
    }
    override func mouseUp(with event: NSEvent) { dragging = false }
    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 48, 36, 76:
            if let view = superview, view.acceptsFirstResponder {
                window?.makeFirstResponder(view)
                view.keyDown(with: event)
            } else {
                super.keyDown(with: event)
            }
        case 49: toggle()
        case 123, 124:
            seek(progress + (event.keyCode == 123 ? -1 : 1) / max(1, media?.duration ?? 1))
        default: super.keyDown(with: event)
        }
    }
    func render(
        _ media: RecordingMedia, image: CGImage, at fraction: Double, in rect: CGRect,
        paused: Bool = false
    ) {
        Canvas.group {
            Canvas.context.translateBy(x: rect.minX, y: rect.minY)
            let b = videoBounds
            let k = min(b.width / CGFloat(image.width), b.height / CGFloat(image.height))
            let w = CGFloat(image.width) * k
            let h = CGFloat(image.height) * k
            Canvas.group {
                NSImage(cgImage: image, size: .zero).draw(
                    in: .init(x: b.midX - w / 2, y: b.midY - h / 2, width: w, height: h),
                    from: .zero,
                    operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                if let p = media.point(at: media.duration * fraction, in: b) {
                    NSCursor.arrow.image.draw(
                        in: cursorRect(p), from: .zero, operation: .sourceOver, fraction: 1,
                        respectFlipped: true, hints: nil)
                }
            }
            controls(media, fraction, paused)
        }
    }
}

extension RecordingPlayer {
    func pause() {
        player.pause()
        paused = true
        link?.isPaused = true
        updateAccessibility()
        needsDisplay = true
    }
    func play(from time: Double) {
        guard let media else { return }
        seek(time / media.duration)
        player.play()
        link?.isPaused = false
    }
    func occluded(_ hidden: Bool) {
        if hidden { pause() }
        link?.isPaused = hidden || paused
    }
    override func accessibilityChildren() -> [Any]? {
        guard let window else { return [] }
        for (element, rect) in [(play, metrics.play(in: bounds)), (position, seekBounds)] {
            element.setAccessibilityParent(self)
            element.setAccessibilityFrame(window.convertToScreen(convert(rect, to: nil)))
        }
        play.setAccessibilityRole(.button)
        position.setAccessibilityRole(.slider)
        position.setAccessibilityLabel("Recording position")
        position.setAccessibilityMinValue(0)
        updateAccessibility()
        return [play, position]
    }
    private func updateAccessibility() {
        guard window != nil else { return }
        play.setAccessibilityLabel(paused ? "Play" : "Pause")
        play.setAccessibilityValue(paused ? "Paused" : "Playing")
        let duration = media?.duration ?? 0
        position.setAccessibilityMaxValue(duration)
        position.setAccessibilityValue(progress * duration)
        position.setAccessibilityValueDescription(
            Coast.clock(progress * duration) + " of " + Coast.clock(duration))
    }
}
extension RecordingPlayer { func muteForTest() { player.isMuted = true } }
