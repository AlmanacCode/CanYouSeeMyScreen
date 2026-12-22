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
                let hint = "Hold two keys, like control and option. You can add a letter or number."
                bindingHint = hint
                announce(hint)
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
    private var pad: CGRect { .init(x: Self.left, y: 221, width: Self.right - Self.left, height: 250) }
    /// Moving over the pad draws, as holding the shortcut does.
    func draw(at p: CGPoint) {
        guard page == .drawing, pad.contains(p) else { return }
        if glide.value("trail", 1) == 1 { points = [] }
        points.append(p)
        if points.count > 160 { points.removeFirst() }
        glide.place("trail", at: 0)
        needsDisplay = true
    }
    func drawing() {
        let ink = Paint.choices[color]
        var y = section("Line color", 82, value: ink.0)
        let side = (Self.right - Self.left - 63) / 8
        for (i, value) in Paint.choices.enumerated() {
            let r = CGRect(x: Self.left + (side + 9) * Double(i), y: y, width: side, height: side)
            if i == color { Canvas.box(r.insetBy(dx: -4.5, dy: -4.5), 11.5, .clear, .white, 2) }
            Canvas.box(r, 7, value.1)
            if i == color {
                Canvas.appIcon(
                    .tick, in: .init(x: r.midX - 10, y: r.midY - 10, width: 20, height: 20), color: Paint.heldText)
            }
            hit(r, value.0 + (color == i ? ", selected" : "")) { [unowned self] in
                color = i
                owner.prefs.ink = i
                owner.coordinator.indicator.repaint()
                points = []
                glide.place("ink", at: 0)
            }
        }
        y = section("Try it here", y + side + 18)
        Canvas.box(pad, 10, Paint.grid, Paint.divider)
        let sample = glide.value("ink", 1, 1.45, linear: true), faded = glide.value("trail", 1, 0.8, linear: true)
        Canvas.group {
            NSBezierPath(roundedRect: pad, xRadius: 10, yRadius: 10).addClip()
            Canvas.drawingGrid(in: pad)
            let c = Canvas.context
            c.setStrokeColor(ink.1.cgColor)
            c.setLineCap(.round)
            c.setLineJoin(.round)
            if points.isEmpty { sampleLine(c, sample) } else {
                c.setLineWidth(5)
                c.setAlpha(1 - faded)
                c.addLines(between: points)
            }
            c.strokePath()
        }
        small("Move your pointer over the grid. The line fades on its own.", pad.maxY + 18)
    }
    /// The line draws itself, fades and comes back when a color is chosen.
    private func sampleLine(_ c: CGContext, _ t: Double) {
        c.translateBy(x: pad.midX - 235.6, y: pad.midY - 77.5)
        c.scaleBy(x: 1.25, y: 1.25)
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
                to: .init(x: v[4], y: v[5]), control1: .init(x: v[0], y: v[1]), control2: .init(x: v[2], y: v[3]))
        }
    }
}
