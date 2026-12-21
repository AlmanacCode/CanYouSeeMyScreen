import AppKit

extension Canvas {
    public static func key(
        _ name: String, in r: CGRect, state: Paint.Key = .resting, paint: Paint = Paint(),
        light: CGFloat = 1
    ) {
        let u = r.height / 3.2
        let style = paint.keyStyle(state)
        let fill =
            state == .held ? Paint.hot.blended(withFraction: light, of: style.fill)! : style.fill
        box(r, u * 0.34, fill, style.border, u * 0.075)
        guard let path = keyArt[name] else {
            text(name, .init(u * (name == "space" ? 0.74 : 0.92), 550), r.midX, r.midY, style.text)
            return
        }
        let fn = name == "fn"
        let size = u * (fn ? 0.95 : 0.79)
        group {
            let c = context
            c.translateBy(
                x: fn ? r.minX + 0.45 * size : r.maxX - 1.44 * size,
                y: fn ? r.maxY - 1.4 * size : r.minY + 0.4 * size)
            c.scaleBy(x: size / 16, y: size / 16)
            c.setLineWidth(fn ? 1.3 : 1.6)
            c.setLineCap(fn ? .butt : .round)
            c.setLineJoin(.round)
            c.setStrokeColor(style.text.cgColor)
            c.addPath(path)
            c.strokePath()
        }
        text(
            name, .init(u * (fn ? 0.79 : 0.65), 550), fn ? r.maxX - 0.69 * u : r.midX,
            fn ? r.minY + 0.72 * u : r.maxY - 0.71 * u, style.text)
    }
    public static func chord(
        _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, state: Paint.Key = .resting,
        paint: Paint = Paint(), light: CGFloat = 1
    ) {
        for (i, name) in ["fn", "control"].enumerated() {
            key(
                name, in: .init(x: x + Double(i) * size * 1.094, y: y, width: size, height: size),
                state: state, paint: paint, light: light)
        }
    }
    public static func keyboard(y: CGFloat, held: Bool, paint: Paint, light: CGFloat) {
        image("tryHold0", .init(x: 182, y: y, width: 436, height: 157))
        chord(194.5, y + 78.1, 67, state: held ? .held : .hot, paint: paint, light: light)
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
            "fn": globe,
            "control": lines([(3, 11), (8, 6), (13, 11)]),
            "option": option,
            "shift": lines(
                [(8, 1), (15, 8), (11, 8), (11, 14), (5, 14), (5, 8), (1, 8)], closed: true),
            "command": command,
        ]
    }()
}
