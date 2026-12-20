import CoreGraphics
import Foundation

/// Captured in Quartz coordinates. Display bounds can change during a session.
public struct Pointer: Sendable {
    public let location: CGPoint
    public let time: UInt64
    public let display: CGDirectDisplayID
    public let bounds: CGRect

    public init(location: CGPoint, time: UInt64, display: CGDirectDisplayID) {
        self.location = location
        self.time = time
        self.display = display
        bounds = CGDisplayBounds(display)
    }

    public static func current(display: CGDirectDisplayID) -> Pointer? {
        guard let location = CGEvent(source: nil)?.location else { return nil }
        return Pointer(location: location, time: DispatchTime.now().uptimeNanoseconds, display: display)
    }
}

@MainActor public final class PointerSampler {
    private var timer: Timer?
    public init() {}

    public func start(_ sample: @escaping @MainActor () -> Void) {
        stop()
        sample()
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { _ in
            MainActor.assumeIsolated { sample() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
    }
}
