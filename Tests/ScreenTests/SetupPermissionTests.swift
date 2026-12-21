import AppKit
import Coast
import Testing

@testable import App

@Test func permissionDecisions() {
    for p in SetupPermission.allCases {
        #expect(p.decision(live: true, fresh: nil, refused: false, requested: false) == .allowed)
        #expect(p.decision(live: true, fresh: nil, refused: false, requested: true) == .advance)
    }
    #expect(
        SetupPermission.microphone.decision(live: false, fresh: nil, refused: true, requested: true)
            == .refused)
    #expect(
        SetupPermission.screen.decision(live: false, fresh: true, refused: false, requested: true)
            == .restart)
    #expect(
        SetupPermission.screen.decision(live: false, fresh: false, refused: false, requested: true)
            == .ask)
    #expect(SetupPermission.screen.guidance(found: false).contains("Drag"))
    #expect(SetupPermission.screen.guidance(found: true).contains("Switch on"))
}

@Test func permissionCheckpointAndHistory() {
    let all = Set(SetupPermission.allCases)
    #expect(SetupPermission.resume(.reopen, granted: all) == .screen)
    #expect(SetupPermission.resume(.tryStop, granted: all) == .tryHold)
    for p in all {
        #expect(SetupPermission.resume(.login, granted: all.subtracting([p])) == p.stage)
    }
    var flow = SetupFlow()
    flow.stage = .screen
    flow.next()
    #expect(flow.stage == .direct)
    flow.next()
    #expect(flow.stage == .keys)
    #expect(flow.stage.previous(wispr: true, apple: false) == .direct)
    #expect(Stage.agents.previous(wispr: true, apple: true) == .apple)
    #expect(Stage.agents.previous(wispr: false, apple: false) == .apple)
    #expect(Stage.agents.previous(wispr: true, apple: false) == .voice)
}

@Test func resetAllFailedLessons() {
    for step in [Stage.tryHold, .drawAsk, .juniperHold, .handsHold] {
        var flow = SetupFlow()
        flow.stage = step
        flow.shortcut(.down, at: 0)
        flow.tick(4)
        flow.awaiting = .tryReplay
        flow.resetLesson()
        #expect(flow.stage == step)
        #expect(flow.awaiting == nil)
    }
}

@MainActor @Test func permissionCards() throws {
    let settings = CGRect(x: 300, y: 220, width: 760, height: 640)
    let area = CGRect(x: 0, y: 0, width: 1440, height: 900)
    let origin = PermissionGuide.origin(settings, area, nil)
    #expect(!CGRect(origin: origin, size: PermissionCard.size).intersects(settings))
    guard let path = ProcessInfo.processInfo.environment["SETUP_PERMISSION_GALLERY"] else { return }
    _ = NSApplication.shared
    let view = SetupView(frame: Canvas.bounds)
    let parent = NSView(frame: Canvas.bounds)
    parent.addSubview(view)
    view.installButtons()
    let buttons = view.subviews.compactMap { $0 as? NSButton }
    #expect(buttons.map(\.isEnabled) == [true, true, false])
    #expect(buttons.prefix(2).allSatisfy { $0.target === view && $0.action != nil })
    for button in buttons.prefix(2) {
        let point = view.convert(CGPoint(x: button.frame.midX, y: button.frame.midY), to: parent)
        #expect(view.hitTest(point) === button)
    }
    let names =
        [
            "welcome", "mic", "screen", "reopen", "refused", "keys", "direct", "agents", "tryHold",
            "ready", "apple",
        ] + AccessGallery.states.keys.sorted()
    for name in names {
        let destination = URL(fileURLWithPath: path).appendingPathComponent(name + ".png")
        let rendered = try SetupView.gallery(["--setup-state", name, "--png", destination.path])
        #expect(rendered)
        #expect(FileManager.default.fileExists(atPath: destination.path))
    }
}
