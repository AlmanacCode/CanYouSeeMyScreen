import AppKit

public struct TypeStyle: Sendable {
    public let size: CGFloat
    let weight: Int
    let tracking: CGFloat
    let baseline: CGFloat
    public init(
        _ size: CGFloat, _ weight: Int = 400, _ tracking: CGFloat = 0, baseline: CGFloat = 0
    ) {
        self.size = size
        self.weight = weight
        self.tracking = tracking
        self.baseline = baseline
    }
    public static let title = Self(33.6, 690, -0.94, baseline: -1.25), body = Self(16.88),
        action = Self(15.63, 660, -0.2), guide = Self(19.54, 590, -0.39), hands = Self(17.8, 520)
}

@MainActor public enum Canvas {
    public static let bounds = CGRect(x: 0, y: 0, width: 800, height: 484)
    public static var context: CGContext { NSGraphicsContext.current!.cgContext }
    public static func group(_ opacity: CGFloat = 1, _ body: () -> Void) {
        let c = context
        c.saveGState()
        defer { c.restoreGState() }
        if opacity < 1 {
            c.setAlpha(opacity)
            c.beginTransparencyLayer(auxiliaryInfo: nil)
        }
        body()
        if opacity < 1 { c.endTransparencyLayer() }
    }
    public static func box(
        _ rect: CGRect, _ radius: CGFloat, _ fill: NSColor, _ border: NSColor = .clear,
        _ width: CGFloat = 1
    ) {
        let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        fill.setFill()
        path.fill()
        if border != .clear {
            group {
                path.addClip()
                border.setStroke()
                path.lineWidth = width * 2
                path.stroke()
            }
        }
    }
    public static func text(
        _ value: String, _ style: TypeStyle, _ x: CGFloat, _ y: CGFloat, _ color: NSColor = .white,
        left: Bool = false
    ) {
        let font = Coast.font(style.size, style.weight)
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        if style.tracking != 0 { attributes[.kern] = style.tracking }
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: value, attributes: attributes))
        let w = CTLineGetTypographicBounds(line, nil, nil, nil)
        group {
            let c = context
            c.textMatrix = .identity
            c.translateBy(
                x: left ? x : x - w / 2,
                y: round((y + style.baseline + (font.ascender + font.descender) / 2) * 2) / 2)
            c.scaleBy(x: 1, y: -1)
            c.textPosition = .zero
            CTLineDraw(line, c)
        }
    }
    private static func url(_ name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "png")
            ?? Bundle.module.url(forResource: name, withExtension: "png")
    }
    public static func preload(_ names: [String]) async {
        for name in names {
            guard !Task.isCancelled, cache.object(forKey: name as NSString) == nil,
                let location = url(name)
            else { continue }
            let decoded = await Task.detached(priority: .utility) { () -> CGImage? in
                guard let source = CGImageSourceCreateWithURL(location as CFURL, nil) else {
                    return nil
                }
                return CGImageSourceCreateImageAtIndex(
                    source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
            }.value
            if let decoded {
                cache.setObject(NSImage(cgImage: decoded, size: .zero), forKey: name as NSString)
            }
        }
    }
    public static func releaseArtwork() { cache.removeAllObjects() }
    public static func image(_ name: String, _ frame: CGRect) {
        let key = name as NSString
        let img: NSImage
        if let cached = cache.object(forKey: key) {
            img = cached
        } else {
            guard let location = url(name), let loaded = NSImage(contentsOf: location) else {
                return
            }
            img = loaded
            cache.setObject(img, forKey: key)
        }
        img.draw(
            in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
            hints: nil)
    }
    static let cache = NSCache<NSString, NSImage>()
    public static func backdrop(_ name: String) { FirstLight.shared.draw(SkyFrame(name)) }
    public static func progress(_ step: Int, total: Int = 10) {
        guard step > 0 else { return }
        let width: CGFloat = step < 10 ? 43 : 51.5
        let start = (bounds.width - width - 210.5) / 2
        text("\(step) of \(total)", .init(13.13, 620), start + width / 2, 21.6)
        for i in 0..<total {
            box(
                .init(
                    x: start + width + 10.5 + Double(i) * 203 / Double(total), y: 19.65,
                    width: 164 / Double(total), height: 3.94), 2,
                .white.withAlphaComponent(i < step ? 1 : 0.28))
        }
    }
    public static func privacy() {
        box(
            .init(x: 281.8, y: 321.1, width: 236.4, height: 35.8), 18, Paint.rgb(0x0d253f, 0.56),
            Paint.keyBorder)
        Coast.symbol("lock.fill").draw(in: .init(x: 296, y: 332, width: 14, height: 14))
        text("Everything stays on this Mac.", .init(13.9, 640, -0.07), 411, 339)
    }
    public enum Button { case primary, dark, secondary }
    public static func button(
        _ title: String, in r: CGRect, style: Button = .primary, pressed: Bool = false,
        focused: Bool = false, enabled: Bool = true, arrow: Bool = false
    ) {
        let ink: NSColor = style == .primary ? Paint.rgb(0x171719) : .white
        let fill: NSColor =
            switch style {
            case .primary: .white
            case .dark: Paint.button
            case .secondary: Paint.rgb(0x17171a, 0.53)
            }
        group(enabled ? 1 : 0.45) {
            if focused {
                box(r.insetBy(dx: -3, dy: -3), Coast.corner + 3, .clear, Paint().drawing, 2)
            }
            box(
                r, Coast.corner, pressed ? fill.blended(withFraction: 0.2, of: ink)! : fill,
                style == .secondary ? Paint.detail : .clear)
            text(title, .action, r.midX - (arrow ? 12 : 0), r.midY, ink)
            if arrow {
                Coast.symbol("arrow.right", color: ink).draw(
                    in: .init(x: r.midX + 14, y: r.midY - 8, width: 17, height: 17))
            }
        }
    }
    public static func agentExplanation() {
        text("This installs the", .body, 255, 113.1)
        box(.init(x: 318, y: 101, width: 55, height: 24), Coast.corner, Paint.action)
        text("cysms", .init(15, 520), 345, 113.1)
        text("command and a skill, so your", .body, 490, 113.1)
        text("agents can watch the recordings you paste.", .body, 342, 137.6)
        text("See the skill", .init(16.88, 600), 562, 137.6)
        box(.init(x: 516, y: 146.5, width: 92, height: 1), 0, .white)
        Coast.symbol("arrow.up.right.square").draw(in: .init(x: 614, y: 130, width: 12, height: 12))
    }
    public static func frost(
        _ r: CGRect, selected: Bool, radio: Bool = false, backdrop: String? = nil
    ) {
        if let backdrop {
            group {
                NSBezierPath(roundedRect: r, xRadius: 12, yRadius: 12).addClip()
                image(backdrop, bounds)
            }
        }
        box(
            r, 12, selected ? Paint.rgb(0x9fbacd, 64.0 / 255) : Paint.rgb(0x0e2435, 128.0 / 255),
            selected && radio ? .white : Paint.keyBorder, selected && radio ? 1.88 : 1)
    }
    public static func row(
        _ r: CGRect, icon: String, name: String, detail: [String], selected: Bool,
        available: Bool = true, radio: Bool = false
    ) {
        group(available ? 1 : 0.7) {
            frost(r, selected: selected, radio: radio, backdrop: nil)
            let x = r.minX + (radio ? 13.3 : 10.9)
            let y = r.midY
            image(icon, .init(x: x, y: y - 15.5, width: 31, height: 31))
            let top = y - (radio ? CGFloat(detail.count) * 9.1 : 8)
            text(
                name, radio ? .init(15.63, 640) : .init(14.85, 620), x + (radio ? 43.8 : 42.2), top,
                left: true)
            for (i, line) in detail.enumerated() {
                text(
                    line, .init(radio ? 13.13 : 12.2), x + (radio ? 43.8 : 42.2),
                    top + (radio ? 20.5 : 18) + Double(i) * 17.7,
                    .white.withAlphaComponent(radio ? 0.96 : 0.75), left: true)
            }
            guard available else { return }
            let cx = r.maxX - (radio ? 23 : 21.5)
            let radius: CGFloat = radio ? 10 : 10.55
            let ink = Paint.rgb(0x0e2233)
            box(
                .init(x: cx - radius, y: y - radius, width: 2 * radius, height: 2 * radius), radius,
                selected ? .white : .clear,
                selected ? .clear : Paint.detail, 1.5)
            if selected {
                if radio {
                    box(.init(x: cx - 4, y: y - 4, width: 8, height: 8), 4, ink)
                } else {
                    let tick = NSBezierPath()
                    tick.move(to: CGPoint(x: cx - 3.65, y: y + 0.52))
                    tick.line(to: CGPoint(x: cx - 1.04, y: y + 3.125))
                    tick.line(to: CGPoint(x: cx + 3.65, y: y - 2.6))
                    tick.lineWidth = 1.875
                    tick.lineCapStyle = .round
                    tick.lineJoinStyle = .round
                    ink.setStroke()
                    tick.stroke()
                }
            }
        }
    }
}
