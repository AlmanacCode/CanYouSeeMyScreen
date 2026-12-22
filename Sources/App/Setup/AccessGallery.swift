import AppKit
import Coast

@MainActor enum AccessGallery {
    static let states: [String: Stage] = [
        "fnFirst": .tryHold, "controlFirst": .tryHold, "words": .receiving,
        "silent": .tryReplay, "cancelled": .drawAsk, "failure": .drawAsk,
        "copyOnly": .ready, "silentChat": .pasted, "micAllowed": .mic, "screenAllowed": .screen, "directAllowed": .direct,
        "keysAllowed": .keys, "directRetry": .direct, "lessonRetry": .tryHold,
        "guideMissing": .screen, "guideFound": .screen, "guideMic": .refused, "guideKeys": .keys,
        "guideReopen": .screen, "guideNarrow": .screen,
    ]
    /// What the setup window shows at one moment of the trip to System Settings.
    static func shape(
        _ page: SetupView, _ card: PermissionCard, _ size: CGSize, pageInk: Double,
        cardInk: Double, scale: CGFloat
    ) -> CGImage {
        let bounds = CGRect(origin: .zero, size: size)
        let crop = SetupShape.crop(size, of: page.bounds.size)
        return Canvas.snapshot(bounds, scale: scale) {
            NSBezierPath(roundedRect: bounds, xRadius: Coast.unit, yRadius: Coast.unit).addClip()
            Canvas.group {
                Canvas.context.translateBy(x: -crop.x, y: -crop.y)
                page.firstLight.draw(page.sky, scale: scale)
                page.renderSky = false
                if pageInk > 0 {
                    Canvas.group(pageInk) {
                        page.draw(page.bounds)
                        page.drawButtons()
                    }
                }
            }
            guard cardInk > 0 else { return }
            Canvas.group(cardInk) {
                PermissionCard.shade.setFill()
                bounds.fill()
                Canvas.context.translateBy(
                    x: round((size.width - card.bounds.width) / 2),
                    y: round((size.height - card.bounds.height) / 2))
                card.draw(card.bounds)
            }
            Canvas.box(
                bounds, Coast.unit, .clear, Paint.keyBorder.withAlphaComponent(0.2 * cardInk))
        }
    }
    static func render(_ name: String, scale: CGFloat) -> CGImage? {
        guard let stage = states[name] else { return nil }
        if name.hasPrefix("guide"), let permission = stage.permission {
            let size = name == "guideNarrow" ? PermissionCard.tall : PermissionCard.size
            let card = PermissionCard(frame: CGRect(origin: .zero, size: size))
            let page = SetupView(frame: Canvas.bounds)
            page.stageFixture(stage, time: 10)
            if Bundle.main.bundleURL.pathExtension != "app",
                let icon = NSImage(contentsOfFile: "design/logo/app-icon-128.png")
            {
                card.appIcon = icon
            }
            card.message = SetupPermission.guidance
            card.detail = permission.detail(found: name == "guideFound")
            if name == "guideReopen" {
                card.message = SetupController.reopenCue
                card.detail = SetupController.laterCue
            }
            return shape(page, card, card.bounds.size, pageInk: 0, cardInk: 1, scale: scale)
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
