import AppKit
import Coast

extension RecordingPlayer {
    enum Transport {
        /// `waveform` sits in the lessons, `window` under a recording that fills Recordings.
        case waveform, window

        @MainActor var metrics: Metrics {
            switch self {
            case .waveform:
                Metrics(
                    height: Layout.seek.height, radius: Coast.corner, controlHeight: Layout.seek.height,
                    button: 24, glyphX: 12, glyphSize: 12, playWidth: 34,
                    elapsed: 50, duration: 20, leading: 70, trailing: 42, trackHeight: 22, gap: 1.4,
                    fill: Paint.key, border: Paint.keyBorder, rest: Paint.deckBorder)
            case .window:
                Metrics(
                    height: 42, radius: 10, controlHeight: 30,
                    button: 30, glyphX: 8, glyphSize: 14, playWidth: 30,
                    elapsed: 55, duration: 13, leading: 80, trailing: 38, trackHeight: 28, gap: 2,
                    fill: Paint.foreground.withAlphaComponent(0.14), border: .clear,
                    rest: Paint.foreground.withAlphaComponent(0.28))
            }
        }
    }

    struct Metrics {
        let height, radius, controlHeight, button, glyphX, glyphSize, playWidth: CGFloat
        let elapsed, duration, leading, trailing, trackHeight, gap: CGFloat
        let fill, border, rest: NSColor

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
        let inset = (metrics.glyphSize - metrics.button) / 2
        Canvas.text(Coast.clock(position * media.duration), Layout.time, bar.minX + metrics.elapsed, y)
        Canvas.text(Coast.clock(media.duration), Layout.time, bar.maxX - metrics.duration, y)
        Canvas.box(glyph.insetBy(dx: inset, dy: inset), Coast.corner, metrics.fill, metrics.border)
        Coast.symbol(paused ? "play.fill" : "pause.fill").draw(in: glyph)
        let step = seekBounds.width / CGFloat(media.peaks.count)
        let paint = Paint()
        for (i, level) in media.peaks.enumerated() {
            let h = max(2, level * metrics.trackHeight)
            Canvas.box(
                .init(
                    x: seekBounds.minX + CGFloat(i) * step, y: y - h / 2, width: max(1, step - metrics.gap), height: h),
                1, CGFloat(i) / CGFloat(media.peaks.count) < position ? paint.drawing : metrics.rest)
        }
    }
}
