import Capture
import AppKit
import Recording
import Shortcut

struct Trace {
    private(set) var events = Events(pointer: [], clicks: [], strokes: [])
    // Movement gaps clustered below 85 ms and rests around 150–230 ms.
    private static let restInterval = 0.120
    // Ten minutes at display cadence. Keep rendering at input resolution.
    static let pointLimit = 36_000
    private var stored = 0
    private var anchor: Point?
    private var moving = false
    let start: UInt64

    init(start: UInt64) {
        self.start = start
    }

    func seconds(_ time: UInt64) -> Double { Double(max(time, start) - start) / 1e9 }

    func point(_ sample: Pointer) -> Point {
        let bounds = sample.bounds
        let location = sample.location
        return Point(time: seconds(sample.time), display: sample.display, x: location.x - bounds.minX,
                     y: location.y - bounds.minY, width: bounds.width, height: bounds.height)
    }

    mutating func add(_ input: ShortcutMonitor.Input, display: UInt32, draw: (Point, Bool) -> Void) {
        let p = point(Pointer(location: input.location, time: input.timestamp, display: display))
        switch input.type {
        case .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp:
            let down = [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(input.type)
            if events.clicks.count == Self.pointLimit { events.clicks.removeFirst(Self.pointLimit / 4) }
            events.clicks.append(Click(point: p, button: input.button, down: down))
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            if let last = events.pointer.last, last.display == p.display, last.x == p.x,
               last.y == p.y, last.width == p.width, last.height == p.height { return }
            if events.pointer.count == Self.pointLimit { events.pointer.removeFirst(Self.pointLimit / 4) }
            events.pointer.append(p)
            move(p, draw: draw)
        default: break
        }
    }

    /// The app in front, when it or its window changed. Titles that only count or spin are the same window.
    mutating func front(_ app: String, window: String?, at time: UInt64) {
        func name(_ title: String?) -> String { (title ?? "").filter(\.isLetter) }
        let last = events.apps?.last
        guard last?.app != app || name(last?.window) != name(window) else { return }
        events.apps = (events.apps ?? []) + [AppSwitch(time: seconds(time), app: app, window: window)]
    }

    mutating func copied(_ verified: Bool, at time: UInt64) {
        events.actions = (events.actions ?? []) + [AppAction(time: seconds(time), action: .copy, verified: verified)]
    }

    mutating func lift() {
        anchor = nil
        moving = false
    }

    private mutating func move(_ p: Point, draw: (Point, Bool) -> Void) {
        guard let previous = anchor, previous.display == p.display,
              p.time - previous.time < Self.restInterval else {
            anchor = p
            moving = false
            return
        }
        if !moving {
            guard hypot(p.x - previous.x, p.y - previous.y) >= 4 else { return }
            events.strokes.append(Stroke(points: [previous]))
            stored += 1
            draw(previous, true)
            moving = true
        }
        guard previous.x != p.x || previous.y != p.y else { return }
        let i = events.strokes.count - 1
        let count = events.strokes[i].points.count
        if count > 1 && Int(p.time * 60) == Int(events.strokes[i].points[count - 1].time * 60) {
            events.strokes[i].points[count - 1] = p
        } else {
            events.strokes[i].points.append(p)
            stored += 1
            if stored >= Self.pointLimit { compact() }
        }
        draw(p, false)
        anchor = p
    }

    private mutating func compact() {
        // Thin long gestures before evicting the oldest two-point gestures.
        for i in events.strokes.indices where events.strokes[i].points.count > 2 {
            let points = events.strokes[i].points
            var reduced = stride(from: 0, to: points.count - 1, by: 2).map { points[$0] }
            reduced.append(points[points.count - 1])
            stored -= points.count - reduced.count
            events.strokes[i].points = reduced
        }
        var drop = 0
        while stored > Self.pointLimit * 3 / 4 {
            stored -= events.strokes[drop].points.count
            drop += 1
        }
        events.strokes.removeFirst(drop)
    }
}
