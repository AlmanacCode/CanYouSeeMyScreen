import AppKit

extension Paint {
    public static let playerText = rgb(0xb4b4ba)
    public static let playerTrack = rgb(0x3a3a3e)
    public static let dimmer = rgb(0x08080a, 0.62)
    public static let folderPath = rgb(0x8e8e94), folderNote = rgb(0x8d9096)
    public static let selection = rgb(0x2f7df6)
    public static let window = rgb(0x1a1a1c), sidebar = rgb(0x202022), card = rgb(0x262628),
        control = rgb(0x39393d), secondary = rgb(0xb2b2ba), label = rgb(0xf2f2f3), destructive = rgb(0xff8680),
        enabled = rgb(0x34c759), grid = rgb(0x222225), accent = rgb(0xa5c6f8),
        divider = foreground.withAlphaComponent(0.07)
}
extension Canvas {
    public static func label(
        _ s: String, _ x: Double, _ y: Double, _ size: Double = 15.2, _ weight: Int = 520,
        _ color: NSColor = Paint.label, center: Bool = false
    ) {
        text(s, .init(size, weight, size > 22 ? -1 : -0.16), x, y, color, left: !center)
    }
    public static func groupCard(_ r: CGRect) { box(r, 11.5, Paint.card, Paint.divider) }
    public static func cap(_ s: String, _ r: CGRect, _ color: NSColor = Paint.label, fill: NSColor = Paint.control)
    {
        box(r, Coast.corner, fill)
        label(s, r.midX, r.midY, 13.76, 540, color, center: true)
    }
    public static func toggle(_ on: Bool, _ r: CGRect) {
        box(r, r.height / 2, on ? Paint.enabled : Paint.settings)
        box(
            CGRect(
                x: on ? r.maxX - r.height + 2 : r.minX + 2, y: r.minY + 2, width: r.height - 4,
                height: r.height - 4), r.height / 2 - 2, .white)
    }
    public static func icon(_ name: String, _ rect: CGRect, _ color: NSColor = Paint.secondary) {
        let img = Coast.symbol(name, color: color)
        img.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}
extension Coast {
    public static func recordingIcon(_ image: NSImage, paint: Paint) -> NSImage {
        let tint = paint.drawing
        return NSImage(size: CGSize(width: 21, height: 21), flipped: false) { r in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: r, xRadius: 4, yRadius: 4).fill()
            let rect = r.insetBy(dx: 2, dy: 2)
            NSGraphicsContext.current!.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
            image.draw(in: rect)
            tint.setFill()
            rect.fill(using: .sourceIn)
            NSGraphicsContext.current!.cgContext.endTransparencyLayer()
            return true
        }
    }
}

extension Canvas {
    public enum AppIcon: String, CaseIterable {
        case general = "M4 6h5m4 0h7M4 12h10m4 0h2M4 18h3m4 0h9M9 4h4v4H9zm5 6h4v4h-4zM7 16h4v4H7z"
        case recording = "M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0ZM16 12a4 4 0 1 1-8 0 4 4 0 0 1 8 0Z"
        case drawing = "m4 15 12-12a2 2 0 0 1 3 0l2 2a2 2 0 0 1 0 3L9 20l-6 1Zm10-10 5 5M4 15l5 5"
        case agents = "M3 5h18v14H3zm4 4 3 3-3 3m6 0h4"
        case storage = "M3 13l3-9h12l3 9v6H3Zm0 0h18m-5 3h2"
        case back = "M20 12H4m7-7-7 7 7 7"
        case drive = "M3 13l2-8h14l2 8M5 13h14q2 0 2 2v3q0 2-2 2H5q-2 0-2-2v-3q0-2 2-2M16 16.5h1"
        case close = "M5 5l14 14M19 5L5 19"
    }
    private static let appPaths = Dictionary(
        uniqueKeysWithValues: AppIcon.allCases.map { icon in
            let svg = """
                <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">
                <path d="\(icon.rawValue)" stroke="white" fill="none" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
                </svg>
                """
            return (icon, NSImage(data: Data(svg.utf8))!)
        })
    public static func appIcon(_ icon: AppIcon, in rect: CGRect, color: NSColor = Paint.secondary) {
        group {
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            appPaths[icon]?.draw(
                in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            color.setFill()
            rect.fill(using: .sourceIn)
            context.endTransparencyLayer()
        }
    }
}

extension Layout {
    public static func sheetScale(_ t: Double) -> Double { 0.95 + 0.05 * timing(t, 0.2, 1.2, 0.3, 1) }
    public static func traySlide(_ t: Double) -> Double { timing((t - 0.06) / 0.32, 0.2, 0.9, 0.3, 1) }
}

extension Canvas {
    private static let dots: CGPath = {
        let path = CGMutablePath()
        for i in 0..<36 {
            for j in 0..<11 {
                path.addEllipse(in: .init(x: 262 + Double(i) * 16, y: 258 + Double(j) * 16, width: 1.5, height: 1.5))
            }
        }
        return path.copy()!
    }()

    public static func drawingGrid() {
        context.setFillColor(Paint.metadata.withAlphaComponent(0.16).cgColor)
        context.addPath(dots)
        context.fillPath()
    }
}

extension Coast {
    public static func screenPoint(_ quartz: CGPoint) -> CGPoint {
        CGPoint(x: quartz.x, y: CGDisplayBounds(CGMainDisplayID()).height - quartz.y)
    }

    public nonisolated static func clock(_ seconds: Double) -> String {
        String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
    }
}

extension Canvas {
    public static func snapshot(_ view: NSView, scale: CGFloat = 2) -> CGImage {
        snapshot(view.bounds, scale: scale) { view.draw(view.bounds) }
    }

    public static func snapshot(_ bounds: CGRect, scale: CGFloat, draw: () -> Void) -> CGImage {
        let c = CGContext(
            data: nil, width: Int(bounds.width * scale), height: Int(bounds.height * scale),
            bitsPerComponent: 8,
            bytesPerRow: 0, space: Paint.space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.translateBy(x: 0, y: bounds.height * scale)
        c.scaleBy(x: scale, y: -scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
        draw()
        NSGraphicsContext.restoreGraphicsState()
        return c.makeImage()!
    }
}

extension Canvas {
    public static func issueMark(at point: CGPoint) {
        let rect = CGRect(origin: point, size: .init(width: 19, height: 19))
        box(rect, Coast.corner, Paint.hardware.withAlphaComponent(0.8))
        icon("info.circle", rect.insetBy(dx: 3, dy: 3), Paint.accent)
    }
}

extension Layout {
    public static let status = TypeStyle(13.76, 540, -0.16)
}

extension Canvas {
    public static func notice(_ message: String, in bounds: CGRect, style: TypeStyle) {
        let width = (message as NSString).size(withAttributes: [.font: Coast.font(style.size, style.weight)]).width
        if width <= bounds.width - Coast.unit {
            text(message, style, bounds.midX, bounds.midY)
        } else {
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            (message as NSString).draw(
                with: bounds.insetBy(dx: Coast.unit / 2, dy: 0),
                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                attributes: [.font: Coast.font(Coast.detailSize, 520), .foregroundColor: Paint.label,
                             .paragraphStyle: paragraph])
        }
    }
}
