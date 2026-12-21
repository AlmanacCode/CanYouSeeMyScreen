import AppKit
import Coast

@MainActor enum AccessGallery {
    static let states: [String: Stage] = [
        "micAllowed": .mic, "screenAllowed": .screen, "directAllowed": .direct,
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
        if name == "lessonRetry" { view.notice = SetupController.lessonRetry }
        return view.snapshot()
    }
}
