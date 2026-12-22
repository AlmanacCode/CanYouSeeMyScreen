import AVFoundation
import CoreText
import ImageIO

/// One picture on a sheet.
struct Panel {
    var time: Double
    var label: String
    var tag = ""
    /// The part of the screen to show, from 0 to 1 with the origin at the top left. Nil is all of it.
    var crop: CGRect?
}

extension Activity {
    // MARK: Zoom

    /// The area around what was drawn or pointed at, at one time.
    private func focus(at time: Double, size: CGSize) -> CGRect {
        func unit(_ point: Point) -> CGPoint? {
            point.location(in: size).map { CGPoint(x: $0.x / size.width, y: $0.y / size.height) }
        }
        let stroke = take.events.strokes.first {
            guard let start = $0.points.first?.time, let end = $0.points.last?.time else { return false }
            return start - 0.6 <= time && time <= end + 0.8
        }
        if let points = stroke?.points.compactMap(unit), let first = points.first {
            let box = points.reduce(CGRect(origin: first, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
            return box.insetBy(dx: -max(0.08, 0.16 - box.width / 2), dy: -max(0.08, 0.14 - box.height / 2))
        }
        let pointer = take.events.pointer.min { abs($0.time - time) < abs($1.time - time) }.flatMap(unit)
        let center = pointer ?? CGPoint(x: 0.5, y: 0.5)
        return CGRect(x: center.x - 0.21, y: center.y - 0.21, width: 0.42, height: 0.42)
    }

    /// One crop for each moment. They all get the same size, so the panels of a sheet line up.
    func zoom(at times: [Double], size: CGSize) -> [CGRect] {
        let boxes = times.map { focus(at: $0, size: size) }
        let width = min(1, boxes.map(\.width).max() ?? 1), height = min(1, boxes.map(\.height).max() ?? 1)
        return boxes.map {
            CGRect(x: min(1 - width, max(0, $0.midX - width / 2)), y: min(1 - height, max(0, $0.midY - height / 2)),
                   width: width, height: height)
        }
    }

    // MARK: Drawing

    /// A click shows from the moment it happens. A ring before it would claim something untrue.
    func clicks(showingAt time: Double) -> [Press] {
        presses.filter { (0...0.55).contains(time - $0.time) && $0.point.display == display(at: time) }
    }

    /// The pictures side by side, each with its time. The ink is already in the movie, so nothing is drawn over it.
    func sheet(_ panels: [Panel], from footage: Footage, native: Bool = false) async throws -> CGImage {
        let pictures = try zip(panels, await footage.pictures(at: panels.map(\.time))).map { panel, image in
            guard let crop = panel.crop else { return image }
            let size = CGSize(width: image.width, height: image.height)
            let box = crop.applying(CGAffineTransform(scaleX: size.width, y: size.height)).integral
                .intersection(CGRect(origin: .zero, size: size))
            guard !box.isEmpty, let part = image.cropping(to: box) else { throw SeeError("That crop is outside the screen.") }
            return part
        }
        guard let first = pictures.first else { throw SeeError("There is nothing to show.") }
        // One native picture is the movie's own pixels and nothing else.
        if native && pictures.count == 1 { return first }

        let ratio = CGFloat(first.width) / CGFloat(first.height)
        let (columns, width): (Int, Int) = switch pictures.count {
        case _ where native: (1, first.width)
        case 1: (1, min(1000, first.width))
        case _ where ratio > 4: (1, min(1000, first.width))
        case 2, 4: (2, 560)
        case 3, 5, 6: ratio < 1.5 ? (2, 480) : (3, 480)
        case 7...12: (3, 460)
        default: (4, 380)
        }
        let height = Int((CGFloat(width) / ratio).rounded()), gap = 6
        let rows = (pictures.count + columns - 1) / columns
        guard let color = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: columns * (width + gap) + gap, height: rows * (height + gap) + gap, bitsPerComponent: 8,
            bytesPerRow: 0, space: color, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw SeeError("The sheet is too large to draw. Ask for fewer times.") }
        context.interpolationQuality = .high
        context.setFillColor(red: 0.08, green: 0.08, blue: 0.095, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        for (i, (panel, picture)) in zip(panels, pictures).enumerated() {
            let tile = CGRect(x: gap + i % columns * (width + gap), y: gap + (rows - 1 - i / columns) * (height + gap),
                              width: width, height: height)
            context.saveGState()
            context.clip(to: tile)
            context.draw(picture, in: tile)
            for click in clicks(showingAt: panel.time) {
                guard let place = click.point.location(in: footage.size) else { continue }
                let crop = panel.crop ?? CGRect(x: 0, y: 0, width: 1, height: 1)
                let x = (place.x / footage.size.width - crop.minX) / crop.width
                let y = (place.y / footage.size.height - crop.minY) / crop.height
                Self.ring(at: CGPoint(x: tile.minX + x * tile.width, y: tile.maxY - y * tile.height),
                          radius: tile.width / crop.width / 70, right: click.button == 1, in: context)
            }
            Self.badge(panel, in: tile, context)
            context.restoreGState()
        }
        guard let sheet = context.makeImage() else { throw SeeError("The sheet could not be drawn.") }
        return sheet
    }

    private static func ring(at center: CGPoint, radius: CGFloat, right: Bool, in context: CGContext) {
        let color = right ? CGColor(srgbRed: 1, green: 0.39, blue: 0.39, alpha: 0.94)
            : CGColor(srgbRed: 1, green: 0.7, blue: 0, alpha: 0.94)
        func circle(_ r: CGFloat) -> CGRect { CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r) }
        context.setStrokeColor(color)
        context.setFillColor(color)
        context.setLineWidth(max(1.5, radius / 4.5))
        context.strokeEllipse(in: circle(radius))
        context.fillEllipse(in: circle(max(1.5, radius / 4.5)))
    }

    private static func badge(_ panel: Panel, in tile: CGRect, _ context: CGContext) {
        func line(_ text: String, _ size: CGFloat, _ color: CGColor) -> CTLine {
            let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, size, nil)!
            return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
            ]))
        }
        let tint: (CGFloat, CGFloat, CGFloat) = switch panel.tag {
        case "mark", "during": (0.43, 0.73, 1)
        case "click", "after": (1, 0.77, 0.27)
        case "screen", "app": (0.63, 0.92, 0.69)
        default: (0.75, 0.76, 0.8)
        }
        let time = line(panel.label, 15, CGColor(gray: 1, alpha: 1))
        let tag = line(panel.tag, 12, CGColor(srgbRed: tint.0, green: tint.1, blue: tint.2, alpha: 1))
        let timeWidth = CTLineGetTypographicBounds(time, nil, nil, nil)
        let tagWidth = panel.tag.isEmpty ? 0 : CTLineGetTypographicBounds(tag, nil, nil, nil) + 8
        let box = CGRect(x: tile.minX + 8, y: tile.maxY - 34, width: 16 + timeWidth + tagWidth, height: 26)
        context.setFillColor(red: 0.07, green: 0.07, blue: 0.085, alpha: 0.84)
        context.addPath(CGPath(roundedRect: box, cornerWidth: 6, cornerHeight: 6, transform: nil))
        context.fillPath()
        context.textPosition = CGPoint(x: box.minX + 8, y: box.minY + 7.5)
        CTLineDraw(time, context)
        guard !panel.tag.isEmpty else { return }
        context.textPosition = CGPoint(x: box.minX + 16 + timeWidth, y: box.minY + 8)
        CTLineDraw(tag, context)
    }
}

func save(_ image: CGImage, to url: URL) throws {
    let data = NSMutableData()
    let type = url.pathExtension == "jpg" ? "public.jpeg" : "public.png"
    guard let file = CGImageDestinationCreateWithData(data, type as CFString, 1, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: 0.84] as CFDictionary)
    guard CGImageDestinationFinalize(file) else { throw CocoaError(.fileWriteUnknown) }
    try (data as Data).write(to: url, options: .atomic)
}

extension Point {
    /// Where the point falls in a movie of this size. A display of another shape is centred with bars.
    func location(in size: CGSize) -> CGPoint? {
        guard width > 0, height > 0, x >= 0, x < width, y >= 0, y < height else { return nil }
        let scale = min(size.width / width, size.height / height)
        let location = CGPoint(x: size.width / 2 + (x - width / 2) * scale,
                               y: size.height / 2 + (y - height / 2) * scale)
        return CGRect(origin: .zero, size: size).contains(location) ? location : nil
    }
}
