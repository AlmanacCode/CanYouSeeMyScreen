import AppKit
import Coast

@MainActor enum AccessGallery {
    static let states: [String: Stage] = [
        "fnFirst": .tryHold, "controlFirst": .tryHold, "words": .receiving,
        "silent": .tryReplay, "cancelled": .drawAsk, "failure": .drawAsk,
        "copyOnly": .ready, "silentChat": .pasted, "micAllowed": .mic, "screenAllowed": .screen, "directAllowed": .direct,
        "keysAllowed": .keys, "directRetry": .direct, "lessonRetry": .tryHold,
        "guideMissing": .screen, "guideFound": .screen, "guideMic": .refused, "guideKeys": .keys,
    ]
    static func render(_ name: String, scale: CGFloat) -> CGImage? {
        guard let stage = states[name] else { return nil }
        if name.hasPrefix("guide"), let permission = stage.permission {
            let card = PermissionCard(frame: CGRect(origin: .zero, size: PermissionCard.size))
            if Bundle.main.bundleURL.pathExtension != "app",
                let icon = NSImage(contentsOfFile: "design/logo/app-icon-128.png")
            {
                card.appIcon = icon
            }
            card.message = permission.guidance(found: name == "guideFound")
            return Canvas.snapshot(card, scale: scale)
        }
        let view = SetupView(frame: Canvas.bounds)
        view.scale = scale
        view.installButtons()
        view.stageFixture(stage, time: 10)
        if name.hasSuffix("Allowed"), let permission = stage.permission {
            view.allowed.insert(permission)
        }
        if name == "directRetry" { view.notice = SetupController.directRetry }
        if name == "lessonRetry" { view.notice = SetupFlow.retry }
        if name == "copyOnly" { view.autoPaste = false }
        if name == "failure" { view.notice = "Check microphone access." }
        if name == "cancelled" { view.notice = "Recording cancelled." }
        if name == "silentChat" {
            view.flow.draft = String(view.flow.preview.drop(while: { !$0.isNewline }))
        }
        if name == "fnFirst" { view.flow.keys = .maskSecondaryFn }
        if name == "controlFirst" { view.flow.keys = .maskControl }
        if name == "words" { view.flow.draft = "Make this button bigger." }
        if name == "silent" {
            view.flow.transcript = ""
            try? view.loadPreview(.tryReplay)
        }
        return view.snapshot()
    }
}
