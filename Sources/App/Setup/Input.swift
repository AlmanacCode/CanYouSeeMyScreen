import AppKit
import Coast

extension SetupView {
  func hit(_ e: NSEvent) -> Action? {
    let p = convert(e.locationInWindow, from: nil)
    if p.y < 36 && p.x < 33 { return .close }
    if p.y < 36 && p.x < 51 { return .minimize }
    return targets.first { $0.1.contains(p) }?.0
  }
  override func mouseDown(with event: NSEvent) {
    pressed = hit(event)
    focus = nil
    needsDisplay = true
    if pressed == .seek { mouseDragged(with: event) }
  }
  override func mouseUp(with event: NSEvent) {
    defer {
      pressed = nil
      needsDisplay = true
    }
    if let pressed, pressed == hit(event), pressed != .seek { action?(pressed, 0) }
  }
  override func mouseDragged(with event: NSEvent) {
    if pressed == .seek {
      action?(
        .seek,
        min(
          1,
          max(
            0, (convert(event.locationInWindow, from: nil).x - Layout.seek.minX) / Layout.seek.width
          )))
    }

  }

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if event.modifierFlags.contains(.command), event.charactersIgnoringModifiers == "v",
      stage == .copied
    {
      action?(.advance, 0)
      return true
    }
    return super.performKeyEquivalent(with: event)
  }
  override func keyDown(with event: NSEvent) {
    guard !event.isARepeat else { return }
    switch event.keyCode {
    case 48:
      guard !targets.isEmpty else { return }
      let direction = event.modifierFlags.contains(.shift) ? -1 : 1
      let i = targets.firstIndex { $0.0 == focus } ?? (direction > 0 ? -1 : 0)
      focus = targets[(i + direction + targets.count) % targets.count].0
      needsDisplay = true
    case 36, 76, 49:
      if stage == .copied { return }
      if let focus {
        action?(focus, 0)
      } else if targets.contains(where: { $0.0 == .advance }) {
        action?(.advance, 0)
      }
    default: super.keyDown(with: event)
    }
  }
}
