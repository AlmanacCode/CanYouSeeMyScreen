import AppKit
import Coast
import Shortcut

extension SetupTiming {
    func exercise(_ setup: SetupController) async {
        let window = flight.window
        print("pointer screen", window.screen == NSScreen.pointer)
        view.flow.stage = .drawAsk
        let initial = window.frame.origin
        for screen in NSScreen.screens {
            window.setFrameOrigin(
                CGPoint(
                    x: screen.frame.midX - view.frame.width / 2,
                    y: screen.frame.midY - view.frame.height / 2))
            try? await Task.sleep(for: .milliseconds(250))
            print(
                "screen", Int(screen.frame.width), Int(screen.frame.height),
                window.backingScaleFactor, window.screen == screen, view.stage.rawValue,
                view.firstLight.layer.drawableSize)
        }
        window.setFrameOrigin(initial)
        let suite = "setup-test-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        var count = 0
        for stage in Stage.allCases {
            setup.persist(stage, defaults: defaults)
            view.flow = SetupFlow()
            setup.restore(defaults: defaults)
            if setup.stage.index == stage.index { count += 1 }
        }
        defaults.removePersistentDomain(forName: suite)
        print("checkpoint round trips", count, Stage.allCases.count)
        let saved = view.action
        var invoked: Action?
        view.action = { item, _ in invoked = item }
        func key(_ code: UInt16, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: code == 9 ? "v" : "",
                charactersIgnoringModifiers: code == 9 ? "v" : "", isARepeat: false, keyCode: code)!
        }
        for stage in Stage.allCases {
            view.stageFixture(stage, time: 10)
            view.fixture = false
            view.focus = nil
            view.display()
            let labels = (view.accessibilityChildren() as? [AccessibleControl] ?? []).compactMap {
                $0.accessibilityLabel()
            }
            var ok =
                labels.count == view.targets.count + 3 && labels.allSatisfy { !$0.isEmpty }
                && view.accessibilityLabel()?.isEmpty == false
            for (item, _) in view.targets {
                view.keyDown(with: key(48))
                ok = ok && view.focus == item
            }
            if !view.targets.isEmpty {
                view.keyDown(with: key(48))
                view.keyDown(with: key(48, .shift))
                ok = ok && view.focus == view.targets.last?.0
            }
            view.focus = nil
            invoked = nil
            if stage == .copied {
                _ = view.performKeyEquivalent(with: key(9, .command))
            } else {
                view.keyDown(with: key(36))
            }
            if view.targets.contains(where: { $0.0 == .advance }) { ok = ok && invoked == .advance }
            print("controls", stage.rawValue, ok, labels.joined(separator: " | "))
        }
        view.action = saved
        view.flow = SetupFlow()
        view.flow.stage = .tryHold
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        try? await Task.sleep(for: .milliseconds(180))
        window.makeKey()
        view.needsDisplay = true
        view.displayIfNeeded()
        print("active", NSApp.isActive, "key", window.isKeyWindow)
        var probe = SetupFlow()
        probe.stage = .tryHold
        let monitor = ShortcutMonitor { event, time in
            probe.shortcut(event, at: Double(time) / 1e9)
            _ = setup.shortcut(event, time)
            print("tap", event, "model", probe.stage.rawValue, "window", setup.stage.rawValue)
        }
        if AXIsProcessTrusted() && monitor.start() {
            let source = CGEventSource(stateID: .privateState)
            func post(_ key: CGKeyCode, _ flags: CGEventFlags) {
                let e = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true)!
                e.type = .flagsChanged
                e.flags = flags
                e.post(tap: .cghidEventTap)
            }
            post(59, .maskControl)
            try? await Task.sleep(for: .milliseconds(170))
            post(63, [.maskControl, .maskSecondaryFn])
            try? await Task.sleep(for: .milliseconds(65))
            print("posted chord", probe.stage.rawValue, setup.stage.rawValue, window.isKeyWindow)
            post(63, .maskControl)
            post(59, [])
            try? await Task.sleep(for: .milliseconds(120))
            monitor.stop()
        } else {
            print("No Accessibility grant for the event tap")
        }
        NSApp.terminate(nil)
    }
}
