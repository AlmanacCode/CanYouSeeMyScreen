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
    var openedScreen = false
    var interrupted: Stage?
    var measuring = false
    var recording = false
    var stage: Stage { view.stage }
    init(_ services: any SetupServices, finished: @escaping () -> Void) {
        FirstLight.warm()
        self.services = services
        self.finished = finished
        flight = Flight(screen: .pointer)
        super.init()
        view.wantsLayer = true
        view.renderSky = false
        view.action = { [weak self] action, value in self?.handle(action, value) }

    }
    func show(measuring: Bool = false) {
        let window = flight.window
        view.reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        self.measuring = measuring
        if !measuring { restore() }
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
        view.hasChoice = services.wispr
        resumeLessons()
        Task {
            let found = await services.agents()
            view.flow.available = found
            view.flow.selected = found.sorted()
            view.agentScanComplete = true
            view.needsDisplay = true
        }
    }
    @objc func resigned() { services.listen(false) }
    @objc func returned() {
        flight.window.makeKey()
        if stage.waiting { services.listen(true) }
        guard openedScreen, stage == .screen, swap == nil else { return }
        openedScreen = false
        if !services.screen { move(.reopen) }
    }
    func move(_ next: Stage) {
        guard stage != next else { return }
        let from = stage
        link?.preferredFrameRateRange = .default
        if !measuring { persist(interrupted ?? next) }
        if !recording { services.listen(view.reduced && next.waiting) }
        view.notice = nil
        view.showingSkill = false
        view.focus = nil
        flight.window.makeFirstResponder(view)
        entered = CACurrentMediaTime()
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
            view.elapsed = 0
        }
        view.needsDisplay = true
    }
    func advance() {
        var flow = view.flow
        flow.next()
        if flow.stage == .voice && !view.hasChoice {
            services.choose(wispr: false)
            flow.next()
        }
        move(flow.stage)
    }
    func check() {
        switch stage {
        case .mic, .refused:
            if services.microphone == .authorized {
                advance()
            } else if services.microphone != .notDetermined {
                move(.refused)
            }
        case .screen, .reopen:
            if services.screen {
                openedScreen = false
                UserDefaults.standard.removeObject(forKey: "resumeScreenSetup")
                advance()
            }
        case .keys:
            if services.keys {
                if let interrupted {
                    self.interrupted = nil
                    move(interrupted)
                    guard interrupted != .agents else { return }
                    Task {
                        do { try await startLessons() } catch {
                            move(.agents)
                            view.notice = "Check permissions and try again."
                        }
                    }
                } else {
                    advance()
                }
            }
        case _ where (stage.waiting || recording) && !services.keys: recoverShortcut()
        case .handsLocked:
            if !CGEventSource.flagsState(.combinedSessionState).contains([
                .maskControl, .maskSecondaryFn,
            ]) {
                move(.handsStop)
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
            let animating = swap != nil || view.rise < 1 || recording
                || (!view.reduced && (view.elapsed < 2 || stage == .copied || stage == .pasted))
            let rate: Float = animating ? Float(flight.window.screen?.maximumFramesPerSecond ?? 60) : 12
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
        if recording {
            var flow = view.flow
            flow.tick(now)
            if flow.stage != stage { move(flow.stage) }
        }
        view.elapsed = now - entered
        if !view.reduced
            && ((view.elapsed < 2 && (stage.practice || stage == .ready || recording))
                || stage == .copied
                || stage == .pasted || stage == .juniperHeld)
        {
            view.needsDisplay = true
        }
    }
    func handle(_ action: Action, _ progress: Double) {
        guard action == .close || (!requesting && swap == nil) else { return }
        view.notice = nil
        switch action {
        case .close:
            link?.invalidate()
            replay.stop()
            flight.window.orderOut(nil)
            Task {
                await services.finishBeforeQuit()
                NSApp.terminate(nil)
            }
        case .minimize: flight.window.miniaturize(nil)
        case .voice(let wispr): move(wispr ? .voice : .apple)
        case .agent(let i):
            view.failedAgents[i] = nil
            view.notice = view.failedAgents.values.first
            view.flow.choose(i)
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
            requesting = true
            Task {
                defer {
                    requesting = false
                    view.needsDisplay = true
                }
                do {
                    switch stage {
                    case .mic, .refused, .keys, .screen, .reopen:
                        openedScreen = stage == .screen
                        try await services.request(stage)
                        check()
                        return
                    case .voice, .apple: services.choose(wispr: stage == .voice)
                    case .agents:
                        view.failedAgents.removeAll()
                        for index in view.flow.selected {
                            do { try await services.connect(index) } catch {
                                view.failedAgents[index] = error.localizedDescription
                            }
                        }
                        guard view.failedAgents.isEmpty else {
                            view.notice = view.flow.selected.compactMap { view.failedAgents[$0] }.first
                            return
                        }
                        try await startLessons()
                    case .tryReplay, .drawReplay: replay.pause()
                    case .login: try await services.login()
                    case .ready:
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
