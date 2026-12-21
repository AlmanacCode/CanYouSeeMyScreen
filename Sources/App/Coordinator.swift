import os
import AppKit
import AVFoundation
import Capture
import Recording
import struct Recording.Transcript
import Shortcut
import Transcription

@MainActor final class Coordinator {
    let indicator = Indicator()
    private var mounted = false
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
    private var autoPaste = true
    private var log = TakeLog()
    private(set) var transcribing = false {
        didSet { if transcribing != oldValue { onTranscribing?(transcribing) } }
    }
    var onTranscribing: ((Bool) -> Void)?
    private var speech: Task<Dictation.Result, Never>?
    private var interruptions: [String] = []
    private var dismissal: Task<Void, Never>?
    private var release: Task<Void, Never>?
    private var pendingWork = [UUID: Task<Void, Never>]()

    var needsDrain: Bool { phase.live || phase == .finishing || !pendingWork.isEmpty || release != nil }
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

    private func track(_ work: @escaping @MainActor () async -> Void) {
        let id = UUID()
        pendingWork[id] = Task {
            await work()
            pendingWork[id] = nil
        }
    }

    private func bindShortcut() {
        shortcut.filterPaste = WisprFlow.filterPaste
        // Block a pending helper insertion before returning the user's key
        // to the system. The queued event still owns the recording teardown.
        shortcut.onCancel = { [weak self] in
            self?.dismissal?.cancel()
            self?.flow?.suppressPaste(slip: false)
        }
        shortcut.onFunctionDown = { [weak self] in
            // Further Fn presses in a live take still concern its current session.
            if self?.phase.live != true { WisprFlow.nextGesture() }
        }
        shortcut.canStart = { [weak self] in
            guard let self else { return false }
            guard ready, !quitting, phase.acceptsRecording, recorder.available else {
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    unavailable()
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
        mounted = true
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
            catch { Logger(subsystem: "dev.almanac.cysms", category: "take").error("Apple speech preparation code=\((error as NSError).code, privacy: .public)") }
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
        guard phase.live else { return }
        indicator.follow(location: input.location)
        trace.add(input, display: indicator.display) { [indicator] point, begins in
            let bounds = CGDisplayBounds(point.display)
            let location = CGPoint(x: bounds.minX + point.x,
                                   y: CGDisplayBounds(CGMainDisplayID()).height - bounds.minY - point.y)
            indicator.draw(location, begins: begins)
        }
    }

    func handle(_ event: ShortcutEvent, at time: UInt64 = DispatchTime.now().uptimeNanoseconds) {
        if event == .down && (!ready || quitting || !recorder.available || !phase.acceptsRecording) {
            shortcut.endGesture()
            unavailable()
            return
        }
        if event == .warm {
            let now = DispatchTime.now().uptimeNanoseconds
            firstFn = Date().addingTimeInterval(-Double(now - min(now, time)) / 1e9)
            if phase.acceptsRecording && Dictation.Choice.selected == .apple {
                recorder.warm()
            }
            return
        }
        let wasLocked = phase == .locked
        guard phase.accept(.shortcut(event)) else { return }
        switch event {
        case .down:
            dropped = false
            copied?.cancel()
            if firstFn == nil { WisprFlow.nextGesture() }
            flow = Dictation.Choice.selected == .wispr ? WisprFlow(firstFn: firstFn) : nil
            autoPaste = UserDefaults.standard.object(forKey: "autoPaste") as? Bool ?? true
            log = TakeLog()
            log.write("take", "engine \(flow == nil ? "apple" : "wispr") autoPaste=\(autoPaste)")
            flow?.autoPaste = autoPaste
            flow?.log = { [log] message in log.write("wispr", message) }
            if flow == nil {
                dismissal = WisprFlow.dismissPushToTalk(
                    firstFn: firstFn, minimumHold: .seconds(TakeEnding.minimumHold)
                ) { [log] message in log.write("wispr", message) }
            }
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
            trace.lift()
            flow?.lock()
            indicator.show(.locked)
            shortcut.stopRegion = indicator.stopRegion
        case .up, .cancel:
            let ending = TakeEnding(duration: trace.seconds(time), locked: wasLocked, cancelled: event == .cancel)
            log.release = Date()
            if ending != .save {
                dismissal?.cancel()
                flow?.suppressPaste(slip: ending == .tooShort)
            }
            if let dismissal {
                track { await dismissal.value }
                self.dismissal = nil
            }
            transcribing = ending == .save
            if transcribing { paste = RecordingPaste(clipboard) }
            shortcut.stopRegion = nil
            recorder.seal()
            if ending != .save { speech?.cancel() }
            recorder.finishAudio { [audio] in audio?.finish() }
            pointer.stop()
            indicator.show(ending == .save ? .finishing : .idle)
            let start = operation
            release = Task {
                defer { release = nil }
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
        Logger(subsystem: "dev.almanac.cysms", category: "take").error("Screen capture code=\((error as NSError).code, privacy: .public)")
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
        if needsDrain {
            release?.cancel()
            for work in pendingWork.values { work.cancel() }
        }
    }

    private func stopLocked() {
        guard phase == .locked else { return }
        handle(.up)
        shortcut.endGesture()
    }

    private func unavailable() {
        let failure: TakeFailure = quitting ? .closing : !ready ? .access : .busy
        report?(.failed(failure.localizedDescription))
        guard mounted, phase.acceptsRecording else { return }
        copied?.cancel()
        indicator.show(.unavailable, notice: failure.localizedDescription)
        copied = Task {
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            if phase.acceptsRecording {
                _ = phase.accept(.reset)
                indicator.show(.idle)
            }
        }
    }

    func recovered(_ count: Int) {
        guard mounted, phase == .idle else { return }
        indicator.show(.copied, notice: "Recovered \(count) recordings.", delivery: .saved)
        copied?.cancel()
        copied = Task {
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            if phase == .idle { indicator.show(.idle) }
        }
    }

    private func published(_ saved: TakeReport.Saved, notice: String?) {
        _ = phase.accept(.published)
        log.write("take", "published available=\(recorder.available)")
        indicator.show(.copied, notice: notice, delivery: saved.pasted ? .pasted : saved.copied ? .copied : .saved)
        copied = Task {
            do { try await Task.sleep(for: .seconds(notice == nil ? 1.6 : 4)) }
            catch { return }
            if phase.accept(.reset) { indicator.show(.idle) }
        }
        report?(.saved(saved))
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
                if transcript.words.isEmpty || transcript.words.contains(where: { $0.end <= $0.start }) {
                    transcript.words = Dictation.align(transcript.text, to: transcript.words, duration: manifest.duration)
                }
                snapshotCount = interruptions.count
                let reasons = interruptions + [capture.interruption].compactMap { $0 }
                if !reasons.isEmpty { manifest.interruption = reasons.joined(separator: " ") }
                manifest.audioEndedAt = capture.audioEndedAt
                if dropped || capture.speechGap || capture.audioEndedAt != nil {
                    transcript.partial = true
                }
                manifest.partial = transcript.partial
                if let reason = transcript.issue {
                    log.write("take", "fallback \(reason)")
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
            log.folder = folder.lastPathComponent
            log.write("take", "result \(transcript.engine ?? "none") chars=\(transcript.text.count)")
            var pasted = false
            var copiedToBoard = false
            do {
                pasted = try await (paste ?? RecordingPaste(clipboard)).deliver(
                    text: transcript.text, folder: folder,
                    flow: transcript.engine == "wispr-flow" || flow?.helperSeen == true ? flow : nil,
                    autoPaste: autoPaste, log: log)
                copiedToBoard = true
            } catch {
                let failure = (error as? TakeFailure) ?? .write
                notice = failure.localizedDescription
                log.write("paste", failure.localizedDescription)
                interruptions.append(failure.localizedDescription)
            }
            let late = interruptions.dropFirst(snapshotCount)
            if notice == nil { notice = late.first }
            complete(folder: folder, identity: identity, result: result,
                     late: late.isEmpty ? nil : late.joined(separator: " "), shutdown: recorder.shutdown)
            clearTake()
            published(.init(folder: folder, text: transcript.text, pasted: pasted, copied: copiedToBoard),
                      notice: notice)
        } catch {
            speech?.cancel()
            audio?.finish()
            // The cancelled speech task owns its sessions. A new take must
            // not wait for a dismissed dictation to disappear from history.
            if let speech {
                track { _ = await speech.value }
            }
            let retained = pending?.movie
            log.folder = retained?.deletingLastPathComponent().lastPathComponent ?? "unsaved"
            clearTake()
            _ = phase.accept(.reset)
            log.write("take", "reset available=\(recorder.available)")
            if let shutdown = recorder.shutdown, !recorder.available {
                Task { [log] in
                    _ = await shutdown.value
                    log.write("take", "recorder available")
                }
            }
            if cancel && error is CancellationError {
                indicator.show(.idle)
                report?(ending == .tooShort ? .tooShort : .cancelled)
                return
            }
            show(error, retained: retained.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil })
        }
    }

    private func complete(folder: URL, identity: UInt64, result: Dictation.Result, late: String?,
                          shutdown: Task<String?, Never>?) {
        track {
            do {
                try await Take.finishManifest(in: folder, identity: identity, late: late, shutdown: shutdown)
            } catch {
                Logger(subsystem: "dev.almanac.cysms", category: "take").error("Interrupted recording metadata code=\((error as NSError).code, privacy: .public)")
            }
            do {
                try await result.finalize(in: folder, identity: identity)
            } catch { Logger(subsystem: "dev.almanac.cysms", category: "take").error("Recording timings or index code=\((error as NSError).code, privacy: .public)") }
        }
    }

    func show(_ error: Error, retained: URL? = nil) {
        let failure: TakeFailure
        if retained != nil { failure = .recovery }
        else if let capture = error as? CaptureError { failure = .capture(capture.localizedDescription) }
        else if let problem = error as? TakeFailure { failure = problem }
        else if (error as? CocoaError)?.code == .fileWriteOutOfSpace { failure = .saving }
        else { failure = .access }
        let message = failure.localizedDescription
        log.write("take", message)
        report?(.failed(message))
        guard mounted, !quitting else { return }
        indicator.show(.unavailable, notice: message)
        copied?.cancel()
        copied = Task {
            do { try await Task.sleep(for: .seconds(4)) } catch { return }
            if phase.acceptsRecording { indicator.show(.idle) }
        }
    }
}
