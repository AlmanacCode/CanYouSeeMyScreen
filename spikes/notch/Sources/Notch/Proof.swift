import AppKit
import Coast
import Motion

// Deterministic sRGB proof, independent of display profile and video compression.
extension App {
  func colorProof() {
    let surface = active!
    let pill = surface.pill
    func save(_ name: String, _ width: Int, _ height: Int, _ body: (CGContext) -> Void) {
      let c = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: Paint.space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      c.setFillColor(Paint.hardware.cgColor)
      c.fill(CGRect(x: 0, y: 0, width: width, height: height))
      c.translateBy(x: 0, y: CGFloat(height))
      c.scaleBy(x: 1, y: -1)
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
      body(c)
      NSGraphicsContext.restoreGraphicsState()
      let bitmap = NSBitmapImageRep(cgImage: c.makeImage()!)
      let data = bitmap.representation(using: .png, properties: [:])!
      try! data.write(to: URL(fileURLWithPath: ".build/" + name + ".png"))
    }
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    let secondary = [
      Paint.foreground, Paint().recordingGlow, Paint.panelShadow, Paint.stop, Paint.detail,
      Paint.metadata,
      Paint.rowHover, Paint.actionHover, Paint().drawing, Paint.menuHover, Paint.keyBorder,
      Paint.deckText, Paint.deckBorder, Paint.hotText, Paint.heldText, Paint.button,
      Paint.titleShadow,
      Paint().drawing.withAlphaComponent(CGFloat(Paint.dotMinimum)), Paint().keyStyle(.lock).fill,
    ]
    save("roles", secondary.count * 32, 32) { c in
      for token in secondary {
        token.setFill()
        CGRect(x: 0, y: 0, width: 32, height: 32).fill()
        c.translateBy(x: 32, y: 0)
      }
    }
    for i in Paint.choices.indices {
      choice = i
      do {
        applyPaint()
        pill.recordStart = 0
        pill.change(.recording, immediate: true)
        pill.tick(2)
        save("pill-\(i)", Int(pill.bounds.width), 64) { c in
          pill.paintBody()
          for bar in pill.layer!.sublayers ?? [] where !bar.isHidden {
            c.saveGState()
            c.translateBy(x: bar.frame.minX, y: bar.frame.minY)
            bar.render(in: c)
            c.restoreGState()
          }
        }
      }
      let paint = pill.paint
      save("keys-\(i)", 448, 64) { c in
        for state in [Paint.Key.resting, .deck, .hot, .held, .guide, .settings, .lock] {
          let cap = Keycap(frame: CGRect(x: 0, y: 0, width: 64, height: 64))
          cap.paint = paint
          cap.keyState = state
          cap.draw(cap.bounds)
          c.translateBy(x: 64, y: 0)
        }
      }
      save("ink-\(i)", 256, 64) { c in
        let line = CGMutablePath()
        line.move(to: CGPoint(x: 12, y: 32))
        line.addLine(to: CGPoint(x: 58, y: 32))
        c.setStrokeColor(paint.stroke.cgColor)
        c.setLineWidth(surface.trail.width)
        c.addPath(line)
        c.strokePath()
        surface.edge.isHidden = false
        surface.edge.bounds = CGRect(x: 0, y: 0, width: 256, height: 64)
        surface.edge.render(in: c)
        surface.ring.isHidden = false
        c.translateBy(x: 74, y: 10)
        surface.ring.render(in: c)
        c.translateBy(x: 64, y: 0)
        surface.ring.backgroundColor = paint.thumbnailFill.cgColor
        surface.ring.render(in: c)
        c.translateBy(x: 64, y: 0)
        paint.drawing.setFill()
        NSBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 40, height: 40)).fill()
      }
    }
    for mode in [Mode.panel, .copied] {
      pill.change(mode, immediate: true)
      save("\(mode)", Int(pill.bounds.width), 260) { _ in pill.paintBody() }
    }
    CATransaction.commit()
    print("screen", surface.screen.colorSpace?.localizedName ?? "unknown", "proof", Paint.space)
  }
}
