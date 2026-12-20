import AppKit
import Coast
import Motion
import ScreenCaptureKit

extension App {
  func spaceTest() {
    let home = active!
    forced = home
    let w = NSWindow(
      contentRect: home.screen.visibleFrame.insetBy(dx: 100, dy: 100),
      styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
    scratch = w
    w.collectionBehavior = .fullScreenPrimary
    w.backgroundColor = Paint.heldText
    w.isReleasedWhenClosed = false
    NSApp.activate()
    w.makeKeyAndOrderFront(nil)
    Task { @MainActor in
      func wait(_ t: Double) async { try? await Task.sleep(nanoseconds: UInt64(t * 1e9)) }
      await wait(0.35)
      w.toggleFullScreen(nil)
      await wait(1.5)
      do {
        print(
          "space state", w.styleMask.contains(.fullScreen), w.isOnActiveSpace, w.frame,
          home.screen.frame, w.occlusionState.rawValue)
        guard w.styleMask.contains(.fullScreen), w.isOnActiveSpace,
          w.occlusionState.contains(.visible)
        else {
          throw CocoaError(.featureUnsupported)
        }
        print("fullscreen", w.frame, "active", w.isOnActiveSpace)
        set(.recording)
        let began = start
        await wait(0.4)
        let content = try await SCShareableContent.excludingDesktopWindows(
          true, onScreenWindowsOnly: true)
        let screen = try Recorder(home, content, "space")
        let ink = try Recorder(home, content, "spaceInk", inkOnly: true)
        for r in [screen, ink] { try await r.stream.startCapture() }
        await wait(0.25)
        toggleTray()
        await wait(0.4)
        print(
          "live", busy, "tray", tray, "timer intact", start == began, "hit", hit?.isVisible == true,
          "windows active", [home.panel, home.ink, home.hud].map { $0.isOnActiveSpace })
        let t = CACurrentMediaTime()
        simulated = { now in
          let u = min(1, (now - t) / 0.5)
          return CGPoint(
            x: home.screen.frame.midX - 140 + 280 * u,
            y: home.screen.frame.maxY - 320 + 40 * sin(u * 6.28))
        }
        await wait(0.55)
        simulated = nil
        toggleTray()
        await wait(0.4)
        print("closed", !tray, "live", busy, "timer intact", start == began)
        for r in [screen, ink] { try await r.finish() }
        set(.copied)
      } catch { print("fullscreen failed", error) }
      if w.styleMask.contains(.fullScreen) {
        w.toggleFullScreen(nil)
        await wait(1.2)
      }
      w.orderOut(nil)
      NSApp.terminate(nil)
    }
  }
}
