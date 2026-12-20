import Capture
import AppKit
import Recording
import Shortcut

struct Trace {
    private(set) var events = Events(pointer: [], clicks: [], keys: [], strokes: [])
    let start: UInt64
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

    mutating func add(_ input: ShortcutMonitor.Input, display: UInt32, drawing: Bool) {
        let p = point(Pointer(location: input.location, time: input.timestamp, display: display))
        switch input.type {
        case .keyDown, .keyUp, .flagsChanged:
            let down = input.type == .flagsChanged
                ? CGEventSource.keyState(.combinedSessionState, key: input.key) : input.type == .keyDown
            events.keys.append(Key(time: p.time, code: input.key, down: down, flags: input.flags.rawValue))
        case .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp:
            let down = [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(input.type)
            events.clicks.append(Click(point: p, button: input.button, down: down))
        default: break
        }
        if drawing && [.leftMouseDown, .leftMouseDragged, .leftMouseUp].contains(input.type) {
            if input.type == .leftMouseDown || events.strokes.last?.points.last?.display != display {
                events.strokes.append(Stroke(points: []))
            }
            events.strokes[events.strokes.count - 1].points.append(p)
        }
    }
}
