import AppKit

@MainActor public final class WisprFlow: TranscriptionEngine {
    public nonisolated let id = "wispr-flow"
    nonisolated static let bundle = "com.electron.wispr-flow"
    public nonisolated static var installed: Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) != nil
    }

    public static func filterPaste(_ pid: pid_t, down: Bool) -> Bool {
        FlowPaste.filter(pid, down: down)
    }

    public static func nextGesture() { FlowPaste.successor() }

    public func onInsertion(_ action: @escaping (Int, String) -> Void) {
        current?.paste.onAttempt = action
    }

    private let firstFn: Date?
    var resultDeadline: Duration = .seconds(4)
    public var attemptedAt: Int? { current?.attemptedAt }
    private var current: FlowTake?
    private var locked = false

    public init(firstFn: Date? = nil) { self.firstFn = firstFn }

    private func check() throws -> (pid_t, FlowPreferences.Session?) {
        guard Self.installed else { throw FlowFailure.missing }
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundle).isEmpty
        else { throw FlowFailure.stopped }
        let prefs = try FlowPreferences.read()
        guard prefs.user?.email?.isEmpty == false else { throw FlowFailure.signedOut }
        guard prefs.user?.localDataPolicy != "never_store" else { throw FlowFailure.historyUnavailable }
        if let active = prefs.activeDictationSession {
            // An old warm event cannot claim an unrelated later dictation.
            guard let firstFn,
                  (0...500).contains(active.startTimestamp - floor(firstFn.timeIntervalSince1970 * 1000))
            else { throw FlowFailure.busy }
        }
        guard let helper = NSRunningApplication.runningApplications(
            withBundleIdentifier: Self.bundle + ".accessibility-mac-app").first else { throw FlowFailure.helperUnavailable }
        return (helper.processIdentifier, prefs.activeDictationSession)
    }

    public func availability(locale: Locale) async -> TranscriptionAvailability {
        do {
            _ = try check()
            _ = try await Task.detached { try WisprHistory() }.value
            return .ready
        } catch { return .unsupported(reason: error.localizedDescription) }
    }

    public func prepare(locale: Locale, vocabulary: [String]) {}

    public func lock() {
        locked = true
        current?.lock()
    }

    public func start() async throws -> any TranscriptionSession {
        let (pid, active) = try check()
        let paste = FlowPaste(pid: pid)
        let history = try await Task.detached { try WisprHistory() }.value
        guard paste.currentGesture else { throw FlowFailure.interrupted }
        let take = FlowTake(history: history, paste: paste)
        try await take.begin(active, firstFn: firstFn)
        paste.observe()
        take.resultDeadline = resultDeadline
        current = take
        if locked { take.lock() }
        return take
    }
}

@MainActor private final class FlowTake: TranscriptionSession {
    nonisolated let updates = AsyncStream<TranscriptUpdate> { $0.finish() }
    private let history: WisprHistory
    let paste: FlowPaste
    var attemptedAt: Int? { paste.attemptedAt }
    private var uuid: String? {
        didSet { if let uuid { paste.follow(uuid) } }
    }
    var resultDeadline: Duration = .seconds(4)
    private var adopted = false
    private var ended = false

    init(history: WisprHistory, paste: FlowPaste) {
        self.history = history
        self.paste = paste
    }

    private func send(_ action: String) async throws {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        let url = URL(string: "wispr-flow://\(action)-hands-free")!
        do {
            let app = try await NSWorkspace.shared.open(url, configuration: config)
            guard app.bundleIdentifier == WisprFlow.bundle else { throw FlowFailure.deliveryFailed }
        } catch {
            NSLog("Wispr link: %@", error.localizedDescription)
            throw FlowFailure.deliveryFailed
        }
    }

    func begin(_ active: FlowPreferences.Session?, firstFn: Date?) async throws {
        if let active {
            uuid = active.uuid
            adopted = true
            return
        }
        // Fn may already have reached Wispr. Allow that session to appear
        // even on a slip so cancellation can dismiss its exact UUID.
        if let firstFn {
            try await Task {
                while Date().timeIntervalSince(firstFn) < 0.35 {
                    if let session = try FlowPreferences.read().activeDictationSession {
                        guard session.startTimestamp >= floor(firstFn.timeIntervalSince1970 * 1000)
                        else { throw FlowFailure.busy }
                        uuid = session.uuid
                        adopted = true
                        return
                    }
                    try await Task.sleep(for: .milliseconds(12))
                }
            }.value
            if adopted { return }
        }
        // Never initiate a new dictation for an already cancelled take.
        try Task.checkCancellation()
        guard paste.currentGesture else { throw FlowFailure.interrupted }
        // Once the link is dispatched, cancellation must wait for its UUID.
        try await Task {
            let start = Date().timeIntervalSince1970 * 1000
            try await send("start")
            let deadline = ContinuousClock.now + .seconds(2)
            while .now < deadline {
                if let session = try FlowPreferences.read().activeDictationSession {
                    if session.startTimestamp < floor(start) {
                        guard let firstFn,
                              (0...500).contains(session.startTimestamp - floor(firstFn.timeIntervalSince1970 * 1000))
                        else { throw FlowFailure.busy }
                        adopted = true
                    }
                    uuid = session.uuid
                    return
                }
                try await Task.sleep(for: .milliseconds(15))
            }
            throw FlowFailure.unconfirmed
        }.value
    }

    func lock() {
        guard adopted, !ended else { return }
        do {
            let prefs = try FlowPreferences.read()
            guard prefs.activeDictationSession?.uuid == uuid,
                  try prefs.bindings().contains(WisprBinding(keys: [49, 63], action: "popo")) else { return }
            paste.promote()
            adopted = false
        } catch { NSLog("Could not confirm the active Flow dictation.") }
    }

    func append(_ chunk: AudioChunk) {}

    func cancel() async {
        guard !ended, let uuid else { return }
        ended = true
        paste.collectingResult()
        await Task {
            defer { close() }
            do {
                let prefs = try FlowPreferences.read()
                let active = prefs.activeDictationSession
                guard active == nil || active?.uuid == uuid else { return }
                let saved = CancelledPaste()
                if active != nil, try prefs.bindings().contains(WisprBinding(keys: [53], action: "dismiss")) {
                    paste.dismiss()
                }
                // Release may already have put the take into processing.
                // Keep the filter until dismissal settles or a result arrives.
                let start = ContinuousClock.now
                var stopped = false
                while .now < start + .seconds(4) {
                    try await Task.sleep(for: .milliseconds(35))
                    if let text = try await history.text(for: uuid) {
                        paste.formatted(text)
                        try await saved.restore(ifDictation: text, attemptedAt: paste.attemptedAt)
                        return
                    }
                    let session = try FlowPreferences.read().activeDictationSession
                    if let session, session.uuid != uuid { return }
                    if session == nil && .now > start + .milliseconds(850) { return }
                    if session != nil && !stopped && .now > start + .milliseconds(200) {
                        try await send("stop")
                        stopped = true
                    }
                }
                NSLog("Flow cancellation timed out.")
            } catch { NSLog("Wispr cancellation: %@", String(describing: error)) }
        }.value
    }

    private func close() {
        paste.stopPosting()
        guard paste.waiting, let uuid else { return }
        // Stop polling after the delivery budget. Time is never evidence
        // that a helper event belongs to this recording.
        Task { [weak paste] in
            do { try await Task.sleep(for: .seconds(30)) } catch { return }
            paste?.close()
        }
        guard paste.needsText else { return }
        // On timeout, keep looking for the owned row. The filter never
        // treats the time since release as evidence of ownership.
        Task { [paste, history] in
            do {
                while paste.needsText {
                    if let text = try await history.text(for: uuid) {
                        paste.formatted(text)
                        return
                    }
                    try await Task.sleep(for: .milliseconds(12))
                }
            } catch {
                paste.close()
                NSLog("Wispr insertion: %@", error.localizedDescription)
            }
        }
    }

    func finish() async throws -> Transcript {
        guard !ended, let uuid else { throw FlowFailure.interrupted }
        ended = true
        paste.collectingResult()
        return try await Task { try await collect(uuid) }.value
    }

    private func collect(_ id: String) async throws -> Transcript {
        defer { close() }
        let active = try FlowPreferences.read().activeDictationSession
        paste.refresh(active?.uuid)
        guard active == nil || active?.uuid == id else { throw FlowFailure.interrupted }
        if active != nil { try await send("stop") }
        let deadline = ContinuousClock.now + resultDeadline
        while .now < deadline {
            if let text = try await history.text(for: id) {
                paste.formatted(text)
                return Transcript(text: text, words: [], engine: "wispr-flow", locale: "und")
            }
            try await Task.sleep(for: .milliseconds(8))
        }
        throw FlowFailure.timeout
    }
}
