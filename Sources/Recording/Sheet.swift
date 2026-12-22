import AVFoundation
import CoreText

extension Inspection {
    /// Keep the whole scene visible, with labels outside the movie pixels.
    public func sheet(_ times: [Double], trails: Bool = false, box: CGRect? = nil) async throws -> URL {
        guard (1...12).contains(times.count), times.allSatisfy({ (0...duration).contains($0) })
        else { throw MediaError.target }
        let ordered = times.sorted()
        let source = try IndexState.fingerprint(folder).base64EncodedString()
        let url = try cache("sheet-2 \(source) \(ordered) \(trails) \(String(describing: box))", ext: "jpg")
        if FileManager.default.fileExists(atPath: url.path) { return url }

        let rect = box ?? CGRect(origin: .zero, size: size)
        guard !rect.isEmpty, CGRect(origin: .zero, size: size).contains(rect) else { throw MediaError.crop }
        let columns = ordered.count > 6 ? 3 : min(2, ordered.count)
        let rows = (ordered.count + columns - 1) / columns
        let maxWidth = 1920 / columns
        let maxHeight = 2400 / rows - 32
        let scale = min(1, CGFloat(maxWidth) / rect.width, CGFloat(maxHeight) / rect.height)
        let width = min(maxWidth, max(160, Int(ceil(rect.width * scale))))
        let height = min(maxHeight, Int(ceil(rect.height * scale)))
        let context = try canvas(width * columns, (height + 32) * rows)
        context.setFillColor(gray: 0.08, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        context.interpolationQuality = .high
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Menlo-Bold" as CFString, 18, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)
        ]
        let generator = generator()
        for (i, time) in ordered.enumerated() {
            let t = min(time, max(0, duration - 0.001))
            let image = try await render(generator, at: t, number: 0, caption: "", box: box, plain: true)
            let x = (i % columns) * width
            let y = (rows - 1 - i / columns) * (height + 32)
            let tile = CGRect(x: CGFloat(x) + (CGFloat(width) - rect.width * scale) / 2, y: CGFloat(y + 32),
                              width: rect.width * scale, height: rect.height * scale)
            context.draw(image, in: tile)
            if trails { drawTrail(at: time, in: context, tile: tile, crop: rect, scale: scale) }

            let label = NSAttributedString(string: "\(seconds(time))s", attributes: attributes)
            context.textPosition = CGPoint(x: x + 10, y: y + 9)
            CTLineDraw(CTLineCreateWithAttributedString(label), context)
        }
        guard let sheet = context.makeImage() else { throw MediaError.write }
        try saveImage(sheet, to: url)
        return url
    }

    private func drawTrail(at time: Double, in context: CGContext, tile: CGRect, crop: CGRect, scale: CGFloat) {
        guard let current = pointer(time) else { return }
        let samples = take.events.pointer
        let end = samples.lastIndex { $0.time <= time }.map { $0 + 1 } ?? 0
        var start = end
        while start > 0 {
            let previous = samples[start - 1]
            guard previous.time >= time - 1, previous.display == current.display else { break }
            start -= 1
        }
        let since = start > 0 ? max(time - 1, samples[start - 1].time) : time - 1
        func position(_ point: Point) -> CGPoint? {
            guard point.display == current.display, point.x >= 0, point.x < point.width,
                  point.y >= 0, point.y < point.height, let p = point.location(in: size) else { return nil }
            return CGPoint(x: tile.minX + (p.x - crop.minX) * scale, y: tile.minY + (crop.maxY - p.y) * scale)
        }

        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: tile)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        func trace(_ samples: ArraySlice<Point>, color: CGColor) {
            var last: Double?
            for sample in samples {
                guard sample.time >= since, sample.time <= time,
                      let p = position(sample) else { last = nil; continue }
                if let last, sample.time - last < 0.15 { context.addLine(to: p) }
                else { context.move(to: p) }
                last = sample.time
            }
            context.setStrokeColor(color)
            context.setLineWidth(3)
            context.strokePath()
        }
        trace(samples[start..<end], color: CGColor(red: 1, green: 0.68, blue: 0.12, alpha: 1))
        for stroke in take.events.strokes {
            guard let first = stroke.points.first, first.time <= time,
                  let last = stroke.points.last, last.time >= since else { continue }
            trace(stroke.points[...], color: CGColor(red: 0.23, green: 0.64, blue: 1, alpha: 1))
        }
        guard let p = position(current), tile.contains(p) else { return }
        let ring = CGRect(x: p.x - 8, y: p.y - 8, width: 16, height: 16)
        context.setStrokeColor(gray: 0, alpha: 1)
        context.setLineWidth(4)
        context.strokeEllipse(in: ring)
        context.setStrokeColor(gray: 1, alpha: 1)
        context.setLineWidth(2)
        context.strokeEllipse(in: ring)
    }
}
