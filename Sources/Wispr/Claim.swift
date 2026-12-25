import Foundation

/// What one recording may do to one dictation, in an app we do not control.
/// Every stop we send Wispr is decided here.
public struct Claim {
    /// Why our part is over. A failure is never dressed up as the person's choice.
    public enum Ending: Sendable { case stopped, escaped, slipped, failed }

    private let joined: Bool
    private(set) var session: FlowSession?
    private(set) var ending: Ending?
    private var relayed = false
    private var stopped = false

    init(joined: Bool) { self.joined = joined }

    /// We sent the command that began, or locked, the hands-free session.
    /// A hold the person started stays theirs, even with the screen added.
    var startedByUs: Bool {
        guard !joined, let session else { return false }
        return session.origin == .handsFree || relayed
    }

    /// The person's own dictation goes on without us. Wispr types it as usual.
    var letGo: Bool { (ending == .slipped || ending == .failed) && !startedByUs }

    /// The session can be identified after the recording has already ended.
    mutating func identify(_ session: FlowSession) { self.session = session }

    mutating func relayedLock() { relayed = true }

    /// The first ending wins. Returns false for any later one.
    mutating func end(_ ending: Ending) -> Bool {
        guard self.ending == nil else { return false }
        self.ending = ending
        return true
    }

    /// At most one stop, and only for the session we know. Only a person may
    /// end speech they started themselves. Anything else can only undo what we did.
    mutating func authorizeStop(active: String?) -> Bool {
        guard !stopped, let ending, let session, active == session.id,
              ending == .stopped || startedByUs else { return false }
        stopped = true
        return true
    }
}

/// Only a UUID observed during our press or after our own start request
/// can be attached to a recording. A replacement never inherits ownership.
struct FlowSession {
    enum Origin { case pushToTalk, handsFree }
    let id: String
    let origin: Origin
    let startedAt: Date

    init(joining session: WisprFlow.HandsFreeSession) {
        id = session.id
        origin = .handsFree
        startedAt = session.startedAt
    }

    init?(_ session: FlowPreferences.Session, firstFn: Date?, link: Date? = nil) {
        if session.startedSince(link) { origin = .handsFree }
        else if session.startedSince(firstFn) { origin = .pushToTalk }
        else { return nil }
        id = session.uuid
        startedAt = Date(timeIntervalSince1970: session.startTimestamp / 1000)
    }
}

// Never issue two starts. A link cannot promote an already active hold.
// If the confirmed UUID predates the link, a subsequent physical Space
// can still promote it. A delayed or unbound Space cannot make that call.
struct FlowActivation {
    private enum Route { case space, link }
    private var route: Route?
    var pending: Bool { route == nil }

    mutating func relaySpace(physicalSpaceOnHold: Bool = false, _ send: () -> Bool) -> Bool {
        guard pending || (route == .link && physicalSpaceOnHold), send() else { return false }
        route = .space
        return true
    }

    mutating func requestLink() -> Bool {
        guard pending else { return false }
        route = .link
        return true
    }
}
