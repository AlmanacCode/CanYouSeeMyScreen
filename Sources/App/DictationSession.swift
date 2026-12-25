import CoreGraphics
import Foundation
import Transcription
import Wispr

/// Fn belongs to Wispr. Until a screen gesture commits, observe identity only.
/// No microphone, paste interception or recording is opened here.
@MainActor final class HandsFreeIntent {
    typealias Snapshot = WisprFlow.HandsFreeSession
    private let lookup: @MainActor (Date) -> Snapshot?
    private var firstFn: Date?

    init(lookup: @escaping @MainActor (Date) -> Snapshot? = WisprFlow.handsFreeSession(since:)) {
        self.lookup = lookup
    }
    private var observed: WisprFlow.HandsFreeSession?
    private var discovery: Task<Void, Never>?
    // Shortcut callbacks enqueue the actual start. Bind the handoff to that
    // exact event, even if onboarding or permissions reject it downstream.
    private var accepted: (time: UInt64, session: WisprFlow.HandsFreeSession)?

    func pressedFunction() {
        reset()
        firstFn = Date()
    }

    func reset() {
        discovery?.cancel()
        discovery = nil
        observed = nil
    }

    func observe() -> Bool {
        guard let firstFn else { return false }
        reset()
        discovery = Task { [weak self, lookup] in
            defer { if !Task.isCancelled { self?.discovery = nil } }
            // Wispr publishes its session asynchronously. Stop reading as
            // soon as it appears. Never follow a later replacement.
            let deadline = ContinuousClock.now + .seconds(2)
            while !Task.isCancelled, .now < deadline {
                if let session = lookup(firstFn) {
                    self?.observed = session
                    return
                }
                do { try await Task.sleep(for: .milliseconds(50)) } catch { return }
            }
        }
        return true
    }

    func accept(at time: UInt64) -> Bool {
        // A quick Control release can beat the first scheduled read. It
        // can pin a live session only while discovery is still outstanding.
        guard let firstFn, let live = lookup(firstFn),
              observed.map({ $0 == live }) ?? (discovery != nil) else { return false }
        reset()
        accepted = (time, live)
        return true
    }

    func consume(at time: UInt64) -> WisprFlow.HandsFreeSession? {
        defer { accepted = nil }
        return accepted?.time == time ? accepted?.session : nil
    }
}

/// One speech session owns the provider and its keyboard lifecycle.
/// Screen capture supplies only the audio starting at the video boundary.
@MainActor final class DictationSession {
    let flow: WisprFlow
    private let useWispr: Bool
    private(set) var dismissal: Task<Void, Never>?
    private(set) var speech: Task<Dictation.Result, Never>?

    init(press: UInt64?, start: UInt64, joining: WisprFlow.HandsFreeSession?, log: TakeLog, autoPaste: Bool) {
        let now = DispatchTime.now().uptimeNanoseconds
        let firstFn = press.map { Date().addingTimeInterval(-Double(now - min(now, $0)) / 1e9) }
        useWispr = joining != nil || Dictation.Choice.selected == .wispr
        flow = WisprFlow(firstFn: firstFn, functionLast: press == start, joining: joining)
        log.write("take", "engine \(useWispr ? "wispr" : "apple") autoPaste=\(autoPaste)")
        flow.log = { [log] message in log.write("wispr", message) }
        if useWispr {
            flow.prepareHold()
        } else {
            dismissal = flow.dismissPushToTalk(minimumHold: .seconds(TakeEnding.minimumHold))
        }
    }

    func attach(_ stream: AsyncStream<AudioChunk>) {
        speech = Task { [flow, useWispr] in
            await Dictation.record(stream, primary: useWispr ? WisprEngine(flow: flow) : nil, local: Dictation.apple,
                                   joined: { useWispr && flow.joined })
        }
    }

    func lock(proxy: CGEventTapProxy? = nil) {
        if useWispr { flow.lock(proxy: proxy) }
    }

    /// Wispr may still act on this take, so an Escape is Wispr's to hear.
    var wantsEscape: Bool { useWispr && flow.mayInsertWords }

    func end(_ ending: TakeEnding, cause: TakeCause) {
        flow.end(cause == .failure ? .failed : cause == .escape ? .escaped : ending == .tooShort ? .slipped : .stopped)
        if ending != .save {
            dismissal?.cancel()
            speech?.cancel()
        }
    }
}
