import AVFoundation
import ScreenCaptureKit

/// All mutable fields, including the writer and converter, belong to queue.
/// The camera and screen delegates both deliver directly onto it.
final class Samples: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "screen.samples", qos: .userInitiated)
    var inputClock: CMClock?
    var gate: CMTime?
    var movie: Movie?
    private var finalizing: AVAssetWriter?
    var buffered: [CMSampleBuffer] = []
    var selected: ObjectIdentifier?
    var failed: (@Sendable (Error) -> Void)?

    func reset() {
        gate = nil
        buffered.removeAll()
        selected = nil
        failed = nil
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        if let gate { send(sample, since: gate) }
    }

    private func send(_ sample: CMSampleBuffer, since gate: CMTime) {
        guard let clock = inputClock, let description = sample.formatDescription,
              let format = CMAudioFormatDescriptionGetStreamBasicDescription(description) else { return }
        let pts = CMSyncConvertTime(sample.presentationTimeStamp, from: clock, to: CMClockGetHostTimeClock())
        let rate = format.pointee.mSampleRate
        guard pts.isNumeric, rate > 0 else { return }
        let offset = max(0, Int(ceil((gate - pts).seconds * rate)))
        guard offset < sample.numSamples else { return }
        var passing: CMSampleBuffer? = sample
        if offset > 0, CMSampleBufferCopySampleBufferForRange(
            allocator: nil, sampleBuffer: sample, sampleRange: CFRange(location: offset, length: sample.numSamples - offset),
            sampleBufferOut: &passing
        ) != noErr { return }
        guard let passing else { return }
        let duration = CMTime(value: 1, timescale: Int32(rate.rounded()))
        var timing = CMSampleTimingInfo(duration: duration,
                                        presentationTimeStamp: pts + CMTime(value: Int64(offset), timescale: duration.timescale),
                                        decodeTimeStamp: .invalid)
        var stamped: CMSampleBuffer?
        guard CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: passing, sampleTimingEntryCount: 1,
                                                   sampleTimingArray: &timing, sampleBufferOut: &stamped) == noErr,
              let stamped else { return }
        if let movie { movie.microphone(stamped); reportFailure() }
        else if buffered.count < 64 { buffered.append(stamped) }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        let id = ObjectIdentifier(stream)
        queue.async {
            guard id == self.selected else { return }
            self.movie?.error = error
            self.reportFailure()
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard ObjectIdentifier(stream) == selected, sample.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
              attachments.first?[.status] as? Int == SCFrameStatus.complete.rawValue,
              let image = sample.imageBuffer else { return }
        movie?.frame(image, at: sample.presentationTimeStamp)
        reportFailure()
    }

    func reportFailure() {
        if let error = movie?.error { failed?(error); failed = nil }
    }

    func close(at end: CMTime, discard: Bool) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            queue.async {
                self.reset()
                guard let movie = self.movie else { done.resume(); return }
                self.movie = nil
                do {
                    if discard { throw CancellationError() }
                    let tick = CMTime(value: 1, timescale: Settings().fps)
                    if let last = movie.lastVideo, let image = movie.finalImage, end - last > tick + tick {
                        movie.frame(image, at: end - tick)
                    }
                    try movie.finish(at: end)
                    let writer = movie.writer
                    self.finalizing = writer
                    writer.finishWriting {
                        self.queue.async {
                            guard let writer = self.finalizing else { return }
                            self.finalizing = nil
                            if writer.status == .completed { done.resume() }
                            else { done.resume(throwing: writer.error ?? CaptureError.writerFailed) }
                        }
                    }
                } catch {
                    if movie.writer.status == .writing { movie.writer.cancelWriting() }
                    if discard { done.resume() } else { done.resume(throwing: error) }
                }
            }
        }
    }
}

/// startRunning can block. Only control touches the capture session.
final class Microphone: @unchecked Sendable {
    private let session = AVCaptureSession()
    private let control = DispatchQueue(label: "screen.microphone", qos: .userInitiated)
    func prepare(_ sink: Samples, deviceID: String? = nil) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            control.async {
                do {
                    let preferred = deviceID.flatMap { AVCaptureDevice(uniqueID: $0) }
                    guard let device = preferred ?? AVCaptureDevice.default(for: .audio) else {
                        throw CaptureError.microphonePermission
                    }
                    if (self.session.inputs.first as? AVCaptureDeviceInput)?.device.uniqueID != device.uniqueID {
                        let input = try AVCaptureDeviceInput(device: device)
                        let output = AVCaptureAudioDataOutput()
                        let previous = self.session.inputs.first
                        self.session.beginConfiguration()
                        defer { self.session.commitConfiguration() }
                        if let previous { self.session.removeInput(previous) }
                        guard self.session.canAddInput(input),
                              !self.session.outputs.isEmpty || self.session.canAddOutput(output) else {
                            if let previous { self.session.addInput(previous) }
                            throw CaptureError.cannotAddInput
                        }
                        output.setSampleBufferDelegate(sink, queue: sink.queue)
                        self.session.addInput(input)
                        if self.session.outputs.isEmpty { self.session.addOutput(output) }
                    }
                    done.resume()
                } catch { done.resume(throwing: error) }
            }
        }
    }

    func start(_ sink: Samples) {
        control.async {
            if !self.session.isRunning { self.session.startRunning() }
            sink.queue.sync { sink.inputClock = self.session.synchronizationClock }
        }
    }

    func stop() {
        control.async { if self.session.isRunning { self.session.stopRunning() } }
    }
}
