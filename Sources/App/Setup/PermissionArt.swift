import AppKit
import Coast

extension SetupView {
    // Keep the same object on screen when access changes. A check springs onto its corner.
    func permissionArt(_ permission: SetupPermission, success: Bool) {
        let t = reduced ? 10 : successTime
        let pulse = success ? sin(min(t / 0.42, 1) * .pi) : 0
        let radius = (success ? 52.0 : 38.0) + 4 * pulse
        let center = CGPoint(x: 400, y: success ? 174 : 117)
        let blue = NSColor(srgbRed: 0.52, green: 0.74, blue: 1, alpha: 1)
        Canvas.group {
            let ctx = Canvas.context
            ctx.translateBy(x: center.x, y: center.y)
            if success {
                for i in 0..<12 {
                    let angle = Double(i) * .pi / 6 + 0.11
                    let distance = 78 + 16 * pulse + Double(i % 3) * 8
                    let size = (i.isMultiple(of: 3) ? 13.0 : 6.0) * (1 + pulse * 0.3)
                    let x = cos(angle) * distance, y = sin(angle) * distance
                    let color = i.isMultiple(of: 3) ? NSColor.white : blue
                    Canvas.icon("sparkle", CGRect(x: x-size/2, y: y-size/2, width: size, height: size), color)
                }
            }
            let tile = CGRect(x: -radius, y: -radius, width: 2*radius, height: 2*radius)
            Canvas.group {
                ctx.setShadow(offset: .zero, blur: 32, color: blue.withAlphaComponent(0.4).cgColor)
                Canvas.box(tile, radius * 0.52, Paint.guide)
            }
            let path = NSBezierPath(roundedRect: tile, xRadius: radius * 0.52, yRadius: radius * 0.52)
            NSGradient(starting: NSColor(srgbRed: 0.23, green: 0.43, blue: 0.72, alpha: 1),
                       ending: NSColor(srgbRed: 0.055, green: 0.15, blue: 0.31, alpha: 1))?.draw(in: path, angle: 90)
            Canvas.box(tile, radius * 0.52, .clear, blue.withAlphaComponent(0.75), 1.4)
            let symbol = Coast.symbol(permission.symbol, color: .white)
            let configuration = NSImage.SymbolConfiguration(pointSize: radius, weight: .medium)
                .applying(.init(paletteColors: [.white]))
            let image = symbol.withSymbolConfiguration(configuration) ?? symbol
            let scale = radius * 1.25 / max(image.size.width, image.size.height)
            let w = image.size.width * scale, h = image.size.height * scale
            image.draw(in: CGRect(x: -w/2, y: -h/2, width: w, height: h), from: .zero,
                       operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            if success {
                let r = (19 + 3 * pulse) * Layout.curve(t / 0.22)
                guard r > 0 else { return }
                let seal = CGRect(x: 43-r, y: 41-r, width: 2*r, height: 2*r)
                Canvas.box(seal, r, Paint.success, Paint.guide, 2)
                Canvas.icon("checkmark", seal.insetBy(dx: r*0.45, dy: r*0.45), Paint.guide)
            }
        }
    }
}
