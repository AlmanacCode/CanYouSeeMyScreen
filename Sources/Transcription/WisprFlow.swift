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

    // Fn may already have started push-to-talk before Control arrived.
    // Apple selection must never open a link or start a Wispr session.
    public static func dismissPushToTalk(
        firstFn: Date?, minimumHold: Duration, log: @escaping (String) -> Void
    ) -> Task<Void, Never>? {
        guard let firstFn, let helper = NSRunningApplication.runningApplications(
            withBundleIdentifier: bundle + ".accessibility-mac-app").first else { return nil }
        let paste = FlowPaste(pid: helper.processIdentifier, suppress: true)
        return Task {
            defer { paste.retire() }
            do {
                repeat {
                    guard !Task.isCancelled, paste.currentGesture else { return }
                    let prefs = try FlowPreferences.read()
                    if let active = prefs.activeDictationSession {
                        guard active.matches(firstFn) else { return }
                        paste.follow()
                        // A slip releases Fn naturally. Never inject Escape
                        // before the take has cleared its minimum hold.
                        try await Task.sleep(for: minimumHold)
                        guard paste.currentGesture,
                              try FlowPreferences.read().activeDictationSession?.uuid == active.uuid else { return }
                        if try prefs.bindings().contains(WisprBinding(keys: [53], action: "dismiss")) {
                            paste.dismiss()
                            log("dismissed Fn session \(active.uuid)")
                        }
                        return
                    }
                    try await Task.sleep(for: .milliseconds(12))
                } while Date().timeIntervalSince(firstFn) < 0.35
            } catch is CancellationError { return }
            catch { log("could not dismiss Fn session") }
        }
    }

    enum Cancellation: Equatable {
        case observe, stop
    }

    nonisolated static func cancellation(adopted: Bool, slip: Bool, owned: Bool) -> Cancellation {
        guard owned, !(adopted && slip) else { return .observe }
        return .stop
    }

    public var helperSeen: Bool { registration?.seen == true }
    public var autoPaste = true {
        didSet { registration?.suppress = !autoPaste }
    }
    private var registration: FlowPaste?
    public var log: (String) -> Void = { _ in }
    private var slip = false
    public func suppressPaste(slip: Bool) {
        self.slip = slip
        current?.slip = slip
        autoPaste = false
        current?.paste.suppress = true
    }

    private let firstFn: Date?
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
            guard active.matches(firstFn) else { throw FlowFailure.busy }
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
        let paste = FlowPaste(pid: pid, suppress: !autoPaste)
        registration = paste
        paste.observed = { [log] in log("helper paste seen") }
        if active != nil { paste.follow() }
        let history: WisprHistory
        do { history = try await Task.detached { try WisprHistory() }.value }
        catch {
            paste.retire()
            throw error
        }
        guard paste.currentGesture else { throw FlowFailure.interrupted }
        let take = FlowTake(history: history, paste: paste)
        take.slip = slip
        take.log = log
        current = take
        do { try await take.begin(active, firstFn: firstFn) }
        catch {
            paste.retire()
            throw error
        }
        take.reportSession()
        if locked && !Task.isCancelled { take.lock() }
        return take
    }
}

@MainActor private final class FlowTake: TranscriptionSession {
    nonisolated let updates = AsyncStream<TranscriptUpdate> { $0.finish() }
    private let history: WisprHistory
    let paste: FlowPaste
    var log: (String) -> Void = { _ in }
    func reportSession() {
        if let uuid { log("\(adopted ? "adopted" : "started") \(uuid)") }
    }
    private var uuid: String? {
        didSet { if uuid != nil { paste.follow() } }
    }
    var slip = false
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
            log("link failed")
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
                    guard paste.currentGesture else { throw FlowFailure.interrupted }
                    if let session = try FlowPreferences.read().activeDictationSession {
                        guard session.matches(firstFn) else { throw FlowFailure.busy }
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
            guard paste.currentGesture else { throw FlowFailure.interrupted }
            let start = Date().timeIntervalSince1970 * 1000
            try await send("start")
            let deadline = ContinuousClock.now + .seconds(2)
            while .now < deadline {
                guard paste.currentGesture else { throw FlowFailure.interrupted }
                if let session = try FlowPreferences.read().activeDictationSession {
                    if session.startTimestamp < floor(start) {
                        guard session.matches(firstFn) else { throw FlowFailure.busy }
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
        } catch { log("lock unconfirmed") }
    }

    func append(_ chunk: AudioChunk) {}

    func cancel() async {
        guard !ended, let uuid else { return }
        ended = true
        paste.suppress = true
        defer { paste.retire() }
        // The user’s Escape already reaches Wispr. Never inject another.
        // Give it time to close before requesting a stop for a still-owned session.
        await Task {
            do {
                if !slip { try await Task.sleep(for: .milliseconds(200)) }
                let active = try FlowPreferences.read().activeDictationSession
                let owned = paste.currentGesture && active?.uuid == uuid
                if WisprFlow.cancellation(adopted: adopted, slip: slip, owned: owned) == .stop {
                    log("cancel stop link \(uuid)")
                    try await send("stop")
                }
            } catch { log("cancel failed") }
        }.value
    }

    func finish() async throws -> Transcript {
        guard !ended, let uuid else { throw FlowFailure.interrupted }
        ended = true
        defer { paste.retire() }
        return try await collect(uuid)
    }

    /// How long History may lag Wispr's own paste before the take falls
    /// back to Apple. The row normally lands within about 35 ms of the paste;
    /// a tighter bound sends healthy takes to the fallback.
    static let historyAfterPaste: Duration = .milliseconds(400)

    private func collect(_ id: String) async throws -> Transcript {
        let active = try FlowPreferences.read().activeDictationSession
        guard active == nil || active?.uuid == id else { throw FlowFailure.interrupted }
        log(active == nil ? "session released" : "request stop")
        if active != nil { try await send("stop") }
        var deadline = ContinuousClock.now + .seconds(2)
        var lastStatus: String?
        while .now < deadline {
            if paste.seen {
                // The helper has already delivered words. Bound how long a
                // lagging History commit can hold up the recording line.
                deadline = min(deadline, .now + Self.historyAfterPaste)
            }
            if let row = try await history.row(for: id) {
                if row.status != lastStatus {
                    lastStatus = row.status
                    log("row \(row.status)")
                }
                if let text = row.result {
                    return Transcript(text: text, words: [], engine: "wispr-flow", locale: "und")
                }
            }
            try await Task.sleep(for: .milliseconds(8))
        }
        throw FlowFailure.timeout
    }
}
