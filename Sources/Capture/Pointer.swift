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
}
