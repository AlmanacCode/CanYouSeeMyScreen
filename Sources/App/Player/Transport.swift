import AppKit
import Coast

extension RecordingPlayer {
    enum Transport {
        case waveform, plain

        // Relative to the video origin, measured at a 372.27 pt sheet column.
        @MainActor var metrics: Metrics {
            switch self {
            case .waveform:
                Metrics(
                    height: Layout.seek.height, radius: Coast.corner, border: 0,
                    controlHeight: Layout.seek.height, glyphX: 12, glyphSize: 12, playWidth: 34,
                    elapsed: 50, duration: 20, leading: 70, trailing: 42, trackHeight: 22,
                    time: Layout.time, text: .white)
            case .plain:
                Metrics(
                    height: 24.5, radius: 9.6, border: 0,
                    controlHeight: 16, glyphX: 0, glyphSize: 12.16, playWidth: 20.66,
                    elapsed: 33.87, duration: 13.21, leading: 55.58, trailing: 34.92,
                    trackHeight: 3.64, time: TypeStyle(12.16),
                    text: NSColor(srgbRed: 180 / 255, green: 180 / 255, blue: 186 / 255, alpha: 1))
            }
        }
    }

    struct Metrics {
        let height, radius, border, controlHeight, glyphX, glyphSize, playWidth: CGFloat
        let elapsed, duration, leading, trailing, trackHeight: CGFloat
        let time: TypeStyle
        let text: NSColor

        func video(in bounds: CGRect) -> CGRect {
            CGRect(
                x: bounds.minX, y: bounds.minY, width: bounds.width,
                height: max(0, bounds.height - height))
        }
        func bar(in bounds: CGRect) -> CGRect {
            CGRect(
                x: bounds.minX, y: bounds.maxY - controlHeight, width: bounds.width,
                height: controlHeight)
        }
        func seek(in bounds: CGRect) -> CGRect {
            CGRect(
                x: bounds.minX + leading, y: bounds.maxY - height,
                width: max(0, bounds.width - leading - trailing), height: height)
        }
        func play(in bounds: CGRect) -> CGRect {
            CGRect(x: bounds.minX, y: bounds.maxY - height, width: playWidth, height: height)
        }
        func glyph(in bounds: CGRect) -> CGRect {
            CGRect(
                x: bounds.minX + glyphX, y: bar(in: bounds).midY - glyphSize / 2, width: glyphSize,
                height: glyphSize)
        }
    }

    func controls(_ media: RecordingMedia, _ position: Double, _ paused: Bool) {
        let y = bar.midY
        let glyph = metrics.glyph(in: bounds)
        Canvas.text(
            Self.clock(position * media.duration), metrics.time, bar.minX + metrics.elapsed, y,
            metrics.text)
        Canvas.text(
            Self.clock(media.duration), metrics.time, bar.maxX - metrics.duration, y, metrics.text)
        switch transport {
        case .waveform:
            Canvas.box(glyph.insetBy(dx: -6, dy: -6), Coast.corner, Paint.key, Paint.keyBorder)
            Coast.symbol(paused ? "play.fill" : "pause.fill").draw(in: glyph)
            let step = seekBounds.width / CGFloat(media.peaks.count)
            let paint = Paint()
            for (i, level) in media.peaks.enumerated() {
                let h = max(2, level * metrics.trackHeight)
                Canvas.box(
                    .init(
                        x: seekBounds.minX + CGFloat(i) * step, y: y - h / 2,
                        width: max(1, step - 1.4), height: h), 1,
                    CGFloat(i) / CGFloat(media.peaks.count) < position
                        ? paint.drawing : Paint.deckBorder)
            }
        case .plain:
            Canvas.group {
                let context = Canvas.context
                context.translateBy(x: glyph.minX, y: glyph.minY)
                context.scaleBy(x: glyph.width / 24, y: glyph.height / 24)
                context.setFillColor(Paint.label.cgColor)
                if paused {
                    context.move(to: .init(x: 6, y: 3))
                    context.addLine(to: .init(x: 20, y: 12))
                    context.addLine(to: .init(x: 6, y: 21))
                    context.fillPath()
                } else {
                    for x in [6.0, 14.0] { context.fill(CGRect(x: x, y: 3, width: 4, height: 18)) }
                }
            }
            let radius = metrics.trackHeight / 2
            var track = CGRect(
                x: seekBounds.minX, y: y - radius, width: seekBounds.width,
                height: metrics.trackHeight)
            Canvas.box(
                track, radius, NSColor(srgbRed: 58 / 255, green: 58 / 255, blue: 62 / 255, alpha: 1)
            )
            track.size.width *= position
            if track.width > 0 { Canvas.box(track, radius, Paint.label) }
        }
    }
    static func clock(_ seconds: Double) -> String {
        String(format: "%d:%02d", Int(seconds) / 60, Int(seconds) % 60)
    }
}
