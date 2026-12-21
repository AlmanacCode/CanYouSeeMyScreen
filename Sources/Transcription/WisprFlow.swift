import AppKit

@MainActor public final class WisprFlow: TranscriptionEngine {
    public nonisolated let id = "wispr-flow"
    nonisolated static let bundle = "com.electron.wispr-flow"
    public nonisolated static var installed: Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) != nil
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

    public func availability(locale: Locale) -> TranscriptionAvailability {
        do {
            _ = try check()
            try WisprHistory().close()
            return .ready
        } catch { return .unsupported(reason: "Wispr Flow: \(error)") }
    }

    public func prepare(locale: Locale, vocabulary: [String]) {}

    public func lock() {
        locked = true
        current?.lock()
    }

    public func start() async throws -> any TranscriptionSession {
        let (pid, active) = try check()
        let history = try WisprHistory()
        do {
            let take = try FlowTake(history: history, pid: pid)
            // Once dispatched, even a cancelled start must settle so we can stop its UUID.
            try await Task { try await take.begin(active, firstFn: firstFn) }.value
            take.resultDeadline = resultDeadline
            current = take
            if locked { take.lock() }
            return take
        } catch {
            history.close()
            throw error
        }
    }
}

@MainActor private final class FlowTake: TranscriptionSession {
    nonisolated let updates = AsyncStream<TranscriptUpdate> { $0.finish() }
    private let history: WisprHistory
    private let paste: FlowPaste
    var attemptedAt: Int? { paste.attemptedAt }
    private var uuid: String? {
        didSet { if let uuid { paste.follow(uuid) } }
    }
    var resultDeadline: Duration = .seconds(4)
    private var adopted = false
    private var ended = false

    init(history: WisprHistory, pid: pid_t) throws {
        self.history = history
        paste = try FlowPaste(pid: pid)
    }

    private func send(_ action: String) async throws {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        let url = URL(string: "wispr-flow://\(action)-hands-free")!
        let app = try await NSWorkspace.shared.open(url, configuration: config)
        guard app.bundleIdentifier == WisprFlow.bundle else { throw FlowFailure.deliveryFailed }
    }

    func begin(_ active: FlowPreferences.Session?, firstFn: Date?) async throws {
        if let active {
            uuid = active.uuid
            adopted = true
            return
        }
        do {
            // The helper receives Fn before the application writes the session.
            // Let that pending PTT start identify itself before sending a link.
            if let firstFn {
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
            }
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
        } catch {
            paste.close()
            throw error
        }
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
                    if let text = try history.text(for: uuid) {
                        try await saved.restore(ifDictation: text)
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
        history.close()
        guard !paste.attempted, let uuid else {
            paste.close()
            return
        }
        Task { [paste] in
            defer { paste.close() }
            let end = ContinuousClock.now + .seconds(8)
            while .now < end && !paste.attempted {
                let active = try FlowPreferences.read().activeDictationSession
                if let active, active.uuid != uuid {
                    return
                }
                try await Task.sleep(for: .milliseconds(30))
            }
        }
    }

    func finish() async throws -> Transcript {
        guard !ended, let uuid else { throw FlowFailure.interrupted }
        ended = true
        return try await Task { try await collect(uuid) }.value
    }

    private func collect(_ id: String) async throws -> Transcript {
        defer { close() }
        let active = try FlowPreferences.read().activeDictationSession
        guard active == nil || active?.uuid == id else { throw FlowFailure.interrupted }
        if active != nil { try await send("stop") }
        let deadline = ContinuousClock.now + resultDeadline
        while .now < deadline {
            if let text = try history.text(for: id) {
                let settle = ContinuousClock.now + .milliseconds(100)
                while !paste.attempted && .now < settle { try await Task.sleep(for: .milliseconds(3)) }
                return Transcript(text: text, words: [], engine: "wispr-flow", locale: "und")
            }
            try await Task.sleep(for: .milliseconds(8))
        }
        throw FlowFailure.timeout
    }
}
