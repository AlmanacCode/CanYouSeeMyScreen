import AppKit

extension Canvas {
    public static func key(
        _ name: String, in r: CGRect, state: Paint.Key = .resting, paint: Paint = Paint()
    ) {
        let u = r.height / 3.2
        let style = paint.keyStyle(state)
        box(r, u * 0.34, style.fill, style.border, u * 0.075)
        guard let path = keyArt[name] else {
            text(name, .init(u * (name == "space" ? 0.74 : 0.92), 550), r.midX, r.midY, style.text)
            return
        }
        // MacBook's globe key reverses the usual symbol and label positions.
        if name == "function" {
            let size = u * 0.95
            art(path, in: .init(x: r.minX + 0.45 * size, y: r.maxY - 1.4 * size, width: size, height: size),
                style.text, 1.3)
            text("fn", .init(u * 0.79, 550), r.maxX - 0.69 * u, r.minY + 0.72 * u, style.text)
            return
        }
        let size = u * 0.79
        art(path, in: .init(x: r.maxX - 1.44 * size, y: r.minY + 0.4 * size, width: size, height: size),
            style.text, 1.6)
        text(name, .init(u * 0.65, 550), r.midX, r.maxY - 0.71 * u, style.text)
    }
    /// A small key that shows only its sign or letter, for use inside a line of text.
    public static func cap(_ name: String, in r: CGRect, color: NSColor, fill: NSColor) {
        box(r, r.height * 0.27, fill, color.withAlphaComponent(0.34), 0.75)
        if let path = keyArt[name] {
            let size = r.height * 0.56
            art(path, in: .init(x: r.midX - size / 2, y: r.midY - size / 2, width: size, height: size), color, 1.9)
        } else {
            text(name, .init(r.height * 0.6, 640), r.midX, r.midY, color)
        }
    }
    private static func art(_ path: CGPath, in r: CGRect, _ color: NSColor, _ width: CGFloat) {
        group {
            let c = context
            c.translateBy(x: r.minX, y: r.minY)
            c.scaleBy(x: r.width / 16, y: r.height / 16)
            c.setLineWidth(width)
            c.setLineCap(.round)
            c.setLineJoin(.round)
            c.setStrokeColor(color.cgColor)
            c.addPath(path)
            c.strokePath()
        }
    }
    public static func chord(
        _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, state: Paint.Key = .resting,
        paint: Paint = Paint(), keys: CGEventFlags = [], highlight: CGEventFlags = [.maskSecondaryFn, .maskControl]
    ) {
        for (i, name) in ["function", "control"].enumerated() {
            let flag: CGEventFlags = i == 0 ? .maskSecondaryFn : .maskControl
            key(
                name, in: .init(x: x + Double(i) * size * 1.094, y: y, width: size, height: size),
                state: keys.contains(flag) ? .held : highlight.contains(flag) ? state : .deck,
                paint: paint)
        }
    }
    public static func keyboard(
        y: CGFloat, keys: CGEventFlags, paint: Paint, space: Paint.Key? = nil,
        highlight: CGEventFlags = [.maskSecondaryFn, .maskControl]
    ) {
        image("tryHold0", .init(x: 182, y: y, width: 436, height: 157))
        chord(194.5, y + 78.1, 67, state: .hot, paint: paint, keys: keys, highlight: highlight)
        if let space {
            // The keyboard picture ends partway along the space bar.
            key("space", in: .init(x: 504, y: y + 78.1, width: 112, height: 67), state: space, paint: paint)
        }
    }
}

// Round 8 keyArt and GLOBE. Coordinates use the SVG's top-left 16-point viewBox.
extension Canvas {
    private static let keyArt: [String: CGPath] = {
        func lines(_ points: [(CGFloat, CGFloat)], closed: Bool = false) -> CGMutablePath {
            let path = CGMutablePath()
            path.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
            if closed { path.closeSubpath() }
            return path
        }
        let globe = CGMutablePath()
        globe.addEllipse(in: CGRect(x: 1.8, y: 1.8, width: 12.4, height: 12.4))
        globe.addEllipse(in: CGRect(x: 5.3, y: 1.8, width: 5.4, height: 12.4))
        for (y, inset) in [(8.0, 1.8), (4.7, 2.9), (11.3, 2.9)] {
            globe.addPath(lines([(inset, y), (16 - inset, y)]))
        }
        let option = lines([(1, 3), (5, 3), (11, 13), (15, 13)])
        option.addPath(lines([(9, 3), (15, 3)]))
        let command = lines([(5.6, 5.6), (3.5, 5.6)])
        // The four loops are three-quarter circles, joined by straight stems.
        for (x, y, quarter) in [
            (3.5, 3.5, 1.0), (3.5, 12.5, 0.0), (12.5, 12.5, -1.0), (12.5, 3.5, 2.0),
        ] {
            command.addArc(
                center: CGPoint(x: x, y: y), radius: 2.1, startAngle: quarter * .pi / 2,
                endAngle: (quarter + 3) * .pi / 2, clockwise: false)
        }
        command.closeSubpath()
        return [
            "function": globe,
            "control": lines([(3, 11), (8, 6), (13, 11)]),
            "option": option,
            "shift": lines(
                [(8, 1), (15, 8), (11, 8), (11, 14), (5, 14), (5, 8), (1, 8)], closed: true),
            "command": command,
        ]
    }()
}
