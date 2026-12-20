import AVFoundation
import CoreMedia
@preconcurrency import ScreenCaptureKit

// The Swift 6 pattern for the real-time path, compiled in strict mode:
// - ScreenCaptureKit calls back on a serial queue we own (`sampleQueue`).
// - Everything that touches the writer lives behind that queue, in a final
//   class marked @unchecked Sendable with the invariant written down. An actor
//   would add a hop and reordering risk on every frame.
// - The UI only ever sees a small Sendable value, sent to the MainActor.

public struct CaptureStats: Sendable, Equatable {
    public var frames = 0
    public var audioBuffers = 0
}

/// Receives frames and audio. Confined to `sampleQueue`: every stored
/// property is read and written only on that queue.
public final class CaptureSink: NSObject, SCStreamOutput, @unchecked Sendable {
    public let sampleQueue = DispatchQueue(label: "cysms.capture.samples", qos: .userInteractive)
    private var stats = CaptureStats()
    private let report: @MainActor @Sendable (CaptureStats) -> Void

    public init(report: @escaping @MainActor @Sendable (CaptureStats) -> Void) {
        self.report = report
    }

    public func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        dispatchPrecondition(condition: .onQueue(sampleQueue))
        switch type {
        case .screen: stats.frames += 1          // append to AVAssetWriterInput here
        case .audio, .microphone: stats.audioBuffers += 1
        @unknown default: break
        }
        if stats.frames % 30 == 0 {
            let snapshot = stats
            let report = report
            Task { @MainActor in report(snapshot) }   // value copy crosses to the UI
        }
    }
}

/// Owns the stream. MainActor, because starting and stopping are driven by the
/// shortcut and the UI; the hot path never runs here.
@MainActor
public final class CaptureSession {
    private var stream: SCStream?
    private let sink: CaptureSink

    public init(sink: CaptureSink) { self.sink = sink }

    public func start(filter: SCContentFilter, configuration: SCStreamConfiguration) async throws {
        let stream = SCStream(filter: filter, configuration: configuration, delegate: nil)
        try stream.addStreamOutput(sink, type: .screen, sampleHandlerQueue: sink.sampleQueue)
        try stream.addStreamOutput(sink, type: .microphone, sampleHandlerQueue: sink.sampleQueue)
        try await stream.startCapture()
        self.stream = stream
    }

    public func stop() async throws {
        try await stream?.stopCapture()
        stream = nil
    }
}
