import AppKit
import Coast

extension Stage {
    var checkpoint: Stage {
        switch self {
        case .trySay, .tryStop, .tryReplay: return .tryHold
        case .drawHeld, .drawTracing, .drawStop, .drawReplay: return .drawAsk
        case .juniperHeld, .juniperCircle, .juniperCircled, .juniperStop, .copied, .pasted:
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
        if defaults.bool(forKey: "resumeScreenSetup") {
            defaults.removeObject(forKey: "resumeScreenSetup")
            view.flow.stage = .screen
            return
        }
        if let name = defaults.string(forKey: Self.checkpointKey), let state = Stage(rawValue: name)
        {
            view.flow.stage = state.checkpoint
            if state == .voice && !services.wispr { view.flow.stage = .apple }
        }
    }
    func startLessons() async throws {
        guard services.keys else { throw CocoaError(.fileReadNoPermission) }
        try await services.start(
            { [weak self] e, t in self?.shortcut(e, t) },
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
        monitor?.cancel()
        stopGuide()
        link?.invalidate()
        link = nil
        replay.stop()
        services.stop()
    }
}
