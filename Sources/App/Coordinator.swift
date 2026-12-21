import AppKit
import AVFoundation
import Capture
import Recording
import struct Recording.Transcript
import Shortcut
import Transcription

@MainActor final class Coordinator {
    let indicator = Indicator()
    let recorder = Recorder()
    private(set) var phase = Phase.idle
    private var trace = Trace(start: 0)
    private var date = Date()
    private let pointer = PointerSampler()
    private var operation: Task<Void, Never>?
    private var pending: Writer?
    private var audio: AsyncStream<AudioChunk>.Continuation?
    private var firstFn: Date?
    private var flow: WisprFlow?
    private var paste: RecordingPaste?
    private(set) var transcribing = false {
        didSet { if transcribing != oldValue { onTranscribing?(transcribing) } }
    }
    var onTranscribing: ((Bool) -> Void)?
    private var speech: Task<Dictation.Result, Never>?
    private var issue: String?
    private var dropped = false
    private var quitting = false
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
    } {
        didSet { bindShortcut() }
    }

    private func bindShortcut() {
        shortcut.filterPaste = WisprFlow.filterPaste
        shortcut.onFunctionDown = WisprFlow.nextGesture
        shortcut.canStart = { [weak self] in
            guard let self else { return false }
            guard ready, !quitting, phase.acceptsRecording, recorder.available else {
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    if phase == .finishing { indicator.show(.finishing) }
                    else if !recorder.available { show(CaptureError.busy) }
                }
                return false
            }
            return true
        }
        shortcut.onInterruption = { [weak self] reason in
            DispatchQueue.main.async { self?.interrupt(reason) }
        }
    }

    func mount() {
        bindShortcut()
        indicator.mount()
        indicator.onDisplay = { [weak self] id in self?.move(to: id) }
        indicator.onStop = { [weak self] in self?.stopLocked() }
        shortcut.onInput = { [weak self] input in
            DispatchQueue.main.async { self?.input(input) }
        }
    }

    func prepare() async throws {
        ready = false
        try await recorder.prepare(display: indicator.display, excluding: indicator.excluded)
        Task {
            do { try await Dictation.apple.prepare(locale: .current, vocabulary: []) }
            catch { NSLog("Apple speech preparation: %@", error.localizedDescription) }
        }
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
        if event == .down && (quitting || !recorder.available) { return }
        if event == .warm {
            if phase == .idle || phase == .copied {
                let now = DispatchTime.now().uptimeNanoseconds
                firstFn = Date().addingTimeInterval(-Double(now - min(now, time)) / 1e9)
                if Dictation.Choice.selected == .apple { recorder.warm() }
            }
            return
        }
        guard phase.accept(.shortcut(event)) else { return }
        switch event {
        case .down:
            dropped = false
            copied?.cancel()
            flow = Dictation.Choice.selected == .wispr ? WisprFlow(firstFn: firstFn) : nil
            firstFn = nil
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
            flow?.lock()
            indicator.show(.locked)
            shortcut.stopRegion = indicator.stopRegion
        case .up, .cancel:
            transcribing = event == .up
            if transcribing { paste = RecordingPaste(clipboard) }
            shortcut.stopRegion = nil
            recorder.seal()
            if event == .cancel { speech?.cancel() }
            recorder.finishAudio { [audio] in audio?.finish() }
            pointer.stop()
            indicator.show(event == .cancel ? .idle : .finishing)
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
            speech = Task { [flow] in await Dictation.record(stream, primary: flow, local: Dictation.apple) }
            try await recorder.start(url: writer.movie, display: display, at: clock(trace.start)) {
                [weak self] samples, offset in
                let gap: Bool
                if case .dropped = feed.yield(AudioChunk(samples: samples, startTime: offset)) {
                    gap = true
                } else { gap = false }
                let gain = min(1, Double(samples.reduce(Float.zero) { max($0, abs($1)) }) * 8)
                DispatchQueue.main.async {
                    guard let self, self.generation == generation else { return }
                    if gap { self.dropped = true }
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
        NSLog("Screen capture: %@", error.localizedDescription)
        interrupt((error as? CaptureError)?.errorDescription ?? "Screen recording stopped unexpectedly.")
    }

    func interrupt(_ reason: String) {
        guard phase.live || phase == .finishing else { return }
        issue = issue ?? reason
        if phase.live {
            handle(.up)
            shortcut.interrupt()
        }
    }

    func terminate() async {
        quitting = true
        interrupt("The app quit during recording.")
        let deadline = ContinuousClock.now + .seconds(12)
        while phase == .finishing && .now < deadline {
            do { try await Task.sleep(for: .milliseconds(25)) }
            catch { return }
        }
    }

    private func stopLocked() {
        guard phase == .locked else { return }
        handle(.up)
        shortcut.interrupt()
    }

    private func published(notice: String?, savedOnly: Bool = false) {
        transcribing = false
        _ = phase.accept(.published)
        indicator.show(.copied, notice: notice, savedOnly: savedOnly)
        if let notice { report?(notice) }
        if !savedOnly { report?("copied") }
        copied = Task {
            do { try await Task.sleep(for: .seconds(notice == nil ? 1.6 : 4)) }
            catch { return }
            if phase.accept(.reset) { indicator.show(.idle) }
        }
    }

    private func end(_ time: UInt64, cancel: Bool) async {
        defer {
            pending = nil
            audio = nil
            speech = nil
            flow = nil
            paste = nil
            transcribing = false
            issue = nil
            desiredDisplay = nil
            trace = Trace(start: 0)
        }
        var take = Take.recording
        var notice: String?
        do {
            guard let pending else {
                if cancel { throw CancellationError() }
                throw CaptureError.notRecording
            }
            var transcript = Transcript(text: "", words: [], issue: "Dictation did not start.")
            var timings: Task<[Word], Never>?
            let folder = try await take.finish(cancel: cancel, stop: { discard in
                do { return try await recorder.stop(at: clock(time), discard: discard) }
                catch {
                    guard !discard else { throw error }
                    return try await Take.playableRemainder(pending.movie, after: error)
                }
            }, discard: pending.discard) { capture in
                audio?.finish()
                if let speech {
                    let result = await speech.value
                    transcript = result.transcript
                    timings = result.timings
                }
                let settings = recorder.settings
                var manifest = Manifest(date: date, duration: capture.recoveredDuration ?? trace.seconds(time),
                                        width: settings.width, height: settings.height)
                manifest.interruption = issue ?? capture.interruption
                manifest.audioEndedAt = capture.audioEndedAt
                if dropped || capture.speechGap || capture.audioEndedAt != nil {
                    transcript.partial = true
                }
                manifest.partial = transcript.partial
                if let reason = transcript.issue {
                    NSLog("Transcription: %@", reason)
                    if transcript.engine == nil { report?("transcription \(reason)") }
                }
                if flow != nil && transcript.engine == "apple-local" {
                    notice = transcript.issue
                    if transcript.partial == true { notice = (notice ?? "") + " Some audio is missing." }
                }
                else if manifest.interruption != nil { notice = "Interrupted" }
                else if transcript.partial == true { notice = "Partial" }
                else if transcript.engine == nil { notice = "No speech" }
                let data = Recording(manifest: manifest, transcript: transcript, events: trace.events)
                return try await Task.detached { try pending.publish(data) }.value
            }
            guard let folder else { throw CancellationError() }
            let result = Dictation.Result(transcript: transcript, timings: timings)
            defer {
                Task.detached(priority: .utility) {
                    do {
                        try await result.finalize(in: folder)
                        try await Index.build(folder)
                    } catch { NSLog("Recording timings or index: %@", error.localizedDescription) }
                }
            }
            try (paste ?? RecordingPaste(clipboard)).publish(Library.paste(transcript.text, folder: folder),
                dictation: transcript.text, attemptedAt: flow?.attemptedAt, flow: flow)
            published(notice: notice)
        } catch {
            speech?.cancel()
            audio?.finish()
            _ = await speech?.value
            if error is RecordingPaste.Failure {
                published(notice: notice, savedOnly: true)
            } else {
                _ = phase.accept(.reset)
                indicator.show(.idle)
            }
            if cancel && error is CancellationError { report?("cancelled") }
            else if quitting { NSLog("Recording shutdown: %@", error.localizedDescription) }
            else if let pending, FileManager.default.fileExists(atPath: pending.movie.path) {
                show(error, retained: pending.movie)
            } else { show(error) }
        }
    }

    func show(_ error: Error, retained: URL? = nil) {
        if let report { report("error \(error)"); return }
        let alert = NSAlert()
        if error is RecordingPaste.Failure {
            alert.messageText = "Recording saved"
            alert.informativeText = error.localizedDescription
            alert.runModal()
            return
        }
        if let retained {
            alert.messageText = "The unfinished video was kept"
            alert.informativeText = "Free some disk space and reopen the app to retry recovery.\n\n" + retained.path
            alert.addButton(withTitle: "OK")
            alert.addButton(withTitle: "Show in Finder")
            if alert.runModal() == .alertSecondButtonReturn {
                NSWorkspace.shared.activateFileViewerSelecting([retained])
            }
            return
        }
        alert.messageText = "Couldn’t complete the recording"
        alert.informativeText = "\(error.localizedDescription) Check screen and microphone access and available disk space."
        alert.runModal()
    }
}
