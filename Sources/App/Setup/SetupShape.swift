import AppKit
import Coast

/// The setup window as it becomes the guidance card beside System Settings, and back.
///
/// It is one shape on one clock. The page's words leave, the shape travels, the card's words
/// arrive, and the way back is the same in reverse. Either direction can start at any moment,
/// from wherever the shape is, without a jump and without both sets of words showing.
struct SetupShape {
    typealias Edges = SIMD4<Double>
    private(set) var home: CGRect
    /// The card's place. Kept on the way home until the card's words have gone.
    private(set) var seat: CGRect?
    private(set) var out = false
    private(set) var pageInk = 1.0
    private(set) var cardInk = 0.0
    private var edges: Edges
    private var speed = Edges.zero
    private var last = 0.0

    init(_ home: CGRect) {
        self.home = home
        edges = Self.edges(home)
    }

    /// Whole points, so the window and its contents always land on the same pixels.
    var frame: CGRect {
        let e = edges.rounded(.toNearestOrAwayFromZero)
        return CGRect(x: e.x, y: e.y, width: e.z - e.x, height: e.w - e.y)
    }
    var atHome: Bool { !out && settled }
    var settled: Bool {
        edges == Self.edges(goal) && pageInk == (out ? 0 : 1) && cardInk == (out ? 1 : 0)
    }
    /// Words stay with the place they belong to until they have gone.
    private var goal: CGRect {
        guard let seat, pageInk == 0 else { return home }
        return out || cardInk > 0 ? seat : home
    }

    /// Shrinks to the card, or moves it there. `window` is where the person last left setup.
    mutating func sit(at place: CGRect, from window: CGRect, now: Double) {
        if settled { last = now }
        if atHome {
            home = window
            edges = Self.edges(window)
        }
        seat = place
        out = true
    }

    /// Grows back where setup was, or in the middle of the display the card is on.
    mutating func goHome(areas: [CGRect], now: Double) {
        guard out else { return }
        if settled { last = now }
        out = false
        if pageInk == 0, let area = areas.first,
            !area.contains(CGPoint(x: home.midX, y: home.midY))
        {
            home.origin = CGPoint(
                x: round(area.midX - home.width / 2), y: round(area.midY - home.height / 2))
        }
    }

    mutating func step(to now: Double, reduced: Bool) {
        var time = min(max(0, now - last), 2)
        last = now
        if reduced {
            pageInk = out ? 0 : 1
            cardInk = out ? 1 : 0
            edges = Self.edges(goal)
            speed = .zero
            return
        }
        while time > 0 {
            advance(min(time, 1 / 240))
            time -= 1 / 240
        }
    }

    private mutating func advance(_ time: Double) {
        // Critically damped: it eases away, never swings past, and can turn round midway.
        let target = Self.edges(goal)
        let pull = 5.4 / HandoffTiming.travel  // Within 3% of the target after `travel`.
        let offset = edges - target
        let lead = speed + pull * offset
        let decay = exp(-pull * time)
        edges = target + (offset + lead * time) * decay
        speed = (speed - pull * lead * time) * decay
        let gap = Self.largest(edges - target)
        if gap < 0.25 && Self.largest(speed) < 8 {
            edges = target
            speed = .zero
        }
        let ink = time / HandoffTiming.fade
        let there = gap < HandoffTiming.near
        if out {
            if pageInk > 0 {
                pageInk = max(0, pageInk - ink)
            } else if there {
                cardInk = min(1, cardInk + ink)
            }
        } else if cardInk > 0 {
            cardInk = max(0, cardInk - ink)
        } else if there {
            pageInk = min(1, pageInk + ink)
        }
    }

    private static func edges(_ r: CGRect) -> Edges { Edges(r.minX, r.minY, r.maxX, r.maxY) }
    private static func largest(_ e: Edges) -> Double {
        max(abs(e.x), abs(e.y), abs(e.z), abs(e.w))
    }

    /// The part of the page's picture a shape of this size shows, from the top left. It depends
    /// on the size alone, so the picture never slips inside the shape.
    static func crop(_ size: CGSize, of page: CGSize) -> CGPoint {
        CGPoint(
            x: round(0.66 * max(0, page.width - size.width)),
            y: round(0.564 * max(0, page.height - size.height)))
    }
}

extension SetupController {
    static let reopenCue = "Choose “Quit & Reopen”"
    static let laterCue = "If you chose Later, close System Settings to continue."

    /// Keeps the card beside System Settings, wherever the person puts it.
    func follow(
        _ page: String, _ message: String, _ detail: (_ progress: String, _ found: Bool) -> String
    ) {
        guard let guide, handoff.away else { return }
        let now = clock()
        guard let settings = handoff.settings else {
            guide.hide()
            // Settings can blink out for a moment while it opens or changes page.
            if !handoff.prompt && now - settingsSeen >= HandoffTiming.gone {
                shape.goHome(areas: handoff.desk.areas(near: flight.window.frame), now: now)
            }
            return
        }
        settingsSeen = now
        if guide.frame != settings { settingsMoved = now }
        guide.look(on: page, in: settings, desk: handoff.desk,
            ring: !handoff.prompt && handoff.front != .other)
        if card.message != message && shape.settled && shape.out { card.emphasize() }
        card.message = message
        card.detail = detail(stage.section, guide.row != nil)
        guard !handoff.prompt else { return }
        let areas = handoff.desk.areas(near: settings)
        if let place = PermissionGuide.place(settings, areas, guide.row) {
            shape.sit(at: place, from: flight.window.frame, now: now)
            handoff.card = flight.window.frame
            // macOS moves windows itself when a display goes away.
            if shape.settled && flight.window.frame != shape.frame { dressed = false }
        } else {
            // No free space. Stay under Settings rather than cover it.
            handoff.card = nil
        }
    }

    /// Ends the trip to System Settings and brings the window back in front.
    func comeBack() {
        stopGuide()
        handoff.finish()
        shape.goHome(areas: handoff.desk.areas(near: flight.window.frame), now: clock())
        reshape()
    }

    /// One step of the shape. The display's own clock calls this, and so does the permission
    /// check, so the shape still arrives if the display is unplugged on the way.
    @objc func reshape() {
        guard !dressed || !shape.settled else { return }
        let arriving = shape.cardInk < 1
        shape.step(to: clock(), reduced: view.reduced)
        wear()
        if handoff.card != nil { handoff.card = flight.window.frame }
        dressed = shape.settled
        if arriving && shape.cardInk == 1 { card.emphasize() }
        if dressed {
            stopShape()
        } else if shapeClock == nil, let screen = flight.window.screen ?? .main {
            // Not the view's own clock: that one stops while Settings covers the window.
            let link = screen.displayLink(target: self, selector: #selector(reshape))
            let rate = Float(screen.maximumFramesPerSecond)
            link.preferredFrameRateRange = .init(minimum: rate, maximum: rate, preferred: rate)
            link.add(to: .main, forMode: .common)
            shapeClock = link
        }
    }
    func stopShape() {
        shapeClock?.invalidate()
        shapeClock = nil
    }

    private func wear() {
        guard let content = flight.window.contentView, let layer = content.layer else { return }
        let frame = shape.frame
        let home = shape.atHome
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if flight.window.frame != frame { flight.window.setFrame(frame, display: false) }
        let crop = SetupShape.crop(frame.size, of: flight.card.frame.size)
        flight.card.setFrameOrigin(
            CGPoint(x: -crop.x, y: frame.height + crop.y - flight.card.frame.height))
        // At home the window is exactly as the closing flight expects it.
        layer.masksToBounds = !home
        layer.cornerRadius = home ? 0 : Coast.unit
        layer.borderWidth = home ? 0 : 1
        layer.borderColor = Paint.keyBorder.withAlphaComponent(0.2 * shape.cardInk).cgColor
        if view.alphaValue == 0 && shape.pageInk > 0 { view.needsDisplay = true }
        view.alphaValue = shape.pageInk
        view.wordless = shape.pageInk == 0
        view.setAccessibilityHidden(shape.pageInk == 0)
        card.setAccessibilityHidden(shape.cardInk == 0)
        guard shape.pageInk == 0, let seat = shape.seat else {
            card.removeFromSuperview()
            shade.removeFromSuperlayer()
            return
        }
        // Present for the whole trip, so no click reaches a page that cannot be seen.
        if card.superview == nil {
            shade.backgroundColor = PermissionCard.shade.cgColor
            layer.addSublayer(shade)
            content.addSubview(card)
        }
        shade.frame = layer.bounds
        shade.opacity = Float(shape.cardInk)
        card.frame = CGRect(
            x: round((frame.width - seat.width) / 2), y: round((frame.height - seat.height) / 2),
            width: seat.width, height: seat.height)
        card.alphaValue = shape.cardInk
    }
}
