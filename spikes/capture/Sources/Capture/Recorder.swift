import AVFoundation
import CoreGraphics
import ScreenCaptureKit

/// Lifecycle calls belong to the main actor. One serial queue owns sample handling.
@MainActor public final class Recorder {
    public let settings: Settings
    private static let black = CGColor(gray: 0, alpha: 1)
    private nonisolated let output = StreamOutput()
    private var stream: SCStream?
    private var comparisonStream: SCStream?
    private var preparedDisplay: CGDirectDisplayID?
    private var content: SCShareableContent?
    private var excluded: Set<CGWindowID> = []
    private var movie: Movie?
    private var native: NativeOutput?
    private var streaming = false
    private var busy = false
    private var switching = false
    private var stopping = false
    private var activation: Task<Void, Error>?
    /// Called on the sample queue. Hand off promptly to the speech worker.
    public var onMicrophonePCM: ((AVAudioPCMBuffer, CMTime) -> Void)?
    public private(set) var frameTimes: [Double] = []
    public private(set) var stats = Stats()

    public init(settings: Settings) { self.settings = settings }

    public func prepare(displayID: CGDirectDisplayID? = nil, excluding windows: Set<CGWindowID> = []) async throws {
        guard !busy, !stopping, movie == nil, !streaming else { throw CaptureError.busy }
        busy = true
        defer { busy = false }
        guard [720, 1080].contains(settings.height), [15, 30, 60].contains(settings.fps) else {
            throw CaptureError.unsupportedSettings
        }
        guard CGPreflightScreenCaptureAccess() else { throw CaptureError.screenPermission }
        if (settings.microphone || settings.externalMicrophone), AVCaptureDevice.authorizationStatus(for: .audio) != .authorized {
            throw CaptureError.microphonePermission
        }
        stream = nil
        comparisonStream = nil
        preparedDisplay = nil
        let content = try await shareableContent(onScreenOnly: windows.isEmpty)
        self.content = content
        excluded = windows
        let id = displayID ?? Self.pointerDisplay()
        stream = try makeStream(id, content: content)
        preparedDisplay = id
        if let comparison = settings.comparisonDisplay {
            guard comparison != id, !settings.microphone else { throw CaptureError.unsupportedSettings }
            comparisonStream = try makeStream(comparison, content: content)
        }
    }

    private func makeStream(_ id: CGDirectDisplayID, content: SCShareableContent) throws -> SCStream {
        let filter = try makeFilter(id, content: content)
        let config = SCStreamConfiguration()
        if settings.scale != "stream", let mode = CGDisplayCopyDisplayMode(id) {
            config.width = mode.pixelWidth
            config.height = mode.pixelHeight
        } else {
            config.width = settings.width
            config.height = settings.height
        }
        config.minimumFrameInterval = CMTime(value: 1, timescale: settings.fps)
        config.queueDepth = 4
        config.pixelFormat = settings.sourcePixelFormat
        config.colorSpaceName = settings.captureColorSpace.name ?? CGColorSpace.itur_709
        config.scalesToFit = true
        config.preservesAspectRatio = true
        config.backgroundColor = Self.black
        config.showsCursor = settings.showsCursor
        config.showMouseClicks = settings.clicks
        config.captureMicrophone = settings.microphone
        config.microphoneCaptureDeviceID = settings.microphoneID
        let stream = SCStream(filter: filter, configuration: config, delegate: output)
        try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: output.queue)
        if settings.microphone {
            try stream.addStreamOutput(output, type: .microphone, sampleHandlerQueue: output.queue)
        }
        return stream
    }

    /// Benchmark only. An active stream acquires screen frames during the lead-in.
    public func warm() async throws {
        guard !busy, !streaming, comparisonStream == nil, let stream else { throw CaptureError.busy }
        busy = true
        defer { busy = false }
        try await stream.activate()
        streaming = true
    }

    public func start(in root: URL, since keyDown: UInt64 = DispatchTime.now().uptimeNanoseconds,
                      displayID: CGDirectDisplayID? = nil, systemWriter: Bool = false,
                      experimentalFirstFrame: CVPixelBuffer? = nil,
                      externalGate: CMTime? = nil, writerReady: (() -> Void)? = nil) async throws {
        guard !busy, !stopping, movie == nil, native == nil else { throw CaptureError.busy }
        guard !systemWriter || comparisonStream == nil else { throw CaptureError.unsupportedSettings }
        if let displayID, displayID != preparedDisplay {
            guard !streaming, comparisonStream == nil, let content else { throw CaptureError.busy }
            stream = try makeStream(displayID, content: content)
            preparedDisplay = displayID
        }
        guard let stream else { throw CaptureError.notRecording }
        busy = true
        defer { busy = false }
        let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("recording.mp4")
        do {
            if systemWriter {
                let native = NativeOutput(url: url, hevc: settings.hevc)
                try stream.addRecordingOutput(native.recording)
                self.native = native
            } else {
                let movie = try Movie(url: url, settings: settings, realtime: true)
                movie.onMicrophonePCM = onMicrophonePCM
                self.movie = movie
            }
            output.queue.sync {
                output.movie = movie
                output.selectedStream = ObjectIdentifier(stream)
                output.started = keyDown
                output.acceptAfter = externalGate ?? CMClockGetTime(CMClockGetHostTimeClock())
                output.failure = nil
                output.firstFrame = nil
                output.accepting = true
                output.firstMic = nil
                output.latestFrame = nil
                output.frameTimes.removeAll(keepingCapacity: true)
                output.collectFrameTimes = settings.collectFrameTimes
                if let experimentalFirstFrame, let movie {
                    movie.frame(experimentalFirstFrame, at: output.acceptAfter, start: keyDown)
                }
            }
            writerReady?()
            if !streaming {
                let secondary = comparisonStream
                let activation = Task {
                    if let secondary {
                        async let first: Void = stream.activate()
                        async let second: Void = secondary.activate()
                        _ = try await (first, second)
                    } else {
                        try await stream.activate()
                    }
                }
                self.activation = activation
                defer { self.activation = nil }
                try await activation.value
                streaming = true
            }
        } catch {
            if let native { try? stream.removeRecordingOutput(native.recording) }
            if let secondary = comparisonStream {
                async let first: Void? = try? stream.deactivate()
                async let second: Void? = try? secondary.deactivate()
                _ = await (first, second)
            }
            output.queue.sync { output.movie = nil }
            movie?.discard()
            movie = nil
            native = nil
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    /// The caller supplies microphone PTS converted to the CoreMedia host clock.
    public nonisolated func appendExternalMicrophone(_ sample: CMSampleBuffer) {
        let packet = ImmutableAudioPacket(sample: sample)
        output.queue.async { [output] in
            guard output.accepting, packet.sample.presentationTimeStamp >= output.acceptAfter else { return }
            output.movie?.microphone(packet.sample, start: output.started)
        }
    }

    public func switchDisplay(to id: CGDirectDisplayID) async throws -> (updateMs: Double, frameGapMs: Double?) {
        guard !busy, !stopping, streaming, let stream, let content else { throw CaptureError.notRecording }
        guard !switching else { throw CaptureError.busy }
        switching = true
        defer { switching = false }
        let before = output.queue.sync { output.latestFrame }
        let start = DispatchTime.now().uptimeNanoseconds
        let after: CMTime
        if let comparisonStream {
            let destination: SCStream
            if id == preparedDisplay { destination = stream }
            else if id == settings.comparisonDisplay { destination = comparisonStream }
            else { throw CaptureError.displayMissing }
            after = output.queue.sync {
                output.selectedStream = ObjectIdentifier(destination)
                let now = CMClockGetTime(CMClockGetHostTimeClock())
                output.acceptAfter = now
                return now
            }
        } else {
            let filter = try makeFilter(id, content: content)
            try await stream.replaceFilter(filter)
            after = CMClockGetTime(CMClockGetHostTimeClock())
        }
        let update = ms(since: start)
        // The acknowledgement is an API boundary. This metric is not proof of pixel provenance.
        for _ in 0..<100 {
            guard !busy, !stopping, self.stream === stream else { return (update, nil) }
            if let latest = output.queue.sync(execute: { output.latestFrame }), latest >= after {
                return (update, before.map { (latest - $0).seconds * 1_000 })
            }
            try await Task.sleep(for: .milliseconds(2))
        }
        return (update, nil)
    }

    public func stop(minimumDuration: Double = 0.15) async throws -> URL {
        let stop = DispatchTime.now().uptimeNanoseconds
        let end = CMClockGetTime(CMClockGetHostTimeClock())
        guard !stopping, !busy || activation != nil, let stream, movie != nil || native != nil else {
            throw CaptureError.notRecording
        }
        stopping = true
        let movie = self.movie
        let native = self.native
        defer {
            self.movie = nil
            self.native = nil
            streaming = false
            self.stream = nil
            self.comparisonStream = nil
            stopping = false
        }
        let state = output.queue.sync {
            output.movie = nil
            output.accepting = false
            return (output.failure, output.firstFrame, output.firstMic, output.frameTimes)
        }
        frameTimes = state.3
        var captureFailure = state.0
        do {
            try await activation?.value
            if let comparisonStream {
                async let first: Void = stream.deactivate()
                async let second: Void = comparisonStream.deactivate()
                _ = try await (first, second)
            } else {
                try await stream.deactivate()
            }
        } catch { captureFailure = captureFailure ?? error }
        let captureMs = ms(since: stop)
        do {
            let finish = DispatchTime.now().uptimeNanoseconds
            let url: URL
            if let native {
                if let captureFailure { throw captureFailure }
                try await native.finished()
                url = native.url
                stats = Stats(firstFrameMs: state.1, firstMicrophoneMs: state.2)
            } else if let movie {
                if let captureFailure { throw captureFailure }
                guard let origin = movie.origin, (end - origin).seconds >= minimumDuration else {
                    throw CaptureError.empty
                }
                let tick = CMTime(value: 1, timescale: settings.fps)
                if let last = movie.lastVideo, let image = movie.finalImage, end - last > tick + tick {
                    movie.frame(image, at: end - tick, start: stop)
                }
                url = try await movie.finish(at: end)
                stats = movie.stats
            } else { throw CaptureError.notRecording }
            stats.stopCaptureMs = captureMs
            stats.finalizeMs = ms(since: finish)
            stats.stopMs = ms(since: stop)
            return url
        } catch {
            movie?.discard()
            if let native { try? FileManager.default.removeItem(at: native.url.deletingLastPathComponent()) }
            throw error
        }
    }

    public static func pointerDisplay() -> CGDirectDisplayID {
        guard let point = CGEvent(source: nil)?.location else { return CGMainDisplayID() }
        var id: CGDirectDisplayID = 0
        var count: UInt32 = 0
        guard CGGetDisplaysWithPoint(point, 1, &id, &count) == .success, count > 0 else {
            return CGMainDisplayID()
        }
        return id
    }

    private func makeFilter(_ id: CGDirectDisplayID, content: SCShareableContent) throws -> SCContentFilter {
        guard let display = content.displays.first(where: { $0.displayID == id }) else {
            throw CaptureError.displayMissing
        }
        return SCContentFilter(display: display, excludingWindows: content.windows.filter { excluded.contains($0.windowID) })
    }
}

// The source creates a fresh timestamped buffer and hands it off without retaining
// a mutable reference. The serial writer queue is its only consumer.
private struct ImmutableAudioPacket: @unchecked Sendable {
    let sample: CMSampleBuffer
}

private final class StreamOutput: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "capture.samples")
    var movie: Movie?
    var started: UInt64 = 0
    var accepting = false
    var selectedStream: ObjectIdentifier?
    var acceptAfter: CMTime = .positiveInfinity
    var failure: Error?
    var firstFrame: Double?
    var firstMic: Double?
    var latestFrame: CMTime?
    var frameTimes: [Double] = []
    var collectFrameTimes = false

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        queue.async { self.failure = error }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        let pts = sample.presentationTimeStamp
        guard accepting, ObjectIdentifier(stream) == selectedStream, sample.isValid, pts.isNumeric, pts >= acceptAfter else { return }
        if type == .microphone {
            if firstMic == nil { firstMic = ms(since: started) }
            movie?.microphone(sample, start: started)
            return
        }
        guard type == .screen,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let status = attachments.first?[.status] as? Int else { return }
        if status == SCFrameStatus.idle.rawValue { movie?.stats.idleFrames += 1 }
        guard status == SCFrameStatus.complete.rawValue, let image = sample.imageBuffer else { return }
        if firstFrame == nil { firstFrame = ms(since: started) }
        latestFrame = pts
        if collectFrameTimes { frameTimes.append(pts.seconds) }
        movie?.frame(image, at: pts, start: started)
        if movie?.lastVideo == pts { movie?.finalImage = image }
    }
}

private final class NativeOutput: NSObject, SCRecordingOutputDelegate {
    let url: URL
    private let hevc: Bool
    private let lock = NSLock()
    private var result: Result<Void, Error>?
    private var waiter: CheckedContinuation<Void, Error>?

    init(url: URL, hevc: Bool) {
        self.url = url
        self.hevc = hevc
    }

    lazy var recording: SCRecordingOutput = {
        let config = SCRecordingOutputConfiguration()
        config.outputURL = url
        config.videoCodecType = hevc ? .hevc : .h264
        config.outputFileType = .mp4
        return SCRecordingOutput(configuration: config, delegate: self)
    }()

    func finished() async throws {
        try await withCheckedThrowingContinuation { continuation in
            lock.lock()
            if let result {
                lock.unlock()
                continuation.resume(with: result)
            } else {
                waiter = continuation
                lock.unlock()
                DispatchQueue.global().asyncAfter(deadline: .now() + 8) { [weak self] in
                    self?.complete(.failure(CaptureError.captureTimeout("finish system recording")))
                }
            }
        }
    }

    private func complete(_ result: Result<Void, Error>) {
        lock.lock()
        guard self.result == nil else { lock.unlock(); return }
        self.result = result
        let waiter = self.waiter
        self.waiter = nil
        lock.unlock()
        waiter?.resume(with: result)
    }

    func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {}
    func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) { complete(.success(())) }
    func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) { complete(.failure(error)) }
}
