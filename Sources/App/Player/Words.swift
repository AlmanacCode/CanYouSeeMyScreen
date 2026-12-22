import AppKit
import Coast
import Recording

/// The words under a recording. What has been said is white, and a click plays from there.
@MainActor final class Words: NSView {
    private struct Piece {
        let text: String, phrase: Int, line: Int
        let x, width: CGFloat
    }
    static let leading: CGFloat = 26
    private static let style = TypeStyle(19, 600, -0.38), gap: CGFloat = 10.5
    private let phrases: [Word]
    private var pieces = [Piece]()
    private let glide = Glide()
    private var link: CADisplayLink?
    /// Where the person scrolled to. Playing on brings the current line back.
    private var held: CGFloat?
    private var hovered: Int?
    var play: (Double) -> Void = { _ in }
    var time = 0.0 {
        didSet {
            guard time != oldValue else { return }
            held = nil
            needsDisplay = true
        }
    }
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    init(_ phrases: [Word], frame: CGRect) {
        self.phrases = phrases
        super.init(frame: frame)
        var line = [(String, Int, CGFloat)]()
        var used = 0.0, row = 0
        func close() {
            var x = (frame.width - used + Self.gap) / 2
            for (text, phrase, width) in line {
                pieces.append(.init(text: text, phrase: phrase, line: row, x: x, width: width))
                x += width + Self.gap
            }
            line = []
            used = 0
            row += 1
        }
        for (i, phrase) in phrases.enumerated() {
            for word in phrase.text.split(whereSeparator: \.isWhitespace).map(String.init) {
                let width = Canvas.width(word, Self.style)
                if used + width > frame.width { close() }
                line.append((word, i, width))
                used += width + Self.gap
            }
        }
        close()
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityValue(phrases.map(\.text).joined(separator: " "))
    }
    required init?(coder: NSCoder) { nil }

    private var limit: CGFloat { max(0, CGFloat((pieces.last?.line ?? 0) + 1) * Self.leading - bounds.height) }
    private var offset: CGFloat {
        let current = pieces.last { phrases[$0.phrase].start <= time }?.line ?? 0
        return min(limit, max(0, held ?? CGFloat(current) * Self.leading))
    }
    private func piece(at point: CGPoint) -> Piece? {
        let y = point.y + offset
        return pieces.first {
            CGFloat($0.line) * Self.leading <= y && y < CGFloat($0.line + 1) * Self.leading
                && $0.x - Self.gap / 2 <= point.x && point.x < $0.x + $0.width + Self.gap / 2
        }
    }
    override func draw(_ dirtyRect: NSRect) {
        glide.frame(
            at: CACurrentMediaTime(),
            still: window == nil || held != nil || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        let top = glide.value("line", offset)
        NSBezierPath(rect: bounds).addClip()
        for piece in pieces {
            let y = (CGFloat(piece.line) + 0.5) * Self.leading - top
            guard y > -Self.leading, y < bounds.height + Self.leading else { continue }
            let said = phrases[piece.phrase].start <= time
            Canvas.text(
                piece.text, Self.style, piece.x, y, .white.withAlphaComponent(said ? 1 : 0.5), left: true)
            if piece.phrase == hovered {
                Canvas.box(.init(x: piece.x, y: y + 10, width: piece.width, height: 1.5), 0, .white)
            }
        }
        if glide.moving, link == nil {
            link = displayLink(target: self, selector: #selector(tick))
            link?.add(to: .main, forMode: .common)
        } else if !glide.moving {
            link?.invalidate()
            link = nil
        }
    }
    @objc private func tick() { needsDisplay = true }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window == nil else { return }
        link?.invalidate()
        link = nil
    }
    override func mouseDown(with event: NSEvent) {
        if let piece = piece(at: convert(event.locationInWindow, from: nil)) { play(phrases[piece.phrase].start) }
    }
    override func scrollWheel(with event: NSEvent) {
        held = min(limit, max(0, offset - event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 16)))
        needsDisplay = true
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(
            .init(rect: bounds, options: [.activeInKeyWindow, .mouseMoved, .mouseEnteredAndExited], owner: self))
    }
    override func mouseMoved(with event: NSEvent) {
        hovered = piece(at: convert(event.locationInWindow, from: nil))?.phrase
        needsDisplay = true
    }
    override func mouseExited(with event: NSEvent) {
        hovered = nil
        needsDisplay = true
    }
}
