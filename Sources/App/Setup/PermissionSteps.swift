import AVFoundation
import AppKit

extension SetupController {
    static let directRetry = "Choose Allow when macOS asks. If needed, go Back to check the switch."
    static let lessonRetry = "Hold fn and control, then speak and try again."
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
        probe?.cancel()
        probe = nil
        flight.window.level = normalLevel
    }

    func watchPermissions() {
        monitor = Task { [weak self] in
            while !Task.isCancelled {
                self?.pollPermission()
                try? await Task.sleep(for: .milliseconds(175))
            }
        }
    }
    func pollPermission() {
        guard swap == nil, let permission = stage.permission else { return }
        guide?.follow(permission)
        let live = grants.contains(permission)
        if permission == .screen && !live {
            if UserDefaults.standard.bool(forKey: Self.directKey) {
                UserDefaults.standard.removeObject(forKey: Self.directKey)
            }
            if guide != nil && probe == nil && ContinuousClock.now >= nextProbe
                && (NSWorkspace.shared.frontmostApplication?.bundleIdentifier
                    == SetupSettings.bundleID || NSApp.isActive)
                && !SetupSettings.promptShowing()
            {
                nextProbe = .now + .seconds(1)
                probe = Task { [weak self] in
                    let fresh = await ScreenProbe.fresh()
                    guard !Task.isCancelled, let self else { return }
                    self.probe = nil
                    freshScreen = fresh
                }
            }
        }
        let decision = permission.decision(
            live: live, fresh: live ? nil : freshScreen,
            refused: services.microphone != .notDetermined,
            requested: guide != nil || (!view.allowed.contains(permission) && permission != .direct)
        )
        if view.allowed.contains(permission) != live {
            if live { view.allowed.insert(permission) } else { view.allowed.remove(permission) }
            view.needsDisplay = true
        }
        switch decision {
        case .advance:
            stopGuide()
            NSApp.activate()
            flight.window.makeKeyAndOrderFront(nil)
            completePermission()
        case .restart:
            stopGuide()
            NSApp.activate()
            flight.window.makeKeyAndOrderFront(nil)
            move(.reopen)
        case .refused: if stage == .mic { move(.refused) }
        case .ask, .allowed: break
        }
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
        guard let permission = stage.permission else { return }
        if grants.contains(permission) {
            stopGuide()
            completePermission()
            return
        }
        if stage == .direct {
            guard services.screen else {
                move(.screen)
                return
            }
            requesting = true
            Task {
                defer { requesting = false }
                do {
                    try await ScreenProbe.direct(on: flight.window.screen?.id ?? CGMainDisplayID())
                    UserDefaults.standard.set(true, forKey: Self.directKey)
                    advance()
                } catch {
                    view.notice = Self.directRetry
                    view.needsDisplay = true
                    if !services.screen { move(.screen) }
                }
            }
            return
        }
        let current = stage
        stopGuide()
        if current != .reopen {
            guide = PermissionGuide()
            flight.window.level = .normal
        }
        permissionRequest = Task { [weak self] in
            guard let self else { return }
            do {
                try await services.request(current)
                guard !Task.isCancelled else { return }
                pollPermission()
            } catch {
                guard !Task.isCancelled else { return }
                stopGuide()
                view.notice = "Open System Settings and choose Privacy & Security."
                view.needsDisplay = true
            }
        }
    }
}
