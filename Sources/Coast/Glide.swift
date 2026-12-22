import AppKit

/// Motion for a canvas that draws itself.
///
/// While drawing, ask for a value by name. When its target changes the value travels there along one
/// curve, and a change midway continues from where it is. A name asked for the first time, or again
/// after a frame without it, is already in place, so nothing moves just because a page opened.
@MainActor public final class Glide {
    private struct Path {
        var from, to: SIMD4<Double>
        var start, seconds: Double
        var linear = false
    }
    private var paths = [String: Path]()
    private var asked = Set<String>()
    private var now = 0.0
    private var still = true
    /// Whether anything asked for in this frame has further to go.
    public private(set) var moving = false

    public init() {}

    /// Call once before drawing. A still frame, for reduced motion, puts everything at its end.
    public func frame(at time: Double, still: Bool) {
        now = time
        self.still = still
        moving = false
        paths = paths.filter { asked.contains($0.key) }
        asked = []
    }

    /// Put a value somewhere without travelling, so the next frame moves it from there.
    public func place(_ name: String, at value: Double) {
        paths[name] = Path(from: .init(repeating: value), to: .init(repeating: value), start: 0, seconds: 0)
        asked.insert(name)
    }

    public func value(_ name: String, _ target: Double, _ seconds: Double = 0.36, linear: Bool = false) -> Double {
        travel(name, .init(repeating: target), seconds, linear).x
    }

    public func rect(_ name: String, _ target: CGRect, _ seconds: Double = 0.36) -> CGRect {
        let v = travel(name, .init(target.minX, target.minY, target.width, target.height), seconds, false)
        return CGRect(x: v.x, y: v.y, width: v.z, height: v.w)
    }

    private func travel(_ name: String, _ target: SIMD4<Double>, _ seconds: Double, _ linear: Bool) -> SIMD4<Double> {
        asked.insert(name)
        guard !still, var path = paths[name] else {
            paths[name] = Path(from: target, to: target, start: now, seconds: 0)
            return target
        }
        if path.to != target {
            path = Path(from: position(path), to: target, start: now, seconds: seconds, linear: linear)
            paths[name] = path
        }
        if now < path.start + path.seconds { moving = true }
        return position(path)
    }

    private func position(_ path: Path) -> SIMD4<Double> {
        guard path.seconds > 0 else { return path.to }
        let t = min(1, max(0, (now - path.start) / path.seconds))
        return path.from + (path.to - path.from) * (path.linear ? t : Layout.glide(t))
    }
}

extension Layout {
    /// Ordinary movement in Recordings and Settings.
    public static func glide(_ t: Double) -> Double { timing(t, 0.22, 0.8, 0.24, 1) }
}
