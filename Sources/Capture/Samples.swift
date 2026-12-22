import os
import AVFoundation
import ScreenCaptureKit

/// All mutable fields, including the writer and converter, belong to queue.
/// The camera and screen delegates both deliver directly onto it.
final class Samples: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "screen.samples", qos: .userInitiated)
    var inputClock: CMClock?
    var gate: CMTime?
    var preparationError: Error?
    var audioGap = false
    var movie: Movie?
    var selected: ObjectIdentifier?
    var failed: (@Sendable (Error) -> Void)?

    // Both tracks use the chord as their origin. Audio can arrive before
    // the screenshot, even for the entire duration of a short recording.
    func open(at start: CMTime, url: URL, settings: Settings,
              audio: @escaping @Sendable ([Float], Double) -> Void) {
        do {
            let movie = try Movie(url: url, settings: settings, onAudio: audio)
            try movie.begin(start)
            self.movie = movie
            gate = start
        } catch {
            preparationError = error
        }
    }

    func reset() {
        gate = nil
        preparationError = nil
        audioGap = false
        selected = nil
        failed = nil
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        if let gate { send(sample, since: gate) }
    }

    private func send(_ sample: CMSampleBuffer, since gate: CMTime) {
        guard let clock = inputClock, let description = sample.formatDescription,
              let format = CMAudioFormatDescriptionGetStreamBasicDescription(description) else {
            audioGap = true
            return
        }
        let pts = CMSyncConvertTime(sample.presentationTimeStamp, from: clock, to: CMClockGetHostTimeClock())
        let rate = format.pointee.mSampleRate
        guard pts.isNumeric, rate > 0 else {
            audioGap = true
            return
        }
        let offset = max(0, Int(ceil((gate - pts).seconds * rate)))
        guard offset < sample.numSamples else { return }
        var passing: CMSampleBuffer? = sample
        if offset > 0, CMSampleBufferCopySampleBufferForRange(
            allocator: nil, sampleBuffer: sample, sampleRange: CFRange(location: offset, length: sample.numSamples - offset),
            sampleBufferOut: &passing
        ) != noErr {
            audioGap = true
            return
        }
        guard let passing else {
            audioGap = true
            return
        }
        let duration = CMTime(value: 1, timescale: Int32(rate.rounded()))
        var timing = CMSampleTimingInfo(duration: duration,
                                        presentationTimeStamp: pts + CMTime(value: Int64(offset), timescale: duration.timescale),
                                        decodeTimeStamp: .invalid)
        var stamped: CMSampleBuffer?
        guard CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: passing, sampleTimingEntryCount: 1,
                                                   sampleTimingArray: &timing, sampleBufferOut: &stamped) == noErr,
              let stamped else {
            audioGap = true
            return
        }
        movie?.microphone(stamped)
        reportFailure()
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        let id = ObjectIdentifier(stream)
        queue.async {
            guard id == self.selected else { return }
            Logger(subsystem: "dev.almanac.cysms", category: "take").error("Display stream code=\((error as NSError).code, privacy: .public)")
            self.failed?(CaptureError.streamStopped)
            self.failed = nil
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

    @MainActor func close(at end: CMTime, discard: Bool) async throws -> CaptureResult {
        try await captureDeadline("finish movie") { pending in
            queue.async {
                if self.audioGap { self.movie?.speechGap = true }
                self.reset()
                guard let movie = self.movie else {
                    pending.resolve(.failure(CaptureError.empty))
                    return
                }
                self.movie = nil
                if discard || movie.lastVideo == nil {
                    if movie.writer.status == .writing { movie.writer.cancelWriting() }
                    pending.resolve(discard ? .success(CaptureResult()) : .failure(CaptureError.empty))
                    return
                }
                do {
                    guard movie.writer.status == .writing else {
                        throw movie.writer.error ?? CaptureError.writerFailed
                    }
                    let tick = CMTime(value: 1, timescale: movie.settings.fps)
                    if let last = movie.lastVideo, let image = movie.finalImage, end - last > tick + tick {
                        movie.frame(image, at: end - tick)
                    }
                    try movie.finish(at: end)
                    let final = FinalMovie(movie)
                    final.writer.finishWriting {
                        if final.writer.status == .completed {
                            pending.resolve(.success(final.result))
                        } else {
                            pending.resolve(.failure(final.writer.error ?? CaptureError.writerFailed))
                        }
                    }
                } catch {
                    pending.resolve(.failure(error))
                }
            }
        }
    }
}

// One completion owns one writer, including after a deadline has fired.
private final class FinalMovie: @unchecked Sendable {
    let writer: AVAssetWriter
    let result: CaptureResult
    init(_ movie: Movie) {
        writer = movie.writer
        var info = CaptureResult()
        info.speechGap = movie.speechGap
        if movie.error != nil { info.interruption = "Screen recording stopped unexpectedly." }
        else if movie.lostAudio && movie.lastAudioEnd != nil {
            info.interruption = "The microphone stopped — check its connection."
        }
        if movie.lostAudio || movie.lastAudioEnd == nil {
            if let end = movie.lastAudioEnd, let origin = movie.origin {
                info.audioEndedAt = max(0, (end - origin).seconds)
            } else { info.audioEndedAt = 0 }
        }
        result = info
    }
}

/// startRunning can block. Only control touches the capture session.
final class Microphone: @unchecked Sendable {
    private let session = AVCaptureSession()
    private var observers = [NSObjectProtocol]()

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }

    private func observe(_ device: AVCaptureDevice, sink: Samples) {
        let center = NotificationCenter.default
        for observer in observers { center.removeObserver(observer) }
        observers = [AVCaptureDevice.wasDisconnectedNotification, AVCaptureSession.runtimeErrorNotification,
                     AVCaptureSession.wasInterruptedNotification].map { name in
            let object: AnyObject = name == AVCaptureDevice.wasDisconnectedNotification ? device : session
            return center.addObserver(forName: name, object: object, queue: nil) { [weak sink] _ in
                guard let sink else { return }
                sink.queue.async {
                    if sink.gate != nil { sink.movie?.lostAudio = true }
                }
            }
        }
    }
    private let control = DispatchQueue(label: "screen.microphone", qos: .userInitiated)
    func prepare(_ sink: Samples, deviceID: String? = nil) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            control.async {
                do {
                    let preferred = deviceID.flatMap { AVCaptureDevice(uniqueID: $0) }
                    guard let device = preferred ?? AVCaptureDevice.default(for: .audio) else {
                        throw CaptureError.microphonePermission
                    }
                    self.observe(device, sink: sink)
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
