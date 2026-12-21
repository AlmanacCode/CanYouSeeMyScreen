import AppKit
import Coast
import Motion
import Shortcut

@MainActor final class SetupController: NSObject {
    let services: any SetupServices
    let flight: Flight
    let view = SetupView(frame: Canvas.bounds)
    let finished: () -> Void
    lazy var replay = RecordingPlayer(frame: .zero)
    var link: CADisplayLink?
    var lastCheck = 0.0
    var entered = 0.0
    var swap: (Stage, Stage, Double)?
    var requesting = false
    lazy var normalLevel = flight.window.level
    var guide: PermissionGuide?
    var monitor: Task<Void, Never>?
    var permissionRequest: Task<Void, Never>?
    var freshScreen: Bool?
    var probe: Task<Void, Never>?
    var nextProbe = ContinuousClock.now
    var interrupted: Stage?
    var measuring = false
    let archive = Archive()
    var recording = false
    var stage: Stage { view.stage }
    init(_ services: any SetupServices, finished: @escaping () -> Void) {
        FirstLight.warm()
        self.services = services
        self.finished = finished
        flight = Flight(screen: .pointer)
        super.init()
        view.installButtons()
        view.wantsLayer = true
        view.renderSky = false
        view.action = { [weak self] action, value in self?.handle(action, value) }

    }
    func show(measuring: Bool = false) {
        let window = flight.window
        view.reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        self.measuring = measuring
        view.hasChoice = services.wispr
        view.autoPaste = Preferences().autoPaste
        if !measuring {
            restore()
            let currentGrants = grants
            if !currentGrants.contains(.screen) {
                UserDefaults.standard.removeObject(forKey: Self.directKey)
            }
            view.allowed = currentGrants
            view.flow.stage = SetupPermission.resume(stage, granted: currentGrants)
            pollPermission()
            watchPermissions()
        }
        logStep(.welcome, stage, "event resume")
        window.title = "Can you see my screen?"
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.group)
        NotificationCenter.default.addObserver(
            self, selector: #selector(cleanUp), name: NSApplication.willTerminateNotification,
            object: nil)
        entered = CACurrentMediaTime()
        NSApp.setActivationPolicy(.regular)
        flight.card.layer?.addSublayer(view.firstLight.layer)
        flight.card.addSubview(view)
        window.makeKeyAndOrderFront(nil)
        view.scale = window.backingScaleFactor
        window.makeFirstResponder(view)
        NSApp.activate()
        rescale()
        window.displayIfNeeded()
        flight.warm()
        FirstLight.warmRows(scale: view.scale)
        Task {
            let logos = (0..<Layout.agents.count).map { "agents\($0)" }
            await Canvas.preload(
                ["voice0", "voice1", "juniperHold0", "juniperSmall", "tryHold0", "drawHeld0"]
                    + logos)
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(visibility),
            name: NSWindow.didChangeOcclusionStateNotification, object: window)
        NotificationCenter.default.addObserver(
            self, selector: #selector(rescale),
            name: NSWindow.didChangeBackingPropertiesNotification, object: window)
        if measuring && !CommandLine.arguments.contains("--idle-cost") { return }
        link = view.displayLink(target: self, selector: #selector(frame))
        link?.add(to: .main, forMode: .common)
        NotificationCenter.default.addObserver(
            self, selector: #selector(resigned), name: NSApplication.didResignActiveNotification,
            object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(returned), name: NSApplication.didBecomeActiveNotification,
            object: nil)
        resumeLessons()
        Task {
            let found = await services.agents()
            view.flow.available = found
            let saved = UserDefaults.standard.array(forKey: Self.agentsKey) as? [Int]
            view.flow.selected = (saved ?? found.sorted()).filter(found.contains)
            let explicit = UserDefaults.standard.array(forKey: Self.explicitKey) as? [Int] ?? []
            view.flow.explicit = explicit.filter(view.flow.selected.contains)
            view.agentScanComplete = true
            view.needsDisplay = true
        }
    }
    @objc func resigned() { services.listen(false) }
    @objc func returned() {
        flight.window.makeKey()
        if stage.waiting { services.listen(true) }
        pollPermission()
    }
    func move(_ next: Stage, reason: String = "button") {
        guard stage != next else { return }
        let from = stage
        logStep(from, next, reason)
        if from.lesson && !next.lesson { services.stop() }
        if from.permission != nil { stopGuide() }
        if next.permission != nil { view.allowed = grants }
        link?.preferredFrameRateRange = .default
        if !measuring { persist(interrupted ?? next) }
        if !recording { services.listen(view.reduced && next.waiting) }
        view.notice = nil
        view.showingSkill = false
        view.focus = nil
        flight.window.makeFirstResponder(view)
        let continuingChat = from.chat && next.chat && next != .done
        if !continuingChat { entered = CACurrentMediaTime() }
        if view.reduced {
            view.lastSky = nil
            view.rise = 1
        }
        if !view.reduced
            && (from.index != next.index || next.replay || from == .bridge || from.replay)
        {
            swap = (from, next, entered)
        } else {
            view.flow.stage = next
            if from.replay { replay.update(view) }
            if !continuingChat { view.elapsed = 0 }
        }
        view.needsDisplay = true
    }
    func advance() {
        var flow = view.flow
        flow.next()
        if flow.stage == .voice
            && (!view.hasChoice || UserDefaults.standard.bool(forKey: Self.choiceKey))
        {
            flow.stage = .apple
        }
        move(flow.stage)
    }
    func check() {
        switch stage {
        case _ where (stage.waiting || recording) && !services.keys: recoverShortcut()
        case .handsLocked:
            if !CGEventSource.flagsState(.combinedSessionState).contains([
                .maskControl, .maskSecondaryFn,
            ]) {
                move(.handsStop, reason: "event keys released")
            }
        default: break
        }
    }
    var lastSkyTime = 0.0
    var previousSky: SkyFrame?
    @objc func visibility() {
        let hidden = !flight.window.occlusionState.contains(.visible)
        link?.isPaused = hidden
        if stage.replay { replay.occluded(hidden) }
        if link?.isPaused == false { rescale() }
    }
    @objc func rescale() {
        guard !flight.card.isHidden else { return }
        view.scale = flight.window.backingScaleFactor
        view.needsDisplay = true
        let sky = view.sky
        previousSky = sky
        view.firstLight.present(sky, scale: view.scale)
    }
    func render(_ now: Double) {
        let ambient = !view.reduced && now - lastSkyTime >= 1.0 / 12
        if ambient {
            view.clock = now
            lastSkyTime = now
        }
        let sky = view.sky
        guard sky != previousSky else { return }
        previousSky = sky
        view.firstLight.present(sky, scale: flight.window.backingScaleFactor)
    }
    @objc func frame() {
        let now = CACurrentMediaTime()
        defer {
            render(now)
            let animating =
                swap != nil || view.rise < 1 || recording
                || view.revealingPaste || (!view.reduced && view.elapsed < 2)
            let rate: Float =
                animating ? Float(flight.window.screen?.maximumFramesPerSecond ?? 60) : 12
            if link?.preferredFrameRateRange.preferred != rate {
                link?.preferredFrameRateRange = .init(minimum: rate, maximum: rate, preferred: rate)
            }
        }
        if let (from, to, start) = swap {
            let t = now - start
            view.transition(from: from, to: to, time: t)
            if from.replay || (to.replay && stage == to) { replay.update(view) }
            view.needsDisplay = true
            if t >= Layout.swap + Layout.duration {
                swap = nil
                entered = start + Layout.swap
                services.listen(to.waiting && flight.window.isKeyWindow)
            }
            return
        }
        if view.rise < 1 {
            view.rise = 1 - (1 - view.rise) * Layout.skySettle
            if view.rise > 0.999 { view.rise = 1 }
            view.needsDisplay = true
        }
        if !requesting && (now - lastCheck > 0.3 || stage == .handsLocked) {
            lastCheck = now
            check()
        }
        if stage.replay { replay.update(view) }
        if stage.waiting || recording {
            if view.flow.updateKeys(CGEventSource.flagsState(.combinedSessionState)) {
                view.needsDisplay = true
            }
        }
        view.elapsed = now - entered
        if !view.reduced
            && (view.revealingPaste || (view.elapsed < 2 && (stage.practice || stage == .ready || recording)))
        {
            view.needsDisplay = true
        }
    }
    func handle(_ action: Action, _ progress: Double) {
        guard action == .close || action == .minimize || (!requesting && swap == nil) else {
            return
        }
        view.notice = nil
        switch action {
        case .back, .forward: navigate(back: action == .back)
        case .close:
            monitor?.cancel()
            stopGuide()
            link?.invalidate()
            replay.stop()
            flight.window.orderOut(nil)
            Task {
                await services.finishBeforeQuit()
                NSApp.terminate(nil)
            }
        case .minimize: flight.window.miniaturize(nil)
        case .voice(let wispr):
            guard view.hasChoice || !wispr else { return }
            UserDefaults.standard.set(!wispr, forKey: Self.choiceKey)
            move(wispr ? .voice : .apple)
        case .agent(let i):
            view.failedAgents[i] = nil
            view.notice = view.failedAgents.values.first
            view.flow.choose(i)
            UserDefaults.standard.set(view.flow.selected, forKey: Self.agentsKey)
            UserDefaults.standard.set(view.flow.explicit, forKey: Self.explicitKey)
            view.needsDisplay = true
        case .skill:
            view.showingSkill.toggle()
            if !view.showingSkill { view.notice = view.failedAgents.values.first }
            view.focus = nil
            view.needsDisplay = true
        case .seek: replay.seek(progress)
        case .play: replay.toggle()
        case .skip: if stage == .login { advance() }
        case .advance:
            if stage.permission != nil {
                authorize()
                return
            }
            if stage == .agents && !view.agentScanComplete { return }
            if stage.index > Stage.keys.index {
                let needed = SetupPermission.resume(stage, granted: grants)
                if needed.permission != nil {
                    services.stop()
                    move(needed)
                    return
                }
            }
            requesting = true
            Task {
                defer {
                    requesting = false
                    view.needsDisplay = true
                }
                do {
                    switch stage {
                    case .voice, .apple: services.choose(wispr: stage == .voice)
                    case .agents:
                        view.failedAgents.removeAll()
                        for index in view.flow.selected {
                            do { try await services.connect(index) } catch {
                                view.failedAgents[index] = error.localizedDescription
                            }
                        }
                        guard view.failedAgents.isEmpty else {
                            view.notice =
                                view.flow.selected.compactMap { view.failedAgents[$0] }.first
                            return
                        }
                        try await startLessons()
                    case .tryReplay, .drawReplay: replay.pause()
                    case .login: try await services.login()
                    case .ready:
                        monitor?.cancel()
                        link?.invalidate()
                        link = nil
                        services.stop()
                        UserDefaults.standard.removeObject(forKey: Self.checkpointKey)
                        UserDefaults.standard.set(true, forKey: "setupComplete")
                        flight.fly(view.snapshot(), menu: services.menuWindow) { [self] in
                            NSApp.setActivationPolicy(.accessory)
                            view.firstLight.layer.removeFromSuperlayer()
                            view.removeFromSuperview()
                            Canvas.releaseArtwork()
                            finished()
                        }
                        return
                    default: break
                    }
                    advance()
                } catch {
                    if stage == .agents && !services.keys {
                        recoverShortcut()
                    } else if stage == .login {
                        view.notice = "Allow the app in Login Items, then try again."
                    } else {
                        view.notice =
                            "Check screen, microphone and shortcut access in System Settings. Try again."
                    }
                }
            }
        }
    }
}
