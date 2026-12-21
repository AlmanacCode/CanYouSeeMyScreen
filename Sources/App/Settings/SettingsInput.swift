import AppKit
import Coast
import Shortcut

extension Desk {
    func cancelBinding() {
        guard binding else { return }
        binding = false
        bindingHint = nil
        flags = []
        key = nil
        owner.coordinator.shortcut.resume()
        needsDisplay = true
    }
    func capture(_ event: NSEvent) {
        if event.keyCode == 53 {
            cancelBinding()
            return
        }
        // The key that opened the recorder or moved focus to Cancel can still be up next.
        if event.type == .keyUp && key == nil { return }
        let current = CGEventFlags(rawValue: UInt64(event.modifierFlags.rawValue)).intersection(Shortcut.modifiers)
        if event.type == .keyUp || (event.type == .flagsChanged && !flags.isSubset(of: current)) {
            guard let next = Shortcut(flags: flags, key: key),
                flags.rawValue.nonzeroBitCount + (key == nil ? 0 : 1) <= 3
            else {
                bindingHint = "Hold two keys like Control and Option. You can add a letter or number."
                NSAccessibility.post(
                    element: self, notification: .announcementRequested,
                    userInfo: [.announcement: bindingHint!, .priority: NSAccessibilityPriorityLevel.high.rawValue])
                flags = []
                key = nil
                return
            }
            cancelBinding()
            owner.replaceShortcut(next, start: true)
            return
        }
        if !current.isEmpty { bindingHint = nil }
        flags = current
        if event.type == .keyDown {
            key = event.keyCode
            owner.prefs.letter = event.charactersIgnoringModifiers?.uppercased() ?? ""
        }
        needsDisplay = true
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(
            NSTrackingArea(
                rect: .init(x: 255, y: 251, width: 578, height: 176), options: [.activeInKeyWindow, .mouseMoved],
                owner: self))
    }
    override func mouseMoved(with event: NSEvent) {
        guard page == .drawing else { return }
        let p = convert(event.locationInWindow, from: nil)
        guard CGRect(x: 255, y: 251, width: 578, height: 176).contains(p) else { return }
        if progress == 1 { points = [] }
        points.append(p)
        if points.count > 160 { points.removeFirst() }
        animate(0.8)
    }
    func drawing() {
        let ink = Paint.choices[color]
        Canvas.label("Line color", 255, 112, 14.88, 590)
        Canvas.label(
            ink.0, 833 - (ink.0 as NSString).size(withAttributes: [.font: Coast.font(14.88, 470)]).width, 112,
            14.88, 470, Paint.instruction)
        for (i, value) in Paint.choices.enumerated() {
            let r = CGRect(x: 255.3 + 73.65 * Double(i), y: 133, width: 62.5, height: 62.5)
            if i == color { Canvas.box(r.insetBy(dx: -3, dy: -3), 10, .clear, .white, 1.5) }
            Canvas.box(r, 7.7, value.1)
            if i == color {
                Canvas.icon(
                    "checkmark", .init(x: r.midX - 11, y: r.midY - 11, width: 22, height: 22), Paint.heldText)
            }
            hit(r, value.0 + (color == i ? ", selected" : "")) { [unowned self] in
                color = i
                owner.prefs.ink = i
                owner.coordinator.indicator.repaint()
                points = []
                animate(1.45)
            }
        }
        Canvas.label("Try it here", 255, 231, 14.88, 590)
        let pad = CGRect(x: 255, y: 251, width: 578, height: 176)
        Canvas.box(pad, 10, Paint.grid, Paint.divider)
        Canvas.group {
            NSBezierPath(rect: pad).addClip()
            for i in 0..<36 {
                for j in 0..<11 {
                    Canvas.box(
                        .init(x: 262 + Double(i) * 16, y: 258 + Double(j) * 16, width: 1.5, height: 1.5), 0.8,
                        Paint.metadata.withAlphaComponent(0.16))
                }
            }
            let c = Canvas.context
            c.setStrokeColor(ink.1.cgColor)
            c.setLineCap(.round)
            c.setLineJoin(.round)
            c.setLineWidth(5)
            if points.isEmpty {
                let t = duration == 1.45 ? progress : 1
                c.translateBy(x: 265, y: 251)
                c.scaleBy(x: 1.467, y: 1.467)
                c.setLineWidth(4)
                c.setLineDash(phase: 590 * (1 - min(1, t / 0.53)), lengths: [590, 590])
                c.setAlpha(
                    t < 0.53
                        ? 0.3 + 0.7 * t / 0.53
                        : t < 0.87 ? 1 - 0.84 * (t - 0.53) / 0.34 : 0.16 + 0.84 * (t - 0.87) / 0.13)
                c.move(to: .init(x: 48, y: 77))
                for v: [Double] in [
                    [86, 27, 145, 18, 137, 54], [129, 90, 83, 99, 90, 78], [97, 57, 211, 16, 200, 51],
                    [189, 86, 128, 112, 164, 77], [200, 42, 241, 43, 254, 60], [267, 77, 288, 78, 329, 48],
                ] {
                    c.addCurve(
                        to: .init(x: v[4], y: v[5]), control1: .init(x: v[0], y: v[1]),
                        control2: .init(x: v[2], y: v[3]))
                }
            } else {
                c.setAlpha(1 - progress)
                c.addLines(between: points)
            }
            c.strokePath()
        }
        small("Move your pointer over the grid. The line fades on its own.", 446)
    }
}
