import AppKit

extension Paint {
    public static let window = rgb(0x1a1a1c), sidebar = rgb(0x202022), card = rgb(0x262628),
        control = rgb(0x39393d), controlHover = rgb(0x47474c), segment = rgb(0x4a4a50), grid = rgb(0x222225),
        player = rgb(0x141416), label = rgb(0xf2f2f3), secondary = rgb(0xb2b2ba), tertiary = rgb(0x8e8e96),
        destructive = rgb(0xff8680), selection = rgb(0x7099d5), accent = rgb(0xa5c6f8),
        divider = foreground.withAlphaComponent(0.07)
    /// Kept recordings, the last hour before deletion and anything waiting for an answer.
    public static let lantern = rgb(0xe9bd6a), lanternInk = rgb(0x241a08), noticeTitle = rgb(0xfbe6bf),
        noticeText = rgb(0xd9cdb6)
    public static let whiteHover = rgb(0xdfe6f0), track = foreground.withAlphaComponent(0.07)
    /// Marks drawn over a picture.
    public static let badge = rgb(0x121214, 0.74)
    /// Controls and text that sit on the coast.
    public static let night = rgb(0x091626), sky = rgb(0xeaf0f8)
}
extension Canvas {
    public static func label(
        _ s: String, _ x: Double, _ y: Double, _ size: Double = 15.2, _ weight: Int = 520,
        _ color: NSColor = Paint.label, center: Bool = false
    ) {
        text(s, .init(size, weight, size > 22 ? -1 : -0.16), x, y, color, left: !center)
    }
    public static func groupCard(_ r: CGRect) { box(r, 11.5, Paint.card, Paint.divider) }
    /// `on` runs from 0 to 1 so the knob can travel.
    public static func toggle(_ on: Double, _ r: CGRect) {
        box(r, r.height / 2, Paint.segment.blended(withFraction: on, of: Paint.selection)!)
        let knob = r.height - 4
        box(.init(x: r.minX + 2 + (r.width - r.height) * on, y: r.minY + 2, width: knob, height: knob), knob / 2, .white)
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
        case gear = """
            M12 8.6a3.4 3.4 0 1 0 0 6.8 3.4 3.4 0 0 0 0-6.8ZM19.4 13.5l1.6 1.3-1.9 3.3-2-.8a7.6 7.6 0 0 1-2.2 1.3L14.6 \
            21h-3.9l-.4-2.4a7.6 7.6 0 0 1-2.2-1.3l-2 .8-1.9-3.3 1.6-1.3a7.6 7.6 0 0 1 0-3L4.2 9.2l1.9-3.3 2 .8a7.6 7.6 0 \
            0 1 2.2-1.3L10.7 3h3.9l.4 2.4a7.6 7.6 0 0 1 2.2 1.3l2-.8 1.9 3.3-1.6 1.3a7.6 7.6 0 0 1-.1 3Z
            """
        case keep = "M6 3.5h12v17l-6-4.5-6 4.5Z"
        case kept = "M6 3.5h12v17l-6-4.5L6 20.5Z"
        case tick = "M5 12.5l4.5 4.5L19 7.5"
        var fill: String { self == .kept ? "white" : "none" }
        var stroke: Double { self == .tick ? 2.6 : 1.8 }
    }
    private static let appPaths = Dictionary(
        uniqueKeysWithValues: AppIcon.allCases.map { icon in
            let svg = """
                <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">
                <path d="\(icon.rawValue)" stroke="white" fill="\(icon.fill)" stroke-width="\(icon.stroke)" stroke-linecap="round" stroke-linejoin="round"/>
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
    public static func traySlide(_ t: Double) -> Double { timing((t - 0.06) / 0.32, 0.2, 0.9, 0.3, 1) }
}

extension Canvas {
    /// Dots every 16 points, the paper under a line you draw.
    public static func drawingGrid(in r: CGRect) {
        context.setFillColor(Paint.foreground.withAlphaComponent(0.13).cgColor)
        for x in stride(from: r.minX + 8, to: r.maxX, by: 16) {
            for y in stride(from: r.minY + 8, to: r.maxY, by: 16) {
                context.fillEllipse(in: .init(x: x - 0.9, y: y - 0.9, width: 1.8, height: 1.8))
            }
        }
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

extension Canvas {
    static func line(_ value: String, _ style: TypeStyle, _ color: NSColor) -> CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(string: value, attributes: [
            .font: Coast.font(style.size, style.weight), .foregroundColor: color, .kern: style.tracking,
        ]))
    }
    public static func width(_ value: String, _ style: TypeStyle) -> CGFloat {
        CTLineGetTypographicBounds(line(value, style, .white), nil, nil, nil)
    }
    /// One line from the left, cut with an ellipsis when it does not fit.
    public static func line(
        _ value: String, _ style: TypeStyle, _ x: CGFloat, _ y: CGFloat, _ color: NSColor = Paint.label,
        width: CGFloat
    ) {
        paragraph(value, style, .init(x: x, y: y - 20, width: width, height: 40), leading: 40, color)
    }
    /// As many whole lines as fit in the rectangle, from its top or around its middle.
    public static func paragraph(
        _ value: String, _ style: TypeStyle, _ r: CGRect, leading: CGFloat, _ color: NSColor = Paint.label,
        centered: Bool = false
    ) {
        let font = Coast.font(style.size, style.weight)
        let text = NSAttributedString(
            string: value.split(whereSeparator: \.isNewline).joined(separator: " "),
            attributes: [.font: font, .foregroundColor: color, .kern: style.tracking])
        let setter = CTTypesetterCreateWithAttributedString(text)
        let limit = Int((r.height + 0.5) / leading)
        var lines = [CTLine]()
        var start = 0
        while start < text.length, lines.count < limit {
            let length = CTTypesetterSuggestLineBreak(setter, start, r.width)
            let cut = lines.count == limit - 1 && start + length < text.length
            let line = CTTypesetterCreateLine(
                setter, .init(location: start, length: cut ? text.length - start : length))
            lines.append(cut ? CTLineCreateTruncatedLine(line, r.width, .end, Self.line("…", style, color)) ?? line : line)
            start += length
        }
        let top = r.minY + (centered ? (r.height - leading * CGFloat(lines.count)) / 2 : 0)
        for (i, line) in lines.enumerated() {
            let middle = top + leading * (CGFloat(i) + 0.5)
            group {
                context.textMatrix = .identity
                context.translateBy(x: r.minX, y: round((middle + (font.ascender + font.descender) / 2) * 2) / 2)
                context.scaleBy(x: 1, y: -1)
                context.textPosition = .zero
                CTLineDraw(line, context)
            }
        }
    }
    /// The arrow on a menu button, in a 12 point box. `open` from 0 to 1 turns it over.
    public static func chevron(_ r: CGRect, open: Double = 0) {
        group {
            context.translateBy(x: r.midX, y: r.midY)
            context.rotate(by: .pi * open)
            context.translateBy(x: -6, y: -6)
            context.addLines(between: [.init(x: 1.5, y: 3.5), .init(x: 6, y: 8.2), .init(x: 10.5, y: 3.5)])
            context.setLineWidth(1.9)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.setStrokeColor(.white)
            context.strokePath()
        }
    }
    /// Fill the rectangle with the picture, cropping what does not fit.
    public static func cover(_ image: NSImage, _ r: CGRect, corner: CGFloat = 0) {
        let scale = max(r.width / image.size.width, r.height / image.size.height)
        let size = CGSize(width: r.width / scale, height: r.height / scale)
        group {
            NSBezierPath(roundedRect: r, xRadius: corner, yRadius: corner).addClip()
            image.draw(
                in: r,
                from: .init(
                    x: (image.size.width - size.width) / 2, y: (image.size.height - size.height) / 2,
                    width: size.width, height: size.height),
                operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
    }
}
