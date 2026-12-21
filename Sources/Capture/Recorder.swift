import os
import AVFoundation
@preconcurrency import ScreenCaptureKit

/// Screenshot ownership passes once from the framework to the sample queue.
private struct Snapshot: @unchecked Sendable { let image: CVPixelBuffer }

public struct CaptureResult: Sendable {
    public var interruption: String?
    public var recoveredDuration: Double?
    public var audioEndedAt: Double?
    public var speechGap = false
    public init() {}
}

@MainActor public final class Recorder {
    public private(set) var shutdown: Task<String?, Never>?
    public private(set) var available = true
    public private(set) var settings = Settings()
    private var revision = 0
    private let samples = Samples()
    private let microphone = Microphone()
    private var content: SCShareableContent?
    private var excluded = Set<CGWindowID>()
    private var stream: SCStream?
    private var filter: SCContentFilter?
    private var configuration: SCStreamConfiguration?
    private var display: CGDirectDisplayID?
    private var busy = false
    private var active = false
    private var ended = false
    private var warming: Task<Void, Never>?
    public init() {}

    // A later edit supersedes an earlier one, even if it restores the current value.
    public func apply(_ new: Settings) async throws {
        guard available else { throw CaptureError.busy }
        revision += 1
        let request = revision
        guard new != settings else { return }
        while busy || active {
            try await Task.sleep(for: .milliseconds(25))
            guard request == revision else { return }
        }
        guard new != settings else { return }
        guard let display, content != nil else { settings = new; return }
        busy = true
        defer { busy = false }
        let old = settings
        settings = new
        do {
            try configure(display)
            if old.microphone != new.microphone {
                warming?.cancel()
                warming = nil
                microphone.stop()
                try await microphone.prepare(samples, deviceID: new.microphone)
            }
        } catch {
            settings = old
            stream = nil
            throw error
        }
    }

    public func prepare(display: CGDirectDisplayID, excluding windows: Set<CGWindowID>) async throws {
        _ = await shutdown?.value
        guard available, !busy, !active else { throw CaptureError.busy }
        busy = true
        defer { busy = false }
        guard CGPreflightScreenCaptureAccess() else { throw CaptureError.screenPermission }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            throw CaptureError.microphonePermission
        }
        try await microphone.prepare(samples, deviceID: settings.microphone)
        content = try await shareableContent(onScreenOnly: false)
        excluded = windows
        try configure(display)
    }

    private func makeFilter(_ id: CGDirectDisplayID) throws -> SCContentFilter {
        guard let content, let screen = content.displays.first(where: { $0.displayID == id }) else {
            throw CaptureError.displayMissing
        }
        return SCContentFilter(display: screen, excludingWindows: content.windows.filter { excluded.contains($0.windowID) })
    }

    private func configure(_ id: CGDirectDisplayID) throws {
        let filter = try makeFilter(id)
        let config = SCStreamConfiguration()
        config.width = settings.width
        config.height = settings.height
        config.minimumFrameInterval = CMTime(value: 1, timescale: settings.fps)
        config.queueDepth = 4
        config.pixelFormat = settings.sourcePixelFormat
        config.colorSpaceName = CGColorSpace.sRGB
        config.scalesToFit = true
        config.preservesAspectRatio = true
        config.showsCursor = false
        let stream = SCStream(filter: filter, configuration: config, delegate: samples)
        try stream.addStreamOutput(samples, type: .screen, sampleHandlerQueue: samples.queue)
        self.stream = stream
        self.filter = filter
        configuration = config
        display = id
    }

    public func warm() {
        guard available, !busy, !active, content != nil, warming == nil else { return }
        microphone.start(samples)
        warming = Task {
            do { try await Task.sleep(for: .milliseconds(260)) } catch { return }
            microphone.stop()
            warming = nil
        }
    }

    public func start(url: URL, display id: CGDirectDisplayID, at start: CMTime,
                      audio: @escaping @Sendable ([Float], Double) -> Void,
                      failed: @escaping @Sendable (Error) -> Void) async throws {
        guard available, !busy, !active else { throw CaptureError.busy }
        busy = true
        defer { busy = false }
        ended = false
        shutdown = nil
        if display != id || stream == nil { try configure(id) }
        guard let stream, let filter, let configuration else { throw CaptureError.notRecording }
        warming?.cancel()
        warming = nil
        let sink = samples
        let selected = ObjectIdentifier(stream)
        let settings = settings
        sink.queue.async {
            sink.gate = start
            sink.preparing = Result { try Movie(url: url, settings: settings, onAudio: audio) }
        }
        microphone.start(sink)
        do {
            let snapshot: Snapshot = try await captureDeadline("first frame") { pending in
                SCScreenshotManager.captureSampleBuffer(contentFilter: filter, configuration: configuration) { @Sendable sample, error in
                    if let image = sample?.imageBuffer { pending.resolve(.success(Snapshot(image: image))) }
                    else { pending.resolve(.failure(error ?? CaptureError.empty)) }
                }
            }
            try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
                sink.queue.async {
                    do {
                        guard let prepared = sink.preparing else { throw CaptureError.empty }
                        sink.preparing = nil
                        let movie = try prepared.get()
                        sink.movie = movie
                        sink.selected = selected
                        sink.failed = failed
                        movie.frame(snapshot.image, at: start)
                        for sample in sink.buffered { movie.microphone(sample) }
                        sink.buffered.removeAll()
                        if sink.disconnected { movie.lostAudio = true }
                        if let error = movie.error { throw error }
                        done.resume()
                    } catch { done.resume(throwing: error) }
                }
            }
            if ended { self.stream = nil }
            else { try await stream.activate() }
            active = true
        } catch {
            microphone.stop()
            // A first frame may already be writing. Only stop() may finalize it.
            active = true
            // activate() already stops a late success. Never reuse this stream.
            do { try stream.removeStreamOutput(sink, type: .screen) }
            catch { Logger(subsystem: "dev.almanac.cysms", category: "take").error("Display output removal code=\((error as NSError).code, privacy: .public)") }
            self.stream = nil
            throw error
        }
    }

    public func switchDisplay(to id: CGDirectDisplayID) async throws {
        guard active, !busy, let stream, display != id else { return }
        let filter = try makeFilter(id)
        try await stream.replaceFilter(filter)
        self.filter = filter
        display = id
    }

    /// Close the sample gate immediately, including during stream activation or a display switch.
    public func seal() {
        ended = true
        microphone.stop()
        samples.queue.async { [samples] in
            samples.gate = nil
            samples.selected = nil
        }
    }

    public func finishAudio(_ finish: @escaping @Sendable () -> Void) {
        samples.queue.async(execute: finish)
    }

    @discardableResult
    public func stop(at end: CMTime, discard: Bool) async throws -> CaptureResult {
        guard active, !busy else { throw CaptureError.notRecording }
        busy = true
        defer {
            active = false
            busy = false
        }
        microphone.stop()
        if let closing = stream {
            stream = nil
            retire {
                defer {
                    do { try closing.removeStreamOutput(self.samples, type: .screen) }
                    catch { Logger(subsystem: "dev.almanac.cysms", category: "take").error("Display output removal code=\((error as NSError).code, privacy: .public)") }
                }
                // deactivate uses the one-shot CaptureDeadline.
                try await closing.deactivate()
            }
        }
        return try await samples.close(at: end, discard: discard)
    }

    // Keep the outcome with this take even if the next stream is ready
    // before the writer completes. Only the main actor admits a new take.
    func retire(_ stop: @escaping @MainActor () async throws -> Void) {
        available = false
        shutdown = Task {
            defer { available = true }
            do {
                try await stop()
                return nil
            } catch {
                Logger(subsystem: "dev.almanac.cysms", category: "take").error("Display shutdown code=\((error as NSError).code, privacy: .public)")
                if let display {
                    do { try configure(display) }
                    catch { Logger(subsystem: "dev.almanac.cysms", category: "take").error("Display preparation code=\((error as NSError).code, privacy: .public)") }
                }
                if case CaptureError.captureTimeout = error {
                    return "Screen capture took too long to close."
                }
                return "Screen capture did not close normally."
            }
        }
    }
}
