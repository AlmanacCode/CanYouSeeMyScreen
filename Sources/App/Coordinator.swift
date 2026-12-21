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
    private var interruptions: [String] = []
    private var pendingManifests = 0
    var needsDrain: Bool { phase.live || phase == .finishing || pendingManifests > 0 }
    private var dropped = false
    private var quitting = false
    private var switching: Task<Void, Never>?
    private var desiredDisplay: UInt32?
    private var copied: Task<Void, Never>?
    private var ready = false
    private var generation = 0
    var root = Library.root
    var clipboard = NSPasteboard.general
    var report: ((TakeReport) -> Void)?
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
                    else if !recorder.available || !ready { unavailable() }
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
        guard ready else {
            if event == .down { unavailable() }
            return
        }
        if event == .down && (quitting || !recorder.available) {
            if !quitting { unavailable() }
            return
        }
        if event == .warm {
            if phase == .idle || phase == .copied {
                let now = DispatchTime.now().uptimeNanoseconds
                firstFn = Date().addingTimeInterval(-Double(now - min(now, time)) / 1e9)
                if Dictation.Choice.selected == .apple { recorder.warm() }
            }
            return
        }
        let wasLocked = phase == .locked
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
            let ending = TakeEnding(duration: trace.seconds(time), locked: wasLocked, cancelled: event == .cancel)
            transcribing = ending == .save
            if transcribing { paste = RecordingPaste(clipboard) }
            shortcut.stopRegion = nil
            recorder.seal()
            if ending != .save { speech?.cancel() }
            recorder.finishAudio { [audio] in audio?.finish() }
            pointer.stop()
            indicator.show(ending == .save ? .finishing : .idle)
            let start = operation
            Task {
                await start?.value
                await switching?.value
                await end(time, ending: ending)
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
        if !interruptions.contains(reason) { interruptions.append(reason) }
        if phase.live {
            handle(.up)
            shortcut.endGesture()
        }
    }

    func terminate() async {
        quitting = true
        interrupt("The app quit during recording.")
        let deadline = ContinuousClock.now + .seconds(12)
        while needsDrain && .now < deadline {
            do { try await Task.sleep(for: .milliseconds(25)) }
            catch { return }
        }
    }

    private func stopLocked() {
        guard phase == .locked else { return }
        handle(.up)
        shortcut.endGesture()
    }

    private func unavailable() {
        guard phase.acceptsRecording else { return }
        copied?.cancel()
        indicator.show(.unavailable, notice: recorder.available
            ? "Can’t start recording — check Screen Recording access."
            : "Screen capture is closing — try again in a few seconds.")
        copied = Task {
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            if phase.acceptsRecording {
                _ = phase.accept(.reset)
                indicator.show(.idle)
            }
        }
    }

    private func published(_ outcome: TakeReport, notice: String?, copiedToBoard: Bool) {
        _ = phase.accept(.published)
        indicator.show(.copied, notice: notice, savedOnly: !copiedToBoard)
        copied = Task {
            do { try await Task.sleep(for: .seconds(notice == nil ? 1.6 : 4)) }
            catch { return }
            if phase.accept(.reset) { indicator.show(.idle) }
        }
        report?(outcome)
    }

    private func clearTake() {
        pending = nil
        audio = nil
        speech = nil
        flow = nil
        paste = nil
        interruptions.removeAll()
        desiredDisplay = nil
        trace = Trace(start: 0)
        transcribing = false
    }

    private func end(_ time: UInt64, ending: TakeEnding) async {
        let cancel = ending != .save
        var take = Take.recording
        var notice: String?
        do {
            guard let pending else {
                if cancel { throw CancellationError() }
                throw CaptureError.notRecording
            }
            var snapshotCount = 0
            var identity: UInt64 = 0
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
                    transcript = result.resolved(audioEndedAt: capture.audioEndedAt)
                    timings = result.timings
                }
                let settings = recorder.settings
                var manifest = Manifest(date: date, duration: capture.recoveredDuration ?? trace.seconds(time),
                                        width: settings.width, height: settings.height)
                snapshotCount = interruptions.count
                let reasons = interruptions + [capture.interruption].compactMap { $0 }
                if !reasons.isEmpty { manifest.interruption = reasons.joined(separator: " ") }
                manifest.audioEndedAt = capture.audioEndedAt
                if dropped || capture.speechGap || capture.audioEndedAt != nil {
                    transcript.partial = true
                }
                manifest.partial = transcript.partial
                if let reason = transcript.issue {
                    NSLog("Transcription: %@", reason)
                }
                if let problem = transcript.issue { notice = problem }
                else if let interruption = manifest.interruption { notice = interruption }
                else if transcript.partial == true { notice = "Some audio is missing — check your microphone." }
                let data = Recording(manifest: manifest, transcript: transcript, events: trace.events)
                identity = try Take.directoryID(pending.movie.deletingLastPathComponent())
                return try await Task.detached { try pending.publish(data) }.value
            }
            guard let folder else { throw CancellationError() }
            let result = Dictation.Result(transcript: transcript, timings: timings)
            let clipboardFailure: Error?
            do {
                try (paste ?? RecordingPaste(clipboard)).publish(Library.paste(transcript.text, folder: folder),
                    dictation: transcript.text, attemptedAt: flow?.attemptedAt, flow: flow)
                clipboardFailure = nil
            } catch { clipboardFailure = error }
            let late = interruptions.dropFirst(snapshotCount)
            if !late.isEmpty && notice == nil { notice = "Interrupted" }
            complete(folder: folder, identity: identity, result: result,
                     late: late.isEmpty ? nil : late.joined(separator: " "), shutdown: recorder.shutdown)
            clearTake()
            let copiedToBoard = clipboardFailure == nil
            let outcome = TakeReport.saved(.init(folder: folder, text: transcript.text, copied: copiedToBoard))
            published(outcome, notice: notice, copiedToBoard: copiedToBoard)
            if let clipboardFailure, report == nil, !quitting { show(clipboardFailure) }
        } catch {
            speech?.cancel()
            audio?.finish()
            _ = await speech?.value
            let retained = pending?.movie
            clearTake()
            _ = phase.accept(.reset)
            if cancel && error is CancellationError {
                indicator.show(.idle)
                report?(ending == .tooShort ? .tooShort : .cancelled)
                return
            }
            if quitting {
                NSLog("Recording shutdown: %@", error.localizedDescription)
                return
            }
            if let retained, FileManager.default.fileExists(atPath: retained.path) {
                if case CaptureError.notRecording = error { unavailable() }
                else if case CaptureError.empty = error { unavailable() }
                else { indicator.show(.idle) }
                show(error, retained: retained)
            } else {
                unavailable()
                show(error)
            }
        }
    }

    private func complete(folder: URL, identity: UInt64, result: Dictation.Result, late: String?,
                          shutdown: Task<String?, Never>?) {
        pendingManifests += 1
        let metadata = Task {
            do {
                try await Take.finishManifest(in: folder, identity: identity, late: late, shutdown: shutdown)
            } catch {
                NSLog("Interrupted recording metadata: %@", error.localizedDescription)
            }
            pendingManifests -= 1
        }
        Task.detached(priority: .utility) {
            do {
                // The timing task can outlast the folder. Check after it settles.
                _ = await result.timings?.value
                guard try Take.directoryID(folder) == identity else { return }
                try await result.finalize(in: folder)
                await metadata.value
                guard try Take.directoryID(folder) == identity else { return }
                try await Index.build(folder)
            } catch { NSLog("Recording timings or index: %@", error.localizedDescription) }
        }
    }

    func show(_ error: Error, retained: URL? = nil) {
        if let report {
            report(.failed(error.localizedDescription))
            return
        }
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
