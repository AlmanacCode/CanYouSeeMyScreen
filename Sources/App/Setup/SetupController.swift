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
    // The closing flight crosses the menu bar. Nothing before it may sit that high.
    let flightLevel: NSWindow.Level
    let handoff: SettingsHandoff
    var guide: PermissionGuide?
    var clock: () -> Double = CACurrentMediaTime
    lazy var shape = SetupShape(flight.window.frame)
    var shapeClock: CADisplayLink?
    /// The window matches a shape that has stopped moving.
    var dressed = true
    let card = PermissionCard(frame: CGRect(origin: .zero, size: PermissionCard.size))
    let shade = CALayer()
    var settingsSeen = 0.0
    var settingsMoved = 0.0
    var switchedOn: Double?
    var monitor: Task<Void, Never>?
    var permissionRequest: Task<Void, Never>?
    var freshScreen: Bool?
    var probe: Task<Void, Never>?
    var nextProbe = 0.0
    var interrupted: Stage?
    var measuring = false
    var recording = false
    var stage: Stage { view.stage }
    init(
        _ services: any SetupServices, desk: (any SetupDesk)? = nil,
        finished: @escaping () -> Void
    ) {
        FirstLight.warm()
        self.services = services
        self.finished = finished
        flight = Flight(screen: .pointer)
        flightLevel = flight.window.level
        flight.window.level = .normal
        handoff = SettingsHandoff(desk ?? MacDesk(flight.window))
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
        let preferences = Preferences()
        view.autoPaste = preferences.autoPaste
        if !measuring {
            preferences.initializeRetention()
            restore()
            let currentGrants = grants
            if !currentGrants.contains(.screen) {
                UserDefaults.standard.removeObject(forKey: Self.directKey)
            }
            view.allowed = currentGrants
            view.flow.stage = transcription(SetupPermission.resume(stage, granted: currentGrants))
            // Setup is under way until its last step, whoever reopens the app.
            UserDefaults.standard.set(false, forKey: "setupComplete")
        }
        logStep(.welcome, stage, "event resume")
        window.title = "Can you see my screen?"
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.group)
        NotificationCenter.default.addObserver(
            self, selector: #selector(cleanUp), name: NSApplication.willTerminateNotification,
            object: nil)
        entered = clock()
        NSApp.setActivationPolicy(.regular)
        flight.card.layer?.addSublayer(view.firstLight.layer)
        flight.card.addSubview(view)
        handoff.desk.comeForward()
        view.scale = window.backingScaleFactor
        window.makeFirstResponder(view)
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
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appChanged),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        if !measuring {
            pollPermission()
            watchPermissions()
        }
        resumeLessons()
        Task {
            try? await Task.sleep(for: .seconds(HandoffTiming.arrive))
            handoff.confirmArrival()
        }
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
    @objc func resigned() {
        // Focus gates new lessons. An active hold still needs its release or hands-free stop.
        if recording {
            setupLog.notice("Setup lost focus during capture; keeping the stop shortcut active")
        } else {
            services.listen(false)
        }
    }
    @objc func appChanged() { handoff.update() }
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
        if handoff.away { comeBack() } else { stopGuide() }
        if from.permission != nil || next.permission != nil { view.allowed = grants }
        link?.preferredFrameRateRange = .default
        if !measuring { persist(interrupted ?? next) }
        if !recording { services.listen(view.reduced && next.waiting && flight.window.isKeyWindow) }
        view.notice = nil
        view.showingSkill = false
        view.focus = nil
        flight.window.makeFirstResponder(view)
        let continuingChat = from.chat && next.chat && next != .done
        if !continuingChat { entered = clock() }
        if view.reduced {
            view.lastSky = nil
            view.rise = 1
        }
        if !view.reduced && shape.pageInk == 0 {
            // The card grows back into the next page, so there are no words to change.
            view.flow.stage = next
            view.lastSky = from.sky
            view.targetSky = next.sky
            view.rise = 0
            view.opacity = 1
            view.elapsed = 0
            services.listen(next.waiting && flight.window.isKeyWindow)
        } else if !view.reduced
            && (from.index != next.index || next.replay || from == .bridge || from.replay
                || next == .reopen)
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
        move(transcription(flow.stage))
    }
    private func transcription(_ next: Stage) -> Stage {
        let apple = !view.hasChoice || UserDefaults.standard.bool(forKey: Self.choiceKey)
        return next == .voice && apple ? .apple : next
    }
    func check() {
        switch stage {
        case _ where (stage.waiting || recording) && !services.keys: recoverShortcut()
        case .handsLocked:
            if clock() - entered >= 1.5, CGEventSource.flagsState(.combinedSessionState).intersection([
                .maskControl, .maskSecondaryFn,
            ]).isEmpty {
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
        let now = clock()
        defer {
            render(now)
            let animating =
                swap != nil || !shape.settled || view.rise < 1 || recording
                || view.revealingPaste || view.animatingWave || (!view.reduced && (view.elapsed < 2 || view.flow.confirming))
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
        if view.flow.confirming, !view.reduced, let switchedOn, view.successTime < 1 {
            view.successTime = max(0, now - switchedOn)
            view.needsDisplay = true
        }
        let previous = view.elapsed
        view.elapsed = now - entered
        if stage == .handsStop && previous < SetupView.handsStopDelay + 0.2 &&
            (!view.reduced || previous < SetupView.handsStopDelay && view.elapsed >= SetupView.handsStopDelay) {
            view.needsDisplay = true
        }
        if !view.reduced
            && (view.animatingWave || view.revealingPaste || (view.elapsed < 2 && (stage.practice || stage == .ready || recording)))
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
            handoff.cancel()
            stopShape()
            link?.invalidate()
            replay.stop()
            flight.window.orderOut(nil)
            Task {
                await services.finishBeforeQuit()
                NSApp.terminate(nil)
            }
        case .minimize: if shape.atHome { flight.window.miniaturize(nil) }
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
            // The closing flight starts from the full window.
            if stage == .ready && !shape.atHome { return }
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
                    case .voice, .apple: await services.choose(wispr: stage == .voice)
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
                    case .login:
                        handoff.begin(card: flight.window.frame)
                        try await services.login()
                    case .ready:
                        monitor?.cancel()
                        link?.invalidate()
                        link = nil
                        services.stop()
                        UserDefaults.standard.removeObject(forKey: Self.checkpointKey)
                        UserDefaults.standard.set(true, forKey: "setupComplete")
                        flight.window.level = flightLevel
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
                } catch is LoginNeedsApproval {
                    guide = PermissionGuide()
                    view.notice = "Switch on Can You See My Screen in Login Items."
                } catch {
                    if handoff.away { comeBack() }
                    if stage == .agents && !services.keys {
                        recoverShortcut()
                    } else if stage == .login {
                        view.notice = "Couldn’t turn on Open at login. Try again."
                    } else {
                        view.notice =
                            "Check screen, microphone and shortcut access in System Settings. Try again."
                    }
                }
            }
        }
    }
}
