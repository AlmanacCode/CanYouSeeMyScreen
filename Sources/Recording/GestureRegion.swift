import Foundation

/// A likely enclosure, in video pixels. Score ranks regions within a take.
public struct GestureRegion: Sendable {
    public let start, end, score: Double
    public let box: CGRect
}

extension Inspection {
    public func regions() -> [GestureRegion] {
        take.events.regions(in: size, duration: duration)
    }
}

extension Events {
    func regions(in size: CGSize, duration: Double) -> [GestureRegion] {
        var loops = strokes.indices.compactMap { i -> GestureRegion? in
            let stroke = strokes[i]
            guard let first = stroke.points.first, let last = stroke.points.last,
                  let loop = stroke.region(in: size), loop.end <= duration else { return nil }
            // An isolated gesture deserves more attention than one in a flurry.
            let previous = i > 0 ? strokes[i - 1].points.last?.time : nil
            let next = i + 1 < strokes.count ? strokes[i + 1].points.first?.time : nil
            let before = min(2, max(0, first.time - (previous ?? 0)))
            let after = min(2, max(0, (next ?? duration) - last.time))
            return GestureRegion(start: loop.start, end: loop.end,
                                 score: loop.score * (1 + (before + after) / 4), box: loop.box)
        }

        // Pointer samples include the ink itself. Search only the intervals
        // between strokes, with one candidate per continuous movement.
        var run = Stroke(points: [])
        func finish() {
            if let loop = run.region(in: size), loop.end <= duration {
                loops.append(loop)
            }
            run.points.removeAll(keepingCapacity: true)
        }
        var remaining = pointer[...]
        func scan(until end: Double) {
            while let point = remaining.first, point.time < end {
                remaining.removeFirst()
                // Match Trace's rest interval.
                if let last = run.points.last, last.display != point.display || point.time - last.time >= 0.120 {
                    finish()
                }
                run.points.append(point)
            }
            finish()
        }
        for stroke in strokes {
            guard let first = stroke.points.first, let last = stroke.points.last else { continue }
            scan(until: first.time)
            remaining = remaining.drop { $0.time <= last.time }
        }
        scan(until: .infinity)
        return loops.sorted { $0.start < $1.start }
    }
}

extension Stroke {
    /// Find the loop inside a stroke, excluding travel to and from the target.
    func region(in size: CGSize) -> GestureRegion? {
        guard points.count > 8 else { return nil }
        let locations = points.map { $0.location(in: size) }
        let scale = size.width / 1280
        var best: GestureRegion?
        for i in 0..<(points.count - 8) {
            guard let origin = locations[i] else { continue }
            var previous = origin
            var bounds = CGRect(origin: origin, size: .zero)
            var length = 0.0, twiceArea = 0.0
            // Three seconds at Trace's 60 Hz cap. Bound work even for dense input.
            for j in (i + 1)..<min(points.count, i + 181) {
                guard let p = locations[j], points[j].display == points[i].display,
                      points[j].time >= points[j - 1].time, points[j].time - points[i].time <= 3 else { break }
                bounds = bounds.union(CGRect(origin: p, size: .zero))
                length += hypot(p.x - previous.x, p.y - previous.y)
                // Signed triangle areas cancel on a retraced line.
                twiceArea += (previous.x - origin.x) * (p.y - origin.y)
                           - (previous.y - origin.y) * (p.x - origin.x)
                previous = p
                let w = bounds.width, h = bounds.height
                guard j - i >= 8, min(w, h) >= 16 * scale, length >= 1.38 * (w + h) else { continue }
                let gap = hypot(p.x - origin.x, p.y - origin.y) / length
                let fill = abs(twiceArea) / (2 * w * h)
                // Allow a small opening. Saturate size so a large sweep cannot
                // displace a tight enclosure just because it covers more pixels.
                let sizeWeight = min(1, sqrt(w * h) / (120 * scale))
                let turn = min(1, 2.25 * (w + h) / length)
                let score = min(1, fill / 0.66) * (1 - 3 * gap) * sizeWeight * turn
                guard score >= 0.55, score > (best?.score ?? 0) else { continue }
                best = GestureRegion(start: points[i].time, end: points[j].time,
                                     score: score, box: bounds.integral)
            }
        }
        return best
    }
}
