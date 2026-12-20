import AppKit
import AVFoundation
import Capture
import Recording
import Shortcut
import Transcription

@MainActor final class Coordinator {
    let indicator = Indicator()
    let recorder = Recorder()
    let engine: any TranscriptionEngine = AppleSpeech()
    private(set) var phase = Phase.idle
    private var trace = Trace(start: 0)
    private var date = Date()
    private let pointer = PointerSampler()
    private var operation: Task<Void, Never>?
    private var pending: Writer?
    private var audio: AsyncStream<AudioChunk>.Continuation?
    private var speech: Task<Transcription.Transcript?, Never>?
    private var issue: Error?
    private var switching: Task<Void, Never>?
    private var desiredDisplay: UInt32?
    private var copied: Task<Void, Never>?
    private var ready = false
    private var generation = 0
    var root = Library.root
    var clipboard = NSPasteboard.general
    var report: ((String) -> Void)?
    lazy var shortcut = ShortcutMonitor { [weak self] event, time in
        DispatchQueue.main.async { self?.handle(event, at: time) }
    }

    func mount() {
        indicator.mount()
        indicator.onDisplay = { [weak self] id in self?.move(to: id) }
        indicator.onStop = { [weak self] in self?.stopLocked() }
        shortcut.onInput = { [weak self] input in
            DispatchQueue.main.async { self?.input(input) }
        }
    }

    func prepare() async throws {
        ready = false
        try? await engine.prepare(locale: .current, vocabulary: [])
        try await recorder.prepare(display: indicator.display, excluding: indicator.excluded)
        ready = true
    }

    private func move(to id: UInt32) {
        guard phase.live else { return }
        shortcut.stopRegion = indicator.stopRegion
        desiredDisplay = id
        guard switching == nil, operation == nil else { return }
        switching = Task {
            defer { switching = nil }
            while phase.live, let id = desiredDisplay {
                desiredDisplay = nil
                do { try await recorder.switchDisplay(to: id) }
                catch { fail(error); return }
            }
        }
    }

    private func input(_ input: ShortcutMonitor.Input) {
        if [.mouseMoved, .leftMouseDragged, .rightMouseDragged].contains(input.type) {
            indicator.follow()
        }
        guard phase.live else { return }
        let drawing = phase != .locked
        trace.add(input, display: indicator.display, drawing: drawing)
        if drawing && [.leftMouseDown, .leftMouseDragged].contains(input.type) {
            indicator.draw(CGPoint(x: input.location.x, y: CGDisplayBounds(CGMainDisplayID()).height - input.location.y),
                           begins: input.type == .leftMouseDown)
        }
    }

    func handle(_ event: ShortcutEvent, at time: UInt64 = DispatchTime.now().uptimeNanoseconds) {
        guard ready else { return }
        if phase == .finishing && event == .down { shortcut.interrupt(); return }
        if event == .warm {
            if phase == .idle || phase == .copied { recorder.warm() }
            return
        }
        guard phase.accept(.shortcut(event)) else { return }
        switch event {
        case .down:
            copied?.cancel()
            generation += 1
            date = Date()
            trace = Trace(start: time)
            indicator.follow()
            indicator.show(.recording)
            pointer.start { [weak self] in
                guard let self else { return }
                self.trace.sample(display: self.indicator.display)
            }
            let display = indicator.display
            operation = Task { await begin(display: display) }
        case .lock:
            indicator.show(.locked)
            shortcut.stopRegion = indicator.stopRegion
        case .up, .cancel:
            shortcut.stopRegion = nil
            recorder.seal()
            if event == .cancel { speech?.cancel() }
            recorder.finishAudio { [audio] in audio?.finish() }
            pointer.stop()
            indicator.show(.idle)
            let start = operation
            Task {
                await start?.value
                await switching?.value
                await end(time, cancel: event == .cancel)
            }
        case .warm: break
        }
    }

    private func begin(display: UInt32) async {
        defer {
            operation = nil
            if let desiredDisplay { move(to: desiredDisplay) }
        }
        do {
            guard phase.live else { throw CancellationError() }
            let writer = try Writer(root: root)
            pending = writer
            let (stream, feed) = AsyncStream.makeStream(of: AudioChunk.self, bufferingPolicy: .bufferingOldest(256))
            audio = feed
            let generation = generation
            speech = Task { [engine] in
                guard let session = try? await engine.start() else { return nil }
                for await chunk in stream {
                    if Task.isCancelled { await session.cancel(); return nil }
                    await session.append(chunk)
                }
                if Task.isCancelled { await session.cancel(); return nil }
                return try? await session.finish()
            }
            try await recorder.start(url: writer.movie, display: display, at: clock(trace.start)) {
                [weak self] samples, offset in
                feed.yield(AudioChunk(samples: samples, startTime: offset))
                let gain = min(1, Double(samples.reduce(Float.zero) { max($0, abs($1)) }) * 8)
                DispatchQueue.main.async {
                    guard let self, self.generation == generation else { return }
                    self.indicator.level = max(gain, self.indicator.level * 0.82)
                }
            } failed: { [weak self] error in
                DispatchQueue.main.async {
                    guard let self, self.generation == generation else { return }
                    self.fail(error)
                }
            }
            _ = phase.accept(.started)
        } catch { fail(error) }
    }

    private func clock(_ nanos: UInt64) -> CMTime {
        CMTime(value: Int64(nanos), timescale: 1_000_000_000)
    }

    private func fail(_ error: Error) {
        issue = error
        if phase.live {
            shortcut.interrupt()
            handle(.cancel)
        }
    }

    private func stopLocked() {
        guard phase == .locked else { return }
        handle(.up)
        shortcut.interrupt()
    }

    private func end(_ time: UInt64, cancel: Bool) async {
        defer {
            pending = nil
            audio = nil
            speech = nil
            issue = nil
            desiredDisplay = nil
            trace = Trace(start: 0)
        }
        do {
            if cancel || issue != nil { speech?.cancel() }
            if let pending {
                do { try await recorder.stop(at: clock(time), discard: cancel || issue != nil) }
                catch { if issue == nil { throw error } }
                audio?.finish()
                if let issue { throw issue }
                if cancel { throw CancellationError() }
                let transcript = await speech?.value
                let text = transcript?.text ?? ""
                let words = transcript?.words.map { Word(text: $0.text, start: $0.start, end: $0.end) } ?? []
                let settings = recorder.settings
                let data = Recording(manifest: Manifest(date: date, duration: trace.seconds(time),
                                                        width: settings.width, height: settings.height),
                                     transcript: .init(text: text, words: words), events: trace.events)
                let folder = try await Task.detached { try pending.publish(data) }.value
                self.pending = nil
                clipboard.clearContents()
                guard clipboard.setString(Library.paste(text, folder: folder), forType: .string) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                _ = phase.accept(.published)
                indicator.show(.copied)
                report?("copied")
                copied = Task {
                    do { try await Task.sleep(for: .seconds(1.6)) } catch { return }
                    if phase.accept(.reset) { indicator.show(.idle) }
                }
            } else { throw issue ?? CaptureError.notRecording }
        } catch {
            speech?.cancel()
            audio?.finish()
            if let pending {
                do { try pending.discard() } catch { show(error) }
            }
            _ = phase.accept(.reset)
            if error is CancellationError { report?("cancelled") }
            else { show(error) }
        }
    }

    func show(_ error: Error) {
        if let report { report("error \(error)"); return }
        let alert = NSAlert()
        alert.messageText = "Couldn’t complete the recording"
        alert.informativeText = "\(error.localizedDescription) Check screen and microphone access and available disk space."
        alert.runModal()
    }
}
