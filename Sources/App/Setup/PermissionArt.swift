import AppKit
import Coast

extension SetupView {
    // Drive the drawing from the window's display clock. The waveform keeps its phase
    // when the prompt becomes a confirmation, even if the system sheet hid the window.
    var animatingWave: Bool {
        !reduced && stage.permission == .microphone && !showingSkill
    }

    func permissionArt(_ permission: SetupPermission, success: Bool) {
        let t = reduced ? 2 : successTime
        let ink = NSColor(srgbRed: 0.86, green: 0.95, blue: 1, alpha: 1)
        let blue = NSColor(srgbRed: 0.58, green: 0.79, blue: 1, alpha: 1)
        Canvas.group {
            let c = Canvas.context
            c.translateBy(x: 400, y: success ? 172 : 112)
            let scale = success ? 1.0 : 0.84
            c.scaleBy(x: scale, y: scale)
            c.setStrokeColor(ink.cgColor)
            c.setLineWidth(3.5)
            c.setLineCap(.round)
            c.setLineJoin(.round)
            c.setShadow(offset: .zero, blur: 8, color: blue.withAlphaComponent(0.38).cgColor)
            func outline(_ rect: CGRect, _ radius: CGFloat) {
                c.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
                c.strokePath()
            }
            switch permission {
            case .microphone:
                outline(CGRect(x: -17, y: -58, width: 34, height: 58), 17)
                c.addArc(center: CGPoint(x: 0, y: -16), radius: 29, startAngle: 0, endAngle: .pi, clockwise: false)
                c.move(to: CGPoint(x: 0, y: 13))
                c.addLine(to: CGPoint(x: 0, y: 25))
                c.move(to: CGPoint(x: -13, y: 25))
                c.addLine(to: CGPoint(x: 13, y: 25))
                c.strokePath()
                c.setLineWidth(2.3)
                c.setShadow(offset: .zero, blur: 0, color: nil)
                for i in -10...10 {
                    let x = Double(i)
                    let phase = reduced ? 0 : elapsed * 5
                    let wave = 0.52 + 0.27 * sin(phase + x * 2.4) + 0.21 * sin(phase * 1.7 - x)
                    let h = 1 + (1 - abs(x) / 11) * 18 * wave
                    c.move(to: CGPoint(x: x * 4.6, y: 48 - h))
                    c.addLine(to: CGPoint(x: x * 4.6, y: 48 + h))
                }
                c.strokePath()
            case .screen:
                outline(CGRect(x: -74, y: -52, width: 148, height: 91), 12)
                c.move(to: CGPoint(x: 0, y: 39))
                c.addLine(to: CGPoint(x: 0, y: 53))
                c.move(to: CGPoint(x: -25, y: 53))
                c.addLine(to: CGPoint(x: 25, y: 53))
                c.strokePath()
                if success {
                    c.clip(to: CGRect(x: -59, y: -49, width: 118 * Layout.ease(t / 0.72), height: 84))
                    c.setStrokeColor(blue.cgColor)
                    c.setLineWidth(5)
                    c.move(to: CGPoint(x: -55, y: 8))
                    c.addCurve(to: CGPoint(x: 0, y: 0), control1: CGPoint(x: -34, y: -28), control2: CGPoint(x: -18, y: 21))
                    c.addCurve(to: CGPoint(x: 55, y: -29), control1: CGPoint(x: 18, y: -21), control2: CGPoint(x: 22, y: -4))
                    c.strokePath()
                }
            case .direct:
                for x in [-1.0, 1.0] {
                    for y in [-1.0, 1.0] {
                        c.move(to: CGPoint(x: 44*x, y: 24*y))
                        c.addLine(to: CGPoint(x: 44*x, y: 46*y))
                        c.addLine(to: CGPoint(x: 22*x, y: 46*y))
                    }
                }
                c.strokePath()
                c.strokeEllipse(in: CGRect(x: -25, y: -25, width: 50, height: 50))
                let r = success ? 9 + 9 * sin(.pi * min(t / 0.7, 1)) : 9
                c.setFillColor(ink.cgColor)
                c.fillEllipse(in: CGRect(x: -r, y: -r, width: 2*r, height: 2*r))
            case .shortcut:
                for (index, key) in ["fn", "control"].enumerated() {
                    let press = success ? sin(.pi * min(1, max(0, (t - Double(index) * 0.15) / 0.42))) : 0
                    let center = index == 0 ? -46.0 : 46.0
                    let rect = CGRect(x: center - 42, y: -42 + 6 * press, width: 84, height: 84)
                    let fill = success ? blue.withAlphaComponent(0.25 + 0.22 * press) : Paint.guide.withAlphaComponent(0.4)
                    Canvas.box(rect, 15, fill, ink, 3)
                    Canvas.text(key, TypeStyle(index == 0 ? 24 : 19, 600), center, rect.midY, ink)
                }
            }
        }
    }
}
