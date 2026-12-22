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
    public func dismissPushToTalk(minimumHold: Duration) -> Task<Void, Never>? {
        guard let firstFn, let helper = NSRunningApplication.runningApplications(
            withBundleIdentifier: Self.bundle + ".accessibility-mac-app").first else { return nil }
        let paste = FlowPaste(pid: helper.processIdentifier)
        registration = paste
        insertion = .pending
        return Task {
            defer { paste.retire() }
            do {
                var delay = Duration.milliseconds(12)
                repeat {
                    guard !Task.isCancelled, paste.currentGesture else { return }
                    let prefs = try FlowPreferences.read()
                    if let active = prefs.activeDictationSession {
                        guard active.startedSince(firstFn) else { return }
                        paste.follow()
                        // A slip releases Fn naturally. Never inject Escape
                        // before the take has cleared its minimum hold.
                        try await Task.sleep(for: minimumHold)
                        guard paste.currentGesture,
                              try FlowPreferences.read().activeDictationSession?.uuid == active.uuid else { return }
                        if try prefs.bindings().contains(WisprBinding(keys: [53], action: "dismiss")) {
                            paste.dismiss()
                            log("requested dismissal")
                            // An injected key is not proof of dismissal.
                            while paste.currentGesture, !released {
                                try await Task.sleep(for: .milliseconds(50))
                                guard !released else { return }
                                if try FlowPreferences.read().activeDictationSession == nil {
                                    // A normal release clears active state too. Only
                                    // acknowledge dismissal while Fn is still held.
                                    if !released && paste.currentGesture {
                                        insertion = .empty
                                        log("dismissed during hold")
                                    }
                                    return
                                }
                            }
                        }
                        return
                    }
                    try await Task.sleep(for: delay)
                    delay = min(delay * 2, .milliseconds(200))
                    // A missing session can be a delayed start. If Fn is
                    // bound, continue observing while the chord is held.
                    if try !prefs.bindings().contains(where: { $0.active && $0.keys == [63] }) {
                        insertion = .empty
                        return
                    }
                } while !released
                log("Fn session unresolved at release")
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

    private let began = ProcessInfo.processInfo.systemUptime
    fileprivate private(set) var prematureEnd: TimeInterval?
    public var interceptedPaste: Bool { registration?.seen == true }
    private let gesture = FlowPaste.gesture
    public var superseded: Bool { gesture != FlowPaste.gesture }
    public var log: (String) -> Void = { _ in }
    private var registration: FlowPaste?
    fileprivate private(set) var slip = false
    fileprivate private(set) var locked = false
    fileprivate private(set) var released = false
    fileprivate let firstFn: Date?
    fileprivate let functionLast: Bool
    private weak var take: FlowTake?
    fileprivate private(set) var session: FlowSession?
    fileprivate var activation = FlowActivation()
    var insertion = FlowInsertion.idle

    public init(firstFn: Date? = nil, functionLast: Bool = false) {
        self.firstFn = firstFn
        self.functionLast = functionLast
    }

    public func cancelGesture(slip: Bool) { self.slip = slip }

    public func lock(proxy: CGEventTapProxy? = nil) {
        guard !locked else { return }
        locked = true
        promoteIfNeeded(proxy: proxy)
    }

    fileprivate private(set) var interrupted = false

    public func release(saving: Bool, interrupted: Bool = false) {
        released = true
        self.interrupted = interrupted
        // A failed writer can end the chord before speech startup.
        if take == nil { registration?.retire() }
        if saving && !interrupted { take?.requestStop() }
    }

    public var mayInsertWords: Bool { insertion.mayInsertWords && !interceptedPaste }

    private func check() throws -> (pid_t, FlowPreferences.Session?) {
        guard Self.installed else { throw FlowFailure.missing }
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundle).isEmpty
        else { throw FlowFailure.stopped }
        let prefs = try FlowPreferences.read()
        guard prefs.user?.email?.isEmpty == false else { throw FlowFailure.signedOut }
        guard prefs.user?.localDataPolicy != "never_store" else { throw FlowFailure.historyUnavailable }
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

    // The capture engine can still be starting when Space and Fn-up arrive.
    // Bind a running hold on chord-down, outside the keyboard event tap.
    public func prepareHold() {
        guard !superseded, registration == nil, firstFn != nil else { return }
        do {
            let (pid, active) = try check()
            guard let active else {
                // Flow can publish its UUID after both Space and Fn-up. Arm
                // the Space relay now, but do not claim a paste without a UUID.
                if !functionLast { register(pid).prepareShortcut() }
                return
            }
            guard let hold = FlowSession(active, firstFn: firstFn) else { return }
            bind(hold, paste: register(pid))
            log("bound pushToTalk at chord")
        } catch { log("hold unavailable at chord") }
    }

    fileprivate func bind(_ hold: FlowSession, paste: FlowPaste) {
        session = hold
        insertion = .pending
        paste.follow()
        if hold.origin == .pushToTalk { paste.prepareShortcut() }
        promoteIfNeeded()
    }

    // Respond to Space itself. Either the key or the UUID can arrive first.
    private func promoteIfNeeded(proxy: CGEventTapProxy? = nil) {
        guard locked, !released, activation.pending, let paste = registration, paste.currentGesture,
              session?.origin != .handsFree else { return }
        do {
            let prefs = try FlowPreferences.read()
            let bindings = try prefs.bindings()
            let matches: Bool
            if let session {
                matches = prefs.activeDictationSession?.uuid == session.id
            } else {
                // Only relay the actual Space on a live Fn-first grip. Never
                // synthesize a delayed toggle for an unknown session.
                matches = proxy != nil && !functionLast && firstFn != nil
                    && bindings.contains(WisprBinding(keys: [63], action: "ptt"))
                    && (prefs.activeDictationSession?.startedSince(firstFn) ?? true)
            }
            guard matches, bindings.contains(WisprBinding(keys: [49, 63], action: "popo")) else {
                log("lock unavailable")
                return
            }
            guard activation.relaySpace({ paste.promote(proxy: proxy) }) else {
                log("lock relay unavailable")
                return
            }
            log(proxy == nil ? "lock requested after session arrived" : "lock forwarded in key order")
        } catch { log("lock preferences unavailable") }
    }

    private func register(_ pid: pid_t) -> FlowPaste {
        let paste = FlowPaste(pid: pid)
        registration = paste
        paste.observed = { [weak self] in
            guard let self else { return }
            if !released { prematureEnd = ProcessInfo.processInfo.systemUptime - began }
            log(!released ? "helper arrived during capture" : "helper intercepted")
        }
        return paste
    }

    public func start() async throws -> any TranscriptionSession {
        guard !superseded else { throw FlowFailure.interrupted }
        if let registration, session != nil {
            let primed = FlowTake(paste: registration, owner: self)
            take = primed
            return primed
        }
        let pid: pid_t
        let active: FlowPreferences.Session?
        do { (pid, active) = try check() }
        catch let error as FlowFailure {
            switch error {
            case .missing, .stopped, .signedOut: break
            default: insertion = .pending
            }
            throw error
        }
        if firstFn != nil || active != nil { insertion = .pending }
        let paste = registration ?? register(pid)
        // Own the live shortcut before waiting for SQLite. Space and Fn-up
        // can both arrive while the history database is opening.
        let take = FlowTake(paste: paste, owner: self)
        self.take = take
        do { try await take.begin(active) }
        catch {
            paste.retire()
            throw error
        }
        return take
    }
}

// Both Space and a start link can start hands-free mode. Choose a single
// route before waiting for the companion to publish the session UUID.
struct FlowActivation {
    private enum Route { case space, link }
    private var route: Route?
    var pending: Bool { route == nil }

    mutating func relaySpace(_ send: () -> Bool) -> Bool {
        guard pending, send() else { return false }
        route = .space
        return true
    }

    mutating func requestLink() -> Bool {
        guard pending else { return false }
        route = .link
        return true
    }
}

// A timeout transfers transcription to Apple, never permission to type words.
enum FlowInsertion {
    case idle, pending, empty
    var mayInsertWords: Bool { self == .pending }

    mutating func observe(_ row: FlowRow?) {
        guard let row else { return }
        // A NULL status is normal while listening. A missing/busy read
        // never proves the helper abandoned this UUID.
        if row.status == "error" || row.status == "dismissed" || row.status == "no_audio"
            || (row.status == "formatted" && row.result == "")
            || (row.status == "raw_transcript" && row.raw == "" && row.formatted == "") {
            self = .empty
        }
    }
}

/// Only a UUID observed during our press or after our own start request
/// can be attached to a recording. A replacement never inherits ownership.
struct FlowSession {
    enum Origin { case pushToTalk, handsFree }
    let id: String
    let origin: Origin

    init?(_ session: FlowPreferences.Session, firstFn: Date?, link: Date? = nil) {
        if session.startedSince(link) { origin = .handsFree }
        else if session.startedSince(firstFn) { origin = .pushToTalk }
        else { return nil }
        id = session.uuid
    }
}

@MainActor private final class FlowTake: TranscriptionSession {
    nonisolated let updates = AsyncStream<TranscriptUpdate> { $0.finish() }
    private let history = Task.detached { try WisprHistory() }
    private let paste: FlowPaste
    private let owner: WisprFlow
    private var session: FlowSession? { owner.session }
    private var stopping: Task<Void, Error>?
    private var ended = false

    init(paste: FlowPaste, owner: WisprFlow) {
        self.paste = paste
        self.owner = owner
    }

    private func send(_ action: String) async throws {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        let url = URL(string: "wispr-flow://\(action)-hands-free")!
        do {
            let app = try await NSWorkspace.shared.open(url, configuration: config)
            guard app.bundleIdentifier == WisprFlow.bundle else { throw FlowFailure.deliveryFailed }
        } catch {
            owner.log("link failed")
            throw FlowFailure.deliveryFailed
        }
    }

    private func follow(_ value: FlowPreferences.Session, link: Date? = nil) throws {
        guard let session = FlowSession(value, firstFn: owner.firstFn, link: link) else {
            throw FlowFailure.interrupted
        }
        owner.bind(session, paste: paste)
        owner.log("following \(session.origin)")
    }

    func begin(_ initial: FlowPreferences.Session?) async throws {
        if let initial, initial.startedSince(owner.firstFn) {
            try follow(initial)
            return
        }
        // The preceding tap can still be retiring. Its UUID can never
        // become ours. Wait for replacement or idle, never send it a stop.
        if initial != nil || (owner.firstFn != nil && !owner.functionLast) {
            let deadline = ContinuousClock.now + .milliseconds(350)
            var previous = initial?.uuid
            repeat {
                guard paste.currentGesture else { throw FlowFailure.interrupted }
                if let active = try FlowPreferences.read().activeDictationSession {
                    if active.startedSince(owner.firstFn) { return try follow(active) }
                    previous = active.uuid
                } else if previous != nil {
                    owner.log("previous dictation retired")
                    break
                }
                try await Task.sleep(for: .milliseconds(15))
            } while !owner.released && .now < deadline
        }
        // Never start a new dictation if history is unavailable.
        _ = try await history.value
        try Task.checkCancellation()
        try await resolveActivation()
    }

    private func resolveActivation() async throws {
        // Once sent, resolve either request even if release races the reply.
        try await Task {
            guard !ended, paste.currentGesture else { throw FlowFailure.interrupted }
            if let active = try FlowPreferences.read().activeDictationSession {
                try follow(active)
                return
            }
            owner.insertion = .pending
            var start: Date?
            if owner.activation.pending {
                guard !owner.released, owner.activation.requestLink() else { throw FlowFailure.interrupted }
                start = Date()
                try await send("start")
            } else {
                owner.log("waiting for relayed Space")
            }
            let deadline = ContinuousClock.now + .seconds(2)
            while .now < deadline {
                guard paste.currentGesture else { throw FlowFailure.interrupted }
                if let active = try FlowPreferences.read().activeDictationSession {
                    try follow(active, link: start)
                    return
                }
                try await Task.sleep(for: .milliseconds(15))
            }
            throw FlowFailure.unconfirmed
        }.value
    }

    func append(_ chunk: AudioChunk) {}

    func cancel() async {
        guard !ended else { return }
        ended = true
        defer { paste.retire() }
        guard let session else { return }
        await Task {
            do {
                let prefs = try FlowPreferences.read()
                let active = prefs.activeDictationSession
                let owned = paste.currentGesture && active?.uuid == session.id
                if WisprFlow.cancellation(adopted: session.origin == .pushToTalk, slip: owner.slip, owned: owned) == .stop {
                    if try prefs.bindings().contains(WisprBinding(keys: [53], action: "dismiss")) {
                        paste.dismiss()
                        owner.log("requested dismissal")
                    } else {
                        try await send("stop")
                    }
                }
            } catch { owner.log("cancel failed") }
        }.value
    }

    // Stop on key release. Encoding, local speech and the last microphone
    // callback may finish later. All callers await the same request.
    func requestStop() {
        guard stopping == nil, let session else { return }
        stopping = Task {
            let active = try FlowPreferences.read().activeDictationSession?.uuid
            guard active == session.id, paste.currentGesture else {
                owner.log("session released")
                return
            }
            owner.log("request stop")
            try await send("stop")
        }
    }

    func finish() async throws -> Transcript {
        // A lost key source cannot send Fn-up. The hands-free stop URL
        // does not end push-to-talk. Dismiss only our own active UUID,
        // then use the local audio to finish the interrupted recording.
        if owner.interrupted {
            await cancel()
            throw FlowFailure.interrupted
        }
        guard !ended else { throw FlowFailure.interrupted }
        ended = true
        defer { paste.retire() }
        guard let session else { throw FlowFailure.interrupted }
        requestStop()
        try await stopping?.value
        return try await collect(session.id)
    }

    private func collect(_ id: String) async throws -> Transcript {
        let history = try await history.value
        // The helper can paste several seconds before its History row
        // finishes. The two events share one budget regardless of order.
        let deadline = ContinuousClock.now + .seconds(5)
        var lastStatus: String?
        while .now < deadline {
            if let row = try await history.row(for: id) {
                let status = row.status ?? "NULL"
                if status != lastStatus {
                    lastStatus = status
                    owner.log("row \(status)")
                }
                owner.insertion.observe(row)
                if owner.insertion == .empty {
                    if row.result == nil { throw FlowFailure.interrupted }
                }
                if row.status == nil {
                    try await Task.sleep(for: .milliseconds(60))
                    continue
                }
                if let text = row.result {
                    var transcript = Transcript(text: text, words: [], engine: "wispr-flow", locale: "und")
                    // The helper can finish before the recording. Only keep words
                    // from our own session, and never stretch them across the rest.
                    if let end = owner.prematureEnd {
                        guard !text.isEmpty else { throw FlowFailure.interrupted }
                        transcript.partial = true
                        transcript.partialEnd = end
                    }
                    return transcript
                }
            }
            try await Task.sleep(for: .milliseconds(8))
        }
        throw FlowFailure.timeout
    }
}
