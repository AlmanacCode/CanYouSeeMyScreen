import AppKit
import ScreenCaptureKit

// A display stream, like Recorder, with a tiny source area. No writer,
// audio output, or reference to a sample survives the callback.
private final class FirstFrame: NSObject, SCStreamOutput, SCStreamDelegate {
    let signal = AsyncStream<Bool>.makeStream(bufferingPolicy: .bufferingOldest(1))
    func stream(
        _ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer,
        of type: SCStreamOutputType
    ) {
        guard type == .screen, sample.isValid, sample.imageBuffer != nil,
            let info =
                (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]])?.first,
            info[.status] as? Int == SCFrameStatus.complete.rawValue
        else { return }
        signal.continuation.yield(true)
        signal.continuation.finish()
    }
    func stream(_ stream: SCStream, didStopWithError error: Error) {
        signal.continuation.finish()
    }
}

extension ScreenProbe {
    static func direct(on display: CGDirectDisplayID) async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(
            true, onScreenWindowsOnly: true)
        guard let screen = content.displays.first(where: { $0.displayID == display }) else {
            throw CocoaError(.fileReadUnknown)
        }
        let options = SCStreamConfiguration()
        options.sourceRect = CGRect(x: 0, y: 0, width: 16, height: 16)
        options.width = 16
        options.height = 16
        options.showsCursor = false
        options.queueDepth = 3
        let receiver = FirstFrame()
        let stream = SCStream(
            filter: SCContentFilter(display: screen, excludingWindows: []), configuration: options,
            delegate: receiver)
        try stream.addStreamOutput(
            receiver, type: .screen, sampleHandlerQueue: DispatchQueue(label: "setup.frame"))
        try await stream.startCapture()
        let end = receiver.signal.continuation
        let timer = Task {
            try await Task.sleep(for: .seconds(5))
            end.finish()
        }
        var frames = receiver.signal.stream.makeAsyncIterator()
        let success = await frames.next()
        timer.cancel()
        try await stream.stopCapture()
        guard success == true else { throw CocoaError(.fileReadUnknown) }
    }
}
