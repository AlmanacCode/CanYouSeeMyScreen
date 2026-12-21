import AppKit

public enum Layout {
    public static let pad = CGRect(x: 165.6, y: 226.4, width: 468.8, height: 159.4)
    public static let lasso = CGRect(x: 142.2, y: 337.3, width: 121.9, height: 73.1)
    public static let site = CGRect(x: 118.7, y: 130.3, width: 562.6, height: 296.9)
    public static let movie = CGRect(x: 216.4, y: 93.8, width: 367.3, height: 229.5)
    public static let seek = CGRect(x: 284, y: 323.3, width: 250, height: 37)
    public static let chatBox = CGRect(x: 206.1, y: 384.9, width: 387.8, height: 72.8)
    public static let center = 400.0
    public static let welcome = TypeStyle(46.9, 640, -1.69), lede = TypeStyle(18),
        end = TypeStyle(42.2, 670, -1.18), recall = TypeStyle(17.3, 500)
    public static let tryTitle = TypeStyle(29.1, 670, -0.8), lessonBody = TypeStyle(17.5),
        drawTitle = TypeStyle(30, 670, -0.84), drawCue = TypeStyle(18.44),
        review = TypeStyle(29.7, 670, -0.83)
    public static let label = TypeStyle(14.7, 620), message = TypeStyle(15.63),
        path = TypeStyle(13.6, 400, 0.07), time = TypeStyle(12.5)
    public static let duration = 0.15, swap = 0.16, keys = 0.13, cue = 0.19, arrive = 0.35,
        grow = 0.44, next = 0.48, blink = 1.1, word = 0.28
    public static let agents = [
        "Codex", "Claude Code", "Cursor", "Gemini CLI", "GitHub Copilot", "OpenCode", "Amp",
        "Windsurf",
    ]
    public static func agent(_ i: Int) -> CGRect {
        .init(
            x: i % 2 == 0 ? 165.6 : 403.3, y: 167.1 + Double(i / 2) * 55.7, width: 231.1,
            height: 49.1)
    }
    public static let wispr = CGRect(x: 204.6, y: 189.8, width: 390.7, height: 79.6),
        apple = CGRect(x: 204.6, y: 277.3, width: 390.7, height: 61.9)
    public static let example =
        "Make this button bigger.\nHere's my screen recording:\n~/Movies/CanYouSeeMyScreen/2026-12-20-0941/"
    public static func curve(_ t: Double, growing: Bool = false) -> Double {
        growing ? timing(t, 0.2, 0.82, 0.28, 1.12) : timing(t, 0.18, 0.8, 0.23, 1)
    }
    public static func ease(_ t: Double) -> Double { timing(t, 0.25, 0.1, 0.25, 1) }
    static func timing(_ t: Double, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double)
        -> Double
    {
        if t <= 0 || t >= 1 { return min(1, max(t, 0)) }
        func cubic(_ u: Double, _ a: Double, _ b: Double) -> Double {
            let v = 1 - u
            return 3 * u * v * (v * a + u * b) + u * u * u
        }
        var lo = 0.0
        var hi = 1.0
        for _ in 0..<16 {
            let u = (lo + hi) / 2
            if cubic(u, x1, x2) < t { lo = u } else { hi = u }
        }
        return cubic((lo + hi) / 2, y1, y2)
    }
}
extension Paint {
    public static let instruction = rgb(0xc6c6cd), words = rgb(0xcdd9e9), path = rgb(0xc0cce2),
        composer = rgb(0x2a2a2e), subscribe = rgb(0x14744c)
}
extension Canvas {
    public static func celebration(_ t: Double) {
        guard t < Layout.lamp else { return }
        func smooth(_ time: Double) -> Double {
            let u = min(1, max(0, time))
            return u * u * (3 - 2 * u)
        }
        func sparkle(_ x: Double, _ y: Double, _ r: Double) {
            guard r > 0 else { return }
            group {
                context.translateBy(x: x * 0.5, y: y * 0.484)
                let path = NSBezierPath()
                for i in 0..<8 {
                    let a = Double(i) * Double.pi / 4
                    let arm = r * (i % 2 == 0 ? 0.5 : 0.1)
                    let point = CGPoint(x: arm * cos(a), y: arm * sin(a) * 0.77)
                    if i == 0 { path.move(to: point) } else { path.line(to: point) }
                }
                let light = Paint.rgb(0xfffbd9)
                context.setShadow(offset: .zero, blur: r, color: light.cgColor)
                light.setFill()
                path.fill()
            }
        }
        sparkle(209, 420, 38 * smooth(t / 0.36) * (1 - smooth((t - 0.36) / 0.69)))
        for (x, y, size, delay) in [
            (1355.0, 678.0, 18.0, 0.36), (1403, 710, 12, 0.48), (1311, 733, 23, 0.58),
            (1362, 761, 15, 0.72), (1258, 784, 12, 0.89), (1315, 810, 20, 1.02),
            (1228, 850, 13, 1.17),
        ] where t >= delay && t <= delay + 0.68 {
            sparkle(x, y, size * pow(sin(.pi * (t - delay) / 0.68), 2))
        }
    }
    public static func lights() {
        for i in 0..<3 {
            box(
                .init(x: 15.6 + 18.75 * CGFloat(i), y: 17.2, width: 11.25, height: 11.25), 6,
                .white.withAlphaComponent(0.3))
        }
    }
    public static func card(_ r: CGRect) {
        group {
            context.setShadow(
                offset: .init(width: 0, height: -12), blur: 40, color: Paint.panelShadow.cgColor)
            box(r, 15.6, Paint.guide, Paint.action)
        }
    }
    public static func trace(_ strokes: [[CGPoint]], paint: Paint) {
        group {
            context.clip(to: Layout.pad)
            let line = NSBezierPath()
            line.lineWidth = 5.35
            line.lineCapStyle = .round
            line.lineJoinStyle = .round
            for stroke in strokes {
                for (i, p) in stroke.enumerated() {
                    let q = CGPoint(
                        x: Layout.pad.minX + p.x * Layout.pad.width,
                        y: Layout.pad.minY + p.y * Layout.pad.height)
                    if i == 0 { line.move(to: q) } else { line.line(to: q) }
                }
            }
            paint.stroke.setStroke()
            line.stroke()
        }
    }
    public static func ring(_ sectors: Set<Int>, paint: Paint, time: Double, reduced: Bool) {
        let r = Layout.lasso
        func point(_ i: Double) -> CGPoint {
            let a = i * Double.pi / 12
            return .init(x: r.midX + cos(a) * r.width * 0.45, y: r.midY + sin(a) * r.height * 0.417)
        }
        for i in 0..<24 {
            let path = NSBezierPath()
            path.lineCapStyle = .round
            path.move(to: point(Double(i)))
            path.line(to: point(Double(i) + 0.72))
            path.lineWidth = sectors.contains(i) ? 3.6 : 2.2
            paint.drawing.withAlphaComponent(sectors.contains(i) ? 1 : 0.66).setStroke()
            path.stroke()
        }
        if sectors.isEmpty && !reduced {
            let p = point(time * 10)
            box(.init(x: p.x - 4, y: p.y - 4, width: 8, height: 8), 4, paint.drawing)
        }
    }
}

extension Canvas {
    public static func speech(_ title: String, _ style: TypeStyle, _ y: CGFloat, _ time: Double) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: Coast.font(style.size, style.weight), .kern: style.tracking,
        ]
        let pieces = title.split(separator: " ")
        let prefix = pieces.prefix(1 + Int(time / Layout.word)).joined(separator: " ")
        let end =
            400 - (title as NSString).size(withAttributes: attrs).width / 2
            + (prefix as NSString).size(withAttributes: attrs).width
        text(title, style, 400, y, Paint.words)
        group {
            context.clip(to: .init(x: 0, y: 0, width: end, height: bounds.height))
            text(title, style, 400, y)
        }
    }
    public static func site(_ p: Double, _ growth: Double) {
        group {
            let scale = 1 - 0.26 * p
            let y = Layout.site.minY - 13.5 * p
            group {
                context.setShadow(
                    offset: .init(width: 0, height: -20 * scale), blur: 40 * scale,
                    color: Paint.panelShadow.cgColor)
                let rect = CGRect(
                    x: 400 - Layout.site.width * scale / 2, y: y, width: Layout.site.width * scale,
                    height: Layout.site.height * scale)
                image(
                    p == 1 ? "juniperSmall" : "juniperHold0",
                    p == 1 || p == 0 ? rect.integral : rect)
            }
            context.translateBy(x: 400, y: y)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -400, y: -Layout.site.minY)
            let w = 72.4 + 70.3 * growth
            let h = 25.3 + 24.8 * growth
            let x = 203.1 + 24.05 * growth
            box(
                .init(x: x - w / 2, y: 373.85 - h / 2, width: w, height: h), h * 0.155,
                Paint.subscribe)
            text("Subscribe", .init(10.63 + 10.31 * growth, 650), x, 373.85)
        }
    }
    public static func transport(_ r: CGRect, paused: Bool, position: Double, duration: Double) {
        func clock(_ t: Double) -> String { String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) }
        box(.init(x: 225, y: r.midY - 11.75, width: 23.5, height: 23.5), Coast.corner, .white)
        Coast.symbol(paused ? "play.fill" : "pause.fill", color: Paint.guide).draw(
            in: .init(x: 230, y: r.midY - 7, width: 14, height: 14))
        text(clock(position * duration), Layout.time, 261, r.midY)
        text(clock(duration), Layout.time, 560, r.midY)
        for i in 0..<66 {
            let u = Double(i)
            let h = 23 * (0.15 + 0.85 * abs(sin(u * 1.73 + 0.4) * sin(u * 0.25 + 0.5)))
            box(
                .init(x: r.minX + r.width * u / 66, y: r.midY - h / 2, width: 2.4, height: h), 1.2,
                u / 66 < position ? Paint().drawing : Paint.rgb(0x688093))
        }
    }
}

extension Layout {
    public static let notice = CGRect(x: 80, y: 449, width: 640, height: 32)
    public static let actionWidth = 126.6, actionHeight = 45.3, permissionWidth = 212.0,
        micWidth = 181.0
    public static let skill = CGRect(x: 510, y: 124, width: 120, height: 27)
    public static let tryCard = CGRect(x: 142.1, y: 82, width: 515.7, height: 313.8)
    public static let drawCard = CGRect(x: 134.3, y: 84.1, width: 531.3, height: 322)
    public static let deckY = 112.4, lessonDeckY = 227.7, keyboardInset = 1.3
    public static let key = 47.5, handsKey = 53.0, recallKey = 78.7
    public static let command = CGRect(x: 329.7, y: 60.9, width: 63, height: key)
    public static let v = CGRect(x: 397.2, y: 60.9, width: key, height: key)
    public static let enter = CGRect(x: 345.7, y: 60.9, width: 88.8, height: key)
    public static let space = CGRect(x: 431.7, y: 242.1, width: 171.2, height: handsKey)
    public static let keyTarget = CGRect(x: 270, y: 55, width: 260, height: 60)
    public static let chatLogo = CGRect(x: 206.1, y: 356.9, width: 21.7, height: 21.7)
    public static let chatRadius = 12.5, emptyHeight = 34.1, chatLine = 19.38
    public static let reviewLine = TypeStyle(17.7, 550, -0.4)
    public static let reviewInset = 15.0, reviewButtonHeight = 41.4
    public static let lamp = 1.9, skySettle = 0.95, guideDelay = 0.12, guideFade = 0.37,
        cueLift = 9.0, chatLift = 130.0
    public static func player(drawing: Bool) -> CGRect {
        .init(x: 210.9, y: drawing ? 103.3 : 88.3, width: 378.2, height: drawing ? 277.5 : 312.6)
    }
    public static func composer(empty: Bool, reply: Bool) -> CGRect {
        .init(x: 191.8, y: 346.5, width: 416.3, height: empty ? 82.8 : reply ? 71.7 : 121.5)
    }
    public static func caret(empty: Bool) -> CGRect {
        .init(x: empty ? 216 : 553, y: empty ? 393 : 431, width: 1.5, height: 18)
    }
}
