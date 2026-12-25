import AppKit
import Coast

/// The one window: Recordings, its player and Settings, drawn on a single canvas.
final class Desk: ActionCanvas {
    enum Page: Int, CaseIterable { case general, recording, drawing, connections, storage, library }
    /// The bar at the bottom. It offers one way back, then closes itself.
    struct Offer {
        static let seconds = 8.0
        let text: String, action: String
        /// Automatic deletion waits for these until the bar closes.
        var held = Set<URL>()
        var left = Self.seconds
        let run: () -> Void
        /// Runs when the bar goes away without its action being taken.
        let ended: () -> Void
    }
    struct Tile {
        let clip: Clip
        /// In the scrolled content, which starts under the header.
        let frame: CGRect
        let picture: CGSize
    }
    static let size = CGSize(width: 876, height: 620)
    static let headerHeight = 48.0

    weak var owner: AppWindows!
    var page = Page.library

    // Movement
    let glide = Glide()
    /// The gallery sets this to look at one moment of a movement.
    var clock: Double?
    private var link: CADisplayLink?
    private var ticked = 0.0
    var moves: Bool { window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    // The pointer
    var pointer: CGPoint?
    private var under: Int?

    // The bar
    private(set) var offer: Offer?
    private var bar = (text: "", action: "")
    private var barFrame = CGRect.zero
    var notice = "" {
        didSet {
            needsDisplay = true
            if !notice.isEmpty && notice != oldValue { announce(notice) }
        }
    }

    // Recordings
    var chosen = Set<URL>()
    var selecting = false, largest = false
    var offset = 0.0, limit = 0.0
    var arranged = [Tile]()
    var headings = [(title: String, y: Double)]()
    var copied: URL?
    var clearCopy: Task<Void, Never>?
    /// What the header last said was selected, while it rolls away.
    var summary = ""
    let pictures = NSCache<NSString, NSImage>()
    var pending = Set<String>(), failed = Set<String>()

    // The player. `shown` outlives `detail` while the picture travels back.
    var detail: Clip?, shown: Clip?
    var player: (any ClipPlayer)?
    var words: Words?
    var playback: Task<Void, Never>?, closing: Task<Void, Never>?

    // Settings
    var shortcutRead: Task<Void, Never>?
    var shortcutNote = "" { didSet { needsDisplay = true } }
    var bindingHint: String? { didSet { needsDisplay = true } }
    var binding = false
    var flags = CGEventFlags()
    var key: UInt16?
    var clash: Clash? {
        didSet {
            if clash != oldValue { clashIcon = clash?.icon }
            needsDisplay = true
        }
    }
    private(set) var clashIcon: NSImage?
    /// The button whose menu is open.
    var openMenu: String?
    var color = Paint.selectedIndex
    var points = [CGPoint]()
    var custom: CustomTime?
    /// A shorter time that would delete these now. Nothing changes until someone answers.
    var asking: (hours: Int, clips: [Clip])?
    /// The last question, while it folds away.
    var asked: (hours: Int, clips: [Clip])?

    func announce(_ message: String) {
        NSAccessibility.post(
            element: self, notification: .announcementRequested,
            userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    // MARK: Input

    override func handleKey(_ event: NSEvent) -> Bool {
        if event.type == .keyDown, page == .storage, type(event) { return true }
        if event.type == .keyDown, detail != nil, let player, !player.isHidden {
            let seeking = [123, 124].contains(event.keyCode)
            if seeking || (event.keyCode == 49 && focused == nil) {
                player.keyDown(with: event)
                return true
            }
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
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(
            .init(rect: bounds, options: [.activeInKeyWindow, .mouseMoved, .mouseEnteredAndExited], owner: self))
    }
    override func mouseMoved(with event: NSEvent) { point(convert(event.locationInWindow, from: nil)) }
    override func mouseExited(with event: NSEvent) { point(nil) }
    private func point(_ p: CGPoint?) {
        pointer = p
        let next = p.flatMap { p in targets.lastIndex { !$0.keyboardOnly && $0.frame.contains(p) } }
        if next != under { needsDisplay = true }
        under = next
        if let p { draw(at: p) }
    }
    func over(_ r: CGRect) -> Bool { pointer.map(r.contains) ?? false }
    override func scrollWheel(with event: NSEvent) {
        guard page == .library, detail == nil else { return }
        focused = nil
        offset = min(limit, max(0, offset - event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 16)))
        needsDisplay = true
    }
    /// Only tiles on screen have targets, so bring the next one into view before moving to it.
    override func advance(backward: Bool) {
        if page == .library, detail == nil, let focused, targets.indices.contains(focused),
            let url = targets[focused].clip, let i = arranged.firstIndex(where: { $0.clip.url == url })
        {
            let step = backward ? -1 : 1
            let next = focused + step
            let leaving = !targets.indices.contains(next) || targets[next].clip != url
            if leaving, arranged.indices.contains(i + step) {
                let neighbour = arranged[i + step]
                reveal(neighbour)
                let own = targets.indices.filter { targets[$0].clip == neighbour.clip.url }
                if let target = backward ? own.last : own.first {
                    focus(target)
                    return
                }
            }
        }
        super.advance(backward: backward)
    }
    func reveal(_ tile: Tile) {
        let visible = bounds.height - Self.headerHeight
        guard tile.frame.minY < offset || tile.frame.maxY > offset + visible else { return }
        offset = min(limit, max(0, tile.frame.minY - 46))
        needsDisplay = true
        displayIfNeeded()
    }

    // MARK: State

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
        points = []
        asking = nil
        custom = CustomTime(owner.prefs.hours)
        checkShortcut()
    }
    func choosing(_ value: Bool) {
        let released = selecting && !value && !chosen.isEmpty
        selecting = value
        chosen = []
        reload()
        // Automatic deletion skipped whatever was selected.
        if released { owner.refresh() }
    }
    /// Escape goes back one step.
    func escape() {
        if binding {
            cancelBinding()
        } else if asking != nil {
            answer(nil)
        } else if detail != nil {
            close()
        } else if selecting {
            choosing(false)
        } else {
            focused = nil
            notice = ""
        }
    }
    func dismiss() {
        focused = nil
        notice = ""
        cancelBinding()
        endPlayer()
    }
    func present(_ text: String, _ action: String, holding: Set<URL> = [],
                 ended: @escaping () -> Void = {}, _ run: @escaping () -> Void) {
        let earlier = offer
        offer = Offer(text: text, action: action, held: holding, run: run, ended: ended)
        announce(text)
        needsDisplay = true
        earlier?.ended()
        if earlier?.held.isEmpty == false { owner.refresh() }
    }
    /// Recordings on screen in a way that automatic deletion must not interrupt.
    var inUse: Set<URL> { chosen.union(offer?.held ?? []).union(shown.map { [$0.url] } ?? []) }
    func closeOffer() {
        guard let closing = offer else { return }
        offer = nil
        needsDisplay = true
        closing.ended()
        if !closing.held.isEmpty { owner.refresh() }
    }

    // MARK: Drawing

    @objc private func tick(_ link: CADisplayLink) {
        let elapsed = min(0.1, link.targetTimestamp - ticked)
        ticked = link.targetTimestamp
        if let left = offer?.left, !over(barFrame) {
            offer?.left = left - elapsed
            if left <= elapsed { closeOffer() }
        }
        if glide.moving { needsDisplay = true } else { setNeedsDisplay(barFrame) }
    }
    private func keepMoving() {
        guard glide.moving || offer != nil, window != nil else {
            stopMotion()
            return
        }
        if link == nil {
            link = displayLink(target: self, selector: #selector(tick))
            link?.add(to: .main, forMode: .common)
            ticked = CACurrentMediaTime()
        }
        // The countdown alone does not need every frame.
        link?.preferredFrameRateRange = glide.moving ? .default : .init(minimum: 24, maximum: 30, preferred: 30)
    }
    func stopMotion() {
        link?.invalidate()
        link = nil
    }
    override func draw(_ dirtyRect: NSRect) {
        glide.frame(at: clock ?? CACurrentMediaTime(), still: clock == nil && !moves)
        targets = []
        // Smoothing thickens light text on a dark window.
        Canvas.context.setShouldSmoothFonts(false)
        Canvas.box(bounds, 0, Paint.window)
        if page == .library { recordings() } else { settings() }
        drawBar()
        ring()
        keepMoving()
    }
    private func drawBar() {
        if let offer { bar = (offer.text, offer.action) } else if !notice.isEmpty { bar = (notice, "") }
        let up = glide.value("bar", offer != nil || !notice.isEmpty ? 1 : 0, 0.34)
        guard up > 0 else { return }
        let style = TypeStyle(14, 570, -0.14), label = TypeStyle(13.5, 600, -0.13)
        let button = bar.action.isEmpty ? 0 : Canvas.width(bar.action, label) + 24
        let extra = button == 0 ? 30 : button + 36
        let text = min(ceil(Canvas.width(bar.text, style)), bounds.width - 32 - extra)
        let r = CGRect(
            x: ((bounds.width - text - extra) / 2).rounded(), y: bounds.height - 58 + 70 * (1 - up),
            width: text + extra, height: 42)
        barFrame = r
        Canvas.group {
            shade(20, 10, 0.5)
            Canvas.box(r, 9, Paint.label)
        }
        Canvas.line(bar.text, style, r.minX + 15, r.midY, Paint.window, width: text + 1)
        guard button > 0 else { return }
        let b = CGRect(x: r.maxX - 7 - button, y: r.minY + 7, width: button, height: 28)
        Canvas.box(b, 6, over(b) ? Paint.control : Paint.window)
        Canvas.text(bar.action, label, b.midX, b.midY)
        guard let offer else { return }
        hit(b, bar.action) { [unowned self] in
            let run = offer.run
            self.offer = nil
            run()
        }
        Canvas.group {
            NSBezierPath(roundedRect: r, xRadius: 9, yRadius: 9).addClip()
            Canvas.box(
                .init(x: r.minX, y: r.maxY - 3, width: r.width * offer.left / Offer.seconds, height: 3), 0,
                Paint.selection)
        }
    }
    /// A soft shadow under whatever is filled next. Quartz measures it in pixels, even on a scaled canvas.
    func shade(_ blur: Double, _ drop: Double, _ opacity: Double) {
        let scale = abs(Canvas.context.ctm.d)
        Canvas.context.setShadow(
            offset: .init(width: 0, height: -drop * scale), blur: blur * scale,
            color: Paint.hardware.withAlphaComponent(opacity).cgColor)
    }
}

// MARK: Controls

/// Places controls one after another along a line.
struct Shelf {
    var x: Double
    let y: Double
    var height = 28.0, gap = 8.0
    var leftward = false
    mutating func take(_ width: Double) -> CGRect {
        if leftward { x -= width }
        let r = CGRect(x: x, y: y, width: width, height: height)
        x += leftward ? -gap : width + gap
        return r
    }
}

extension Desk {
    enum Look { case plain, white, red }
    static let action = TypeStyle(13.5, 560, -0.135)

    func buttonWidth(_ title: String, icon: Canvas.AppIcon? = nil) -> Double {
        ceil(Canvas.width(title, Self.action)) + 22 + (icon == nil ? 0 : 21)
    }
    func button(
        _ title: String, _ r: CGRect, _ look: Look = .plain, icon: Canvas.AppIcon? = nil, enabled: Bool = true,
        spoken: String? = nil, clip: URL? = nil, _ action: @escaping () -> Void
    ) {
        let on = enabled && over(r)
        Canvas.group(enabled ? 1 : 0.4) {
            let fill = look == .white ? (on ? Paint.whiteHover : .white) : on ? Paint.controlHover : Paint.control
            Canvas.box(r, 6, fill)
            let ink = look == .white ? Paint.window : look == .red ? Paint.destructive : Paint.label
            var middle = r.midX
            if let icon {
                let width = title.isEmpty ? 0 : Canvas.width(title, Self.action) + 6
                let mark = CGRect(x: r.midX - (width + 15) / 2, y: r.midY - 7.5, width: 15, height: 15)
                Canvas.appIcon(icon, in: mark, color: icon == .kept ? Paint.lantern : ink)
                middle += 10.5
            }
            Canvas.text(title, Self.action, middle, r.midY, ink)
        }
        if enabled { hit(r, spoken ?? title, clip: clip, action) }
    }
    /// Buttons 8 apart, starting or ending at the shelf's edge.
    func button(
        _ title: String, on shelf: inout Shelf, _ look: Look = .plain, icon: Canvas.AppIcon? = nil,
        enabled: Bool = true, spoken: String? = nil, clip: URL? = nil, _ action: @escaping () -> Void
    ) {
        let r = shelf.take(title.isEmpty ? shelf.height : buttonWidth(title, icon: icon))
        button(title, r, look, icon: icon, enabled: enabled, spoken: spoken, clip: clip, action)
    }
    static let choice = TypeStyle(13.5, 540, -0.135)
    static func segmentWidth(_ names: [String]) -> Double {
        names.reduce(5) { $0 + ceil(Canvas.width($1, choice)) + 22 }
    }
    /// One choice of several. The filled part slides to the new choice.
    func segment(_ names: [String], _ active: Int, x: Double, y: Double, _ select: @escaping (Int) -> Void) {
        Canvas.box(.init(x: x, y: y, width: Self.segmentWidth(names), height: 32), 8, Paint.track)
        var left = x + 2.5
        let frames = names.map { name in
            let width = ceil(Canvas.width(name, Self.choice)) + 22
            defer { left += width }
            return CGRect(x: left, y: y + 2.5, width: width, height: 27)
        }
        let slot = glide.rect("segment." + names.joined(), frames[active].offsetBy(dx: -x, dy: -y), 0.26)
        Canvas.box(slot.offsetBy(dx: x, dy: y), 6, Paint.segment)
        for (i, name) in names.enumerated() {
            let on = i == active
            Canvas.text(
                name, Self.choice, frames[i].midX, frames[i].midY, on || over(frames[i]) ? .white : Paint.secondary)
            hit(frames[i], name + (on ? ", selected" : "")) { select(i) }
        }
    }
    func toggle(_ title: String, _ on: Bool, right: Double, middle: Double, _ action: @escaping () -> Void) {
        let r = CGRect(x: right - 38, y: middle - 11.5, width: 38, height: 23)
        Canvas.toggle(glide.value("toggle." + title, on ? 1 : 0, 0.22), r)
        hit(r, title + (on ? ", on" : ", off"), action)
    }
}
