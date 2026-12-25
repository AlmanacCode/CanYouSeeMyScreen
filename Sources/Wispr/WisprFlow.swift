import AppKit

@MainActor public final class WisprFlow {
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

    /// Only sample this after observing Wispr's own Fn + Space. Its live
    /// preferences expose identity and start time, but no lock indicator.
    public struct HandsFreeSession: Equatable, Sendable {
        let id: String
        public let startedAt: Date

        init?(_ active: FlowPreferences.Session?, since firstFn: Date) {
            guard let active, !active.uuid.isEmpty, active.startedSince(firstFn) else { return nil }
            id = active.uuid
            startedAt = Date(timeIntervalSince1970: active.startTimestamp / 1000)
        }

        func matches(_ active: FlowPreferences.Session?) -> Bool {
            guard let active else { return false }
            return active.uuid == id && Date(timeIntervalSince1970: active.startTimestamp / 1000) == startedAt
        }
    }

    public static func handsFreeSession(since firstFn: Date) -> HandsFreeSession? {
        guard let prefs = try? FlowPreferences.read(),
              prefs.user?.email?.isEmpty == false, prefs.user?.localDataPolicy != "never_store",
              let bindings = try? prefs.bindings(),
              bindings.contains(WisprBinding(keys: [49, 63], action: "popo")) else { return nil }
        return HandsFreeSession(prefs.activeDictationSession, since: firstFn)
    }

    private let joining: HandsFreeSession?
    private let screenStart = Date()
    public var joined: Bool {
        guard let session else { return joining != nil }
        return joining != nil || (session.origin == .pushToTalk && session.startedAt < screenStart)
    }

    private let began = ProcessInfo.processInfo.systemUptime
    fileprivate private(set) var prematureEnd: TimeInterval?
    public var interceptedPaste: Bool { registration?.seen == true }

    fileprivate var claim: Claim
    fileprivate var session: FlowSession? { claim.session }
    private let gesture = FlowPaste.gesture
    public var superseded: Bool { gesture != FlowPaste.gesture }
    public var log: (String) -> Void = { _ in }
    private var registration: FlowPaste?
    fileprivate private(set) var locked = false
    fileprivate var released: Bool { claim.ending != nil }
    fileprivate let firstFn: Date?
    fileprivate let functionLast: Bool
    private weak var take: WisprTake?
    fileprivate var activation = FlowActivation()
    var insertion = FlowInsertion.idle

    public init(firstFn: Date? = nil, functionLast: Bool = false, joining: HandsFreeSession? = nil) {
        self.joining = joining
        claim = Claim(joined: joining != nil)
        self.firstFn = firstFn
        self.functionLast = functionLast
    }

    public func lock(proxy: CGEventTapProxy? = nil) {
        guard !locked else { return }
        locked = true
        promoteIfNeeded(proxy: proxy)
    }

    public func end(_ ending: Claim.Ending) {
        guard claim.end(ending) else { return }
        if claim.letGo {
            registration?.close()
            log("let go of the person’s dictation")
            return
        }
        // A failed writer can end the chord before speech startup.
        if take == nil { registration?.retire() }
        if ending == .stopped || ending == .failed { take?.requestStop() }
    }

    public var mayInsertWords: Bool { insertion.mayInsertWords && !interceptedPaste }

    private static func check() throws -> (FlowPreferences, pid_t) {
        guard Self.installed else { throw FlowFailure.missing }
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundle).isEmpty
        else { throw FlowFailure.stopped }
        let prefs = try FlowPreferences.read()
        guard prefs.user?.email?.isEmpty == false else { throw FlowFailure.signedOut }
        guard prefs.user?.localDataPolicy != "never_store" else { throw FlowFailure.historyUnavailable }
        guard let helper = NSRunningApplication.runningApplications(
            withBundleIdentifier: Self.bundle + ".accessibility-mac-app").first else { throw FlowFailure.helperUnavailable }
        return (prefs, helper.processIdentifier)
    }

    // The capture engine can still be starting when Space and Fn-up arrive.
    // Bind a running hold on chord-down, outside the keyboard event tap.
    public func prepareHold() {
        guard !superseded, registration == nil, firstFn != nil || joining != nil else { return }
        do {
            let (prefs, pid) = try Self.check()
            if let joining {
                try join(joining, active: prefs.activeDictationSession, pid: pid)
                return
            }
            guard let active = prefs.activeDictationSession else {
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

    private func join(_ expected: HandsFreeSession, active: FlowPreferences.Session?, pid: pid_t) throws {
        insertion = .pending
        guard expected.matches(active) else {
            log("hands-free session ended or changed before join")
            throw FlowFailure.interrupted
        }
        bind(FlowSession(joining: expected), paste: register(pid))
        log("joined existing hands-free session")
    }

    fileprivate func bind(_ hold: FlowSession, paste: FlowPaste) {
        claim.identify(hold)
        insertion = .pending
        // The session can be identified after we have already let go of it.
        guard !claim.letGo else { return }
        paste.follow()
        if hold.origin == .pushToTalk { paste.prepareShortcut() }
        promoteIfNeeded()
    }

    // Respond to Space itself. Either the key or the UUID can arrive first.
    private func promoteIfNeeded(proxy: CGEventTapProxy? = nil) {
        guard joining == nil, locked, !released, let paste = registration, paste.currentGesture,
              session?.origin != .handsFree else { return }
        let physicalSpaceOnHold = proxy != nil && session?.origin == .pushToTalk
        guard activation.pending || physicalSpaceOnHold else { return }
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
            guard activation.relaySpace(physicalSpaceOnHold: physicalSpaceOnHold, { paste.promote(proxy: proxy) }) else {
                log("lock relay unavailable")
                return
            }
            claim.relayedLock()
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

    public func start() async throws -> WisprTake {
        guard !superseded else { throw FlowFailure.interrupted }
        if let registration, session != nil {
            let primed = WisprTake(paste: registration, owner: self)
            take = primed
            return primed
        }
        let pid: pid_t
        let prefs: FlowPreferences
        do { (prefs, pid) = try Self.check() }
        catch let error as FlowFailure {
            switch error {
            case .missing, .stopped, .signedOut: break
            default: insertion = .pending
            }
            throw error
        }
        let active = prefs.activeDictationSession
        if let joining { try join(joining, active: active, pid: pid) }
        if firstFn != nil || active != nil { insertion = .pending }
        let paste = registration ?? register(pid)
        // Own the live shortcut before waiting for SQLite. Space and Fn-up
        // can both arrive while the history database is opening.
        let take = WisprTake(paste: paste, owner: self)
        self.take = take
        if joining != nil { return take }
        do { try await take.begin(active) }
        catch {
            paste.retire()
            throw error
        }
        return take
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

/// What Wispr heard. `stoppedAt` is set when it finished before the recording did.
public struct WisprText: Sendable, Equatable {
    public let text: String
    public let stoppedAt: TimeInterval?
}

/// The speech half of one recording. Wispr hears the microphone itself, so nothing is fed to it.
@MainActor public final class WisprTake {
    private let history = Task.detached { try WisprHistory() }
    private let paste: FlowPaste
    private let owner: WisprFlow
    private var session: FlowSession? { owner.session }
    private var stopping: Task<Void, Error>?
    private var ended = false

    fileprivate init(paste: FlowPaste, owner: WisprFlow) {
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
        if link != nil, session.origin == .pushToTalk {
            owner.log("push-to-talk predates start link; hands-free unconfirmed")
        }
        owner.bind(session, paste: paste)
        owner.log("following \(session.origin)")
    }

    fileprivate func begin(_ initial: FlowPreferences.Session?) async throws {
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
                owner.log("requesting hands-free start link")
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
            owner.log("no active session confirmed after activation")
            throw FlowFailure.unconfirmed
        }.value
    }

    public func cancel() async {
        guard !ended else { return }
        ended = true
        defer { paste.retire() }
        guard let session else { return }
        await Task {
            do {
                @MainActor func live() throws -> Bool {
                    try paste.currentGesture && FlowPreferences.read().activeDictationSession?.uuid == session.id
                }
                if owner.claim.ending == .escaped {
                    // The person's own Escape reached Wispr. Never send a second.
                    // Keep blocking its paste until the dictation has closed.
                    let deadline = ContinuousClock.now + (owner.claim.startedByUs ? .seconds(1) : .seconds(5))
                    while try live(), .now < deadline { try await Task.sleep(for: .milliseconds(35)) }
                }
                try await stop()
            } catch { owner.log("cancel failed") }
        }.value
    }

    // Stop on key release. Encoding, local speech and the last microphone
    // callback may finish later. All callers await the same request.
    fileprivate func requestStop() {
        guard stopping == nil, session != nil else { return }
        stopping = Task { try await stop() }
    }

    private func stop() async throws {
        let active = try FlowPreferences.read().activeDictationSession?.uuid
        guard paste.currentGesture, owner.claim.authorizeStop(active: active) else {
            owner.log("no stop sent")
            return
        }
        owner.log("request stop")
        try await send("stop")
    }

    public func finish() async throws -> WisprText {
        // Our screen failed, not their dictation. Leave it running and use the
        // clip's own audio, unless its words can now only reach us.
        if owner.claim.ending == .failed, owner.claim.letGo, !owner.interceptedPaste {
            ended = true
            paste.close()
            throw FlowFailure.released
        }
        guard !ended else { throw FlowFailure.interrupted }
        ended = true
        defer { paste.retire() }
        guard let session else { throw FlowFailure.interrupted }
        requestStop()
        try await stopping?.value
        return try await collect(session.id)
    }

    private func collect(_ id: String) async throws -> WisprText {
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
                    // The helper can finish before the recording. Only keep words
                    // from our own session, and never stretch them across the rest.
                    guard owner.prematureEnd == nil || !text.isEmpty else { throw FlowFailure.interrupted }
                    return WisprText(text: text, stoppedAt: owner.prematureEnd)
                }
            }
            try await Task.sleep(for: .milliseconds(8))
        }
        throw FlowFailure.timeout
    }
}
