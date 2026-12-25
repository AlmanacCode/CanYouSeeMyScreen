import os
import AppKit
import AVFoundation
import Capture
import Motion
import Recording
import struct Recording.Transcript
import Shortcut
import Transcription
import Wispr

@MainActor final class Coordinator {
    let indicator = Indicator()
    private var mounted = false
    let recorder = Recorder()
    private(set) var phase = Phase.idle
    private var trace = Trace(start: 0)
    private let front = FrontWindow()
    private var date = Date()
    private var operation: Task<Void, Never>?
    private var pending: Writer?
    private var audio: AsyncStream<AudioChunk>.Continuation?
    private var functionPress: UInt64?
    private let handsFree = HandsFreeIntent()
    private var dictation: DictationSession?
    private var delivery: Delivery?
    private var autoPaste = true
    private var log = TakeLog()
    private(set) var transcribing = false {
        didSet { if transcribing != oldValue { onTranscribing?(transcribing) } }
    }
    var onTranscribing: ((Bool) -> Void)?
    private var interruptions: [String] = []
    /// What stopped the capture. Whatever fails afterwards is only a consequence of it.
    private var stopped: CaptureError?
    private var release: Task<Void, Never>?
    private var pendingWork = [UUID: Task<Void, Never>]()

    var needsDrain: Bool { phase.live || phase == .finishing || !pendingWork.isEmpty || release != nil }
    private var dropped = false
    private var quitting = false
    private var switching: Task<Void, Never>?
    private var desiredDisplay: UInt32?
    private var copied: Task<Void, Never>?
    private var appear: Task<Void, Never>?
    private var appeared = false
    private var withheld = false {
        didSet { if withheld { delivery?.withdraw() } }
    }
    private var ready = false
    private var generation = 0
    var root = Library.root
    var outbox = Outbox()
    var report: ((TakeReport) -> Void)?
    lazy var shortcut = ShortcutMonitor { [weak self] event, time in
        DispatchQueue.main.async { self?.handle(event, at: time) }
    } {
        didSet { handsFree.reset(); functionPress = nil; bindShortcut() }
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
        shortcut.onFnSpace = { [weak self] in
            guard let self, phase.acceptsRecording, ready, !quitting else { return false }
            return Dictation.Choice.selected == .wispr && handsFree.observe()
        }
        shortcut.onJoinReset = { [weak self] in self?.handsFree.reset() }
        shortcut.joinHandsFree = { [weak self] time in
            Dictation.Choice.selected == .wispr && self?.handsFree.accept(at: time) == true
        }
        shortcut.onLock = { [weak self] proxy in
            guard let self, phase.live else { return }
            dictation?.lock(proxy: proxy)
        }
        shortcut.onCancel = { [weak self] in
            self?.dictation?.dismissal?.cancel()
        }
        shortcut.passesEscape = { [weak self] in self?.dictation?.wantsEscape == true }
        shortcut.onFunctionDown = { [weak self] in
            // Further Fn presses in a live take still concern its current session.
            if self?.phase.live != true {
                self?.handsFree.pressedFunction()
                self?.outbox.stopFollowUps()
                WisprFlow.nextGesture()
            }
        }
        // While words are on their way, Escape keeps the recording and stops the paste.
        shortcut.onIdleEscape = { [weak self] in
            guard let self, transcribing, !withheld else { return false }
            withheld = true
            log.write("take", "paste withheld")
            DispatchQueue.main.async { self.indicator.show(.idle) }
            return true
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
            if !appeared {
                appear?.cancel()
                appeared = true
                indicator.show(.recording)
            }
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
            guard phase.acceptsRecording else { return }
            functionPress = time
            if phase.acceptsRecording && Dictation.Choice.selected == .apple {
                recorder.warm()
            }
            return
        }
        if event == .up || event == .cancel {
            end(event == .up ? .person : .escape, at: time)
            return
        }
        guard phase.accept(.shortcut(event)) else { return }
        switch event {
        case .down:
            dropped = false
            copied?.cancel()
            if functionPress == nil { WisprFlow.nextGesture() }
            outbox.stopFollowUps()
            autoPaste = UserDefaults.standard.object(forKey: "autoPaste") as? Bool ?? true
            log = TakeLog()
            dictation = DictationSession(press: functionPress, start: time, joining: handsFree.consume(at: time),
                                          log: log, autoPaste: autoPaste)
            functionPress = nil
            generation += 1
            date = Date()
            trace = Trace(start: time)
            front.start { [weak self] app, window, time in self?.trace.front(app, window: window, at: time) }
            indicator.follow()
            withheld = false
            showWhenHeld()
            let display = indicator.display
            operation = Task { await begin(display: display) }
        case .lock:
            trace.lift()
            log.write("input", "hands-free requested")
            dictation?.lock()
            appear?.cancel()
            appeared = true
            indicator.show(.locked)
            shortcut.stopRegion = indicator.stopRegion
        case .up, .cancel, .warm: break
        }
    }

    private func end(_ cause: TakeCause, at time: UInt64 = DispatchTime.now().uptimeNanoseconds) {
        let wasLocked = phase == .locked
        guard phase.accept(.ended) else { return }
        let ending = TakeEnding(duration: trace.seconds(time), locked: wasLocked, cause: cause)
        appear?.cancel()
        appeared = false
        front.stop()
        log.release = Date()
        dictation?.end(ending, cause: cause)
        if let dismissal = dictation?.dismissal { track { await dismissal.value } }
        transcribing = ending == .save
        shortcut.stopRegion = nil
        recorder.seal()
        recorder.finishAudio { [audio] in audio?.finish() }
        log.write("take", "capture sealed")
        log.write("input", "end=\(ending) cause=\(cause) locked=\(wasLocked) clicks=\(trace.events.clicks.count) strokes=\(trace.events.strokes.count) displays=\(Set(trace.events.pointer.map(\.display)).count)")
        if transcribing && !withheld {
            delivery = outbox.open(pasting: autoPaste)
            log.write("take", "paste target checked")
        }
        indicator.show(ending == .save ? .finishing : .idle)
        let start = operation
        release = Task {
            defer { release = nil }
            await start?.value
            await switching?.value
            await finish(time, ending: ending)
        }
    }

    /// Someone copied a recording from this app while making another. Only the pasteboard knows if it worked.
    func copied(_ verified: Bool) {
        if phase.live { trace.copied(verified, at: DispatchTime.now().uptimeNanoseconds) }
    }

    // Capture starts with the press. The person only sees it once the press is
    // long enough to be meant, so a tap or a slip shows nothing.
    private func showWhenHeld() {
        appeared = false
        appear?.cancel()
        let shown = trace.start + ShortcutState.settle
        appear = Task {
            do {
                let now = DispatchTime.now().uptimeNanoseconds
                if shown > now { try await Task.sleep(for: .nanoseconds(shown - now)) }
                while shortcut.loose { try await Task.sleep(for: .milliseconds(10)) }
            } catch { return }
            guard !Task.isCancelled, phase.live, phase != .locked else { return }
            appeared = true
            indicator.show(.recording)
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
            dictation?.attach(stream)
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
        let code = error as NSError
        Logger(subsystem: "dev.almanac.cysms", category: "take").error("Screen capture \(code.domain, privacy: .public) code=\(code.code, privacy: .public)")
        let error = CaptureError.naming(error, savingIn: root)
        if stopped == nil { stopped = error as? CaptureError }
        interrupt((error as? CaptureError)?.errorDescription ?? "Screen recording stopped unexpectedly.")
    }

    func interrupt(_ reason: String) {
        guard phase.live || phase == .finishing else { return }
        // A sleep, device loss or dead shortcut source is not an instruction
        // to paste into whichever app happens to be in front.
        if !interruptions.contains(reason) {
            interruptions.append(reason)
            log.write("take", "interrupted, delivery withheld")
        }
        withheld = true
        if phase.live {
            end(.failure)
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
        end(.person)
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

    /// Returns false while the notch has something else to show.
    func announce(update version: String) -> Bool {
        guard mounted, phase == .idle, indicator.mode == .idle else { return false }
        indicator.show(.copied, notice: "Click to get version \(version).", delivery: .update)
        copied?.cancel()
        copied = Task {
            do { try await Task.sleep(for: .seconds(Pill.Delivery.update.seconds)) } catch { return }
            if phase == .idle { indicator.show(.idle) }
        }
        return true
    }

    private func published(_ saved: TakeReport.Saved, notice: String?, failed: Bool) {
        _ = phase.accept(.published)
        log.write("take", "published available=\(recorder.available)")
        // The person knows they pressed Escape. Nobody told them the screen stopped.
        if withheld, !failed || quitting {
            _ = phase.accept(.reset)
            indicator.show(.idle)
            report?(.saved(saved))
            return
        }
        let delivery: Pill.Delivery = saved.pasted && saved.text.isEmpty && notice == nil ? .quiet
            : saved.pasted ? .pasted : saved.copied ? .copied : .saved
        indicator.show(.copied, notice: notice, delivery: delivery)
        copied = Task {
            do { try await Task.sleep(for: .seconds(notice == nil ? delivery.seconds : 4)) }
            catch { return }
            if phase.accept(.reset) { indicator.show(.idle) }
        }
        report?(.saved(saved))
    }

    private func clearTake() {
        pending = nil
        audio = nil
        dictation = nil
        delivery = nil
        interruptions.removeAll()
        stopped = nil
        desiredDisplay = nil
        trace = Trace(start: 0)
        transcribing = false
    }

    private func finish(_ time: UInt64, ending: TakeEnding) async {
        let cancel = ending == .cancel || ending == .tooShort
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
            var incomplete = false
            let folder = try await take.finish(cancel: cancel, stop: { discard in
                do { return try await recorder.stop(at: clock(time), discard: discard) }
                catch {
                    guard !discard else { throw error }
                    return try await Take.playableRemainder(pending.movie, after: error)
                }
            }, discard: pending.discard) { capture in
                audio?.finish()
                if let speech = dictation?.speech {
                    let result = await speech.value
                    transcript = result.resolved(audioEndedAt: capture.audioEndedAt)
                    timings = result.timings
                    incomplete = result.incomplete
                }
                let settings = recorder.settings
                var manifest = Manifest(date: date, duration: capture.recoveredDuration ?? trace.seconds(time),
                                        width: settings.width, height: settings.height)
                if transcript.words.isEmpty || transcript.words.contains(where: { $0.end <= $0.start }) {
                    transcript.words = Dictation.align(transcript.videoText, to: transcript.words, duration: manifest.duration)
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
            var receipt = Receipt.withheld
            if let delivery, !withheld { do {
                receipt = try await delivery.deliver(
                    text: transcript.text, folder: folder,
                    flow: dictation?.flow,
                    autoPaste: autoPaste && !incomplete, log: log, subtitles: Preferences().shareSubtitles)
            } catch {
                let failure = (error as? TakeFailure) ?? .write
                notice = failure.localizedDescription
                log.write("paste", failure.localizedDescription)
                interruptions.append(failure.localizedDescription)
            } }
            log.write("paste", "receipt \(receipt)")
            let late = interruptions.dropFirst(snapshotCount)
            if notice == nil { notice = late.first }
            complete(folder: folder, identity: identity, result: result,
                     late: late.isEmpty ? nil : late.joined(separator: " "), shutdown: recorder.shutdown)
            let failed = withheld && !interruptions.isEmpty
            if failed { notice = interruptions.first }
            clearTake()
            published(.init(folder: folder, text: transcript.text, pasted: receipt == .pasted,
                            copied: receipt != .withheld),
                      notice: notice, failed: failed)
        } catch {
            dictation?.speech?.cancel()
            audio?.finish()
            // The cancelled speech task owns its sessions. A new take must
            // not wait for a dismissed dictation to disappear from history.
            if let speech = dictation?.speech {
                track { _ = await speech.value }
            }
            let retained = pending?.movie
            let cause = stopped ?? error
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
            show(cause, retained: retained.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil })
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
        let error = CaptureError.naming(error, savingIn: root)
        let failure: TakeFailure
        if case CaptureError.diskFull = error { failure = .capture(CaptureError.diskFull.localizedDescription) }
        else if retained != nil { failure = .recovery }
        else if let capture = error as? CaptureError { failure = .capture(capture.localizedDescription) }
        else if let problem = error as? TakeFailure { failure = problem }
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
