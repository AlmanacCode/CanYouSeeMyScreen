import AppKit
import Coast

extension Stage {
    var checkpoint: Stage {
        switch self {
        case .trySay, .tryReplay: return .tryHold
        case .drawHeld, .drawReplay: return .drawAsk
        case .juniperHeld, .receiving, .manual, .pasted:
            return .juniperHold
        case .handsHeld, .handsLocked, .handsStop: return .handsHold
        case .reopen: return .screen
        default: return self
        }
    }
}
extension SetupController {
    static let checkpointKey = "setupCheckpoint"
    func persist(_ next: Stage, defaults: UserDefaults = .standard) {
        defaults.set(next.checkpoint.rawValue, forKey: Self.checkpointKey)
    }
    func restore(defaults: UserDefaults = .standard) {
        if let name = defaults.string(forKey: Self.checkpointKey), let state = Stage(rawValue: name)
        {
            view.flow.stage = state.checkpoint
            if state == .voice && !services.wispr { view.flow.stage = .apple }
        }
        // Only a later checkpoint can vouch for finishing the capture prompt.
        if stage.index <= Stage.direct.index {
            defaults.removeObject(forKey: Self.directKey)
        }
    }
    func startLessons() async throws {
        guard services.keys else { throw CocoaError(.fileReadNoPermission) }
        try await services.start(
            { [weak self] event in self?.shortcut(event) ?? false },
            pointer: { [weak self] p in
                guard let self else { return }
                point(view.convert(flight.window.convertPoint(fromScreen: p), from: nil))
            }, report: { [weak self] s in self?.report(s) })
        services.listen(stage.waiting && flight.window.isKeyWindow)
    }
    func resumeLessons(at target: Stage? = nil) {
        let destination = target ?? stage
        guard !measuring, destination.lesson else { return }
        requesting = true
        Task {
            defer { requesting = false }
            do { try await startLessons() } catch {
                if !services.keys {
                    recoverShortcut()
                } else {
                    move(.agents)
                    view.notice = "Check screen and microphone access, then try again."
                }
            }
        }
    }
    func recoverShortcut() {
        services.stop()
        recording = false
        view.flow.awaiting = nil
        interrupted = stage.checkpoint
        move(.keys)
        view.notice = "Turn on Accessibility for this app in System Settings."
    }
    @objc func cleanUp() {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        monitor?.cancel()
        stopGuide()
        handoff.cancel()
        stopShape()
        link?.invalidate()
        link = nil
        replay.stop()
        services.stop()
    }
}
