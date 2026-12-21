import Capture
import AppKit
import Recording
import Shortcut

struct Trace {
    private(set) var events = Events(pointer: [], clicks: [], strokes: [])
    // Movement gaps clustered below 85 ms and rests around 150–230 ms.
    private static let restInterval = 0.120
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

    mutating func sample(display: UInt32) {
        if let sample = Pointer.current(display: display) { events.pointer.append(point(sample)) }
    }

    mutating func add(_ input: ShortcutMonitor.Input, display: UInt32, drawing: Bool, draw: (Point, Bool) -> Void) {
        let p = point(Pointer(location: input.location, time: input.timestamp, display: display))
        switch input.type {
        case .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp:
            let down = [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(input.type)
            events.clicks.append(Click(point: p, button: input.button, down: down))
        case .mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
            if drawing { move(p, draw: draw) }
        default: break
        }
        if !drawing {
            anchor = nil
            moving = false
        }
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
            draw(previous, true)
            moving = true
        }
        guard previous.x != p.x || previous.y != p.y else { return }
        events.strokes[events.strokes.count - 1].points.append(p)
        draw(p, false)
        anchor = p
    }
}
