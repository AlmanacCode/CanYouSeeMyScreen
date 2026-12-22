import AVFoundation
import AppKit

extension SetupController {
    static let directRetry = "Choose Allow when macOS asks. If needed, go Back to check the switch."
    static let directKey = "setupVerifiedDirectAccess"
    static let choiceKey = "setupApple"
    static let explicitKey = "setupExplicitAgents"
    static let agentsKey = "setupAgents"
    var grants: Set<SetupPermission> {
        var result = Set<SetupPermission>()
        if services.microphone == .authorized { result.insert(.microphone) }
        if services.screen {
            result.insert(.screen)
            if UserDefaults.standard.bool(forKey: Self.directKey) { result.insert(.direct) }
        }
        if services.keys { result.insert(.shortcut) }
        return result
    }
    func stopGuide() {
        permissionRequest?.cancel()
        permissionRequest = nil
        guide?.hide()
        guide = nil
        freshScreen = nil
        switchedOn = nil
        probe?.cancel()
        probe = nil
    }

    func watchPermissions() {
        monitor = Task { [weak self] in
            while !Task.isCancelled {
                self?.pollPermission()
                try? await Task.sleep(for: .seconds(self?.untilNextPoll ?? 0))
            }
        }
    }
    var untilNextPoll: Double {
        let now = clock()
        // Keep up while the person drags System Settings, and end the settle on time.
        let pause = guide != nil && now - settingsMoved < 0.5 ? 1.0 / 30 : 0.175
        guard let switchedOn else { return pause }
        if view.flow.confirming {
            return min(pause, max(0.01, switchedOn + HandoffTiming.confirmation - now))
        }
        return min(pause, max(0.01, switchedOn + HandoffTiming.settle - now))
    }
    func pollPermission() {
        handoff.update()
        defer { reshape() }
        guard swap == nil else { return }
        if stage == .login { pollLogin() }
        guard let permission = stage.permission else { return }
        let live = grants.contains(permission)
        if view.flow.confirming {
            if live {
                guard shape.atHome else { return }
                let now = clock()
                if switchedOn == nil { switchedOn = now }
                if let switchedOn, now - switchedOn >= HandoffTiming.confirmation {
                    completePermission()
                }
                return
            }
            view.flow.confirming = false
            switchedOn = nil
        }
        if permission == .direct && !services.screen {
            if view.flow.sampled {
                view.flow.sampled = false
                view.needsDisplay = true
            }
            if view.allowed.contains(.direct) {
                UserDefaults.standard.removeObject(forKey: Self.directKey)
            }
        }
        // macOS offers Quit & Reopen itself. Point at that, and keep ours for later.
        let reopen = !live && freshScreen == true
        follow(
            permission.rawValue,
            reopen ? Self.reopenCue : SetupPermission.guidance,
            { reopen ? Self.laterCue : permission.detail(found: $1) })
        if permission == .screen && !live {
            if UserDefaults.standard.bool(forKey: Self.directKey) {
                UserDefaults.standard.removeObject(forKey: Self.directKey)
            }
            if guide != nil && probe == nil && clock() >= nextProbe && !handoff.prompt
                && (handoff.front != .other || handoff.settings == nil)
            {
                nextProbe = clock() + 1
                probe = Task { [weak self, services] in
                    let fresh = await services.screenAfterReopening()
                    guard !Task.isCancelled, let self else { return }
                    self.probe = nil
                    freshScreen = fresh
                }
            }
        }
        let decision = permission.decision(
            live: live, fresh: live ? nil : freshScreen,
            refused: services.microphone != .notDetermined,
            requested: permission != .direct
                && (guide != nil || !view.allowed.contains(permission) || !view.flow.revisiting)
        )
        if view.allowed.contains(permission) != live && decision != .advance {
            if live { view.allowed.insert(permission) } else { view.allowed.remove(permission) }
            view.needsDisplay = true
        }
        if decision != .advance { switchedOn = nil }
        switch decision {
        case .advance:
            guard landed() else { return }
            confirm(permission)
        case .restart:
            // The macOS offer sits on System Settings, so ours waits until that has closed.
            guard handoff.settings == nil, !handoff.prompt,
                clock() - settingsSeen >= HandoffTiming.gone, handoff.desk.settingsClosed
            else { return }
            comeBack()
            move(.reopen)
        case .refused:
            if stage == .mic {
                comeBack()
                move(.refused)
            }
        case .ask, .allowed: break
        }
    }
    /// The person sees the switch land before the card grows back.
    private func landed() -> Bool {
        guard handoff.settings != nil else { return true }
        let now = clock()
        let start = switchedOn ?? now
        switchedOn = start
        return now - start >= HandoffTiming.settle - 0.001
    }
    func pollLogin() {
        guard guide != nil, handoff.away else { return }
        follow("Login Items & Extensions", SetupPermission.guidance, { _, _ in "Turn on the switch to open at login." })
        if switchedOn != nil {
            // Moving on also brings the window back.
            if landed() { advance() }
            return
        }
        guard probe == nil && clock() >= nextProbe else { return }
        nextProbe = clock() + 0.35
        probe = Task { [weak self, services] in
            let enabled = await services.opensAtLogin()
            guard !Task.isCancelled, let self else { return }
            probe = nil
            if enabled { switchedOn = clock() }
        }
    }
    private func confirm(_ permission: SetupPermission) {
        comeBack()
        view.allowed.insert(permission)
        view.flow.confirming = true
        view.successTime = 0
        view.focus = nil
        view.notice = nil
        view.needsDisplay = true
        switchedOn = shape.atHome ? clock() : nil
    }
    func completePermission() {
        if stage == .keys, let interrupted {
            self.interrupted = nil
            move(interrupted)
            if interrupted.lesson { resumeLessons(at: interrupted) }
        } else {
            advance()
        }
    }
    func authorize() {
        guard let permission = stage.permission, !view.flow.confirming else { return }
        if grants.contains(permission) {
            if permission != .direct && (!view.flow.revisiting || !view.allowed.contains(permission)) {
                pollPermission()
                return
            }
            stopGuide()
            completePermission()
            return
        }
        if stage == .direct {
            guard services.screen else {
                move(.screen)
                return
            }
            if view.flow.sampled {
                guard !handoff.desk.promptVisible else { return }
                UserDefaults.standard.set(true, forKey: Self.directKey)
                confirm(.direct)
                return
            }
            requesting = true
            // Keep setup in place under the prompt. There is no trip to Settings here.
            permissionRequest = Task {
                defer { requesting = false }
                do {
                    try await ScreenProbe.direct(on: flight.window.screen?.id ?? CGMainDisplayID())
                    guard !Task.isCancelled else { return }
                    guard services.screen else {
                        move(.screen)
                        return
                    }
                    view.flow.sampled = true
                    view.needsDisplay = true
                } catch {
                    guard !Task.isCancelled else { return }
                    view.notice = Self.directRetry
                    view.needsDisplay = true
                    if !services.screen { move(.screen) }
                }
            }
            return
        }
        let current = stage
        stopGuide()
        // The first microphone request is a macOS prompt, with no trip to System Settings.
        let prompt = current == .mic && services.microphone == .notDetermined
        if current != .reopen && !prompt {
            guide = PermissionGuide()
            handoff.begin(card: flight.window.frame)
        }
        permissionRequest = Task { [weak self] in
            guard let self else { return }
            do {
                try await services.request(current)
                guard !Task.isCancelled else { return }
                pollPermission()
            } catch {
                guard !Task.isCancelled else { return }
                comeBack()
                view.notice = "Open System Settings and choose Privacy & Security."
                view.needsDisplay = true
            }
        }
    }
}
