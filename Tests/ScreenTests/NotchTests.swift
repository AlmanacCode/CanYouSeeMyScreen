import AppKit
import Recording
import Testing

@testable import App
@testable import Coast
@testable import Motion

@MainActor private func paint(_ notch: Notch, menu: () -> Void = {}) -> NSBitmapImageRep {
    NSBitmapImageRep(cgImage: Canvas.snapshot(.init(x: 0, y: 0, width: 600, height: 340), scale: 1) {
        Canvas.context.translateBy(x: 300, y: 0)
        notch.draw(menu: menu)
    })
}

/// Nothing may be drawn where the camera is, at rest or on the way between any two states.
@Test @MainActor func theCameraStaysBlack() {
    let faces: [Face] = [
        .idle, .listening, .handsFree, .transcribing, .done(nil), .copied("Apple Speech transcribed this recording."),
        .quiet(nil), .update("Click to get version 0.8.0."), .problem("Wait for the previous recording to finish."), .menu,
    ]
    var notch = Notch()
    notch.camera = .init(width: 185, height: 32)
    notch.levels = [1, 1, 1, 1, 1]
    notch.menuHeight = 236
    for from in faces {
        for to in faces {
            for p in [0.0, 0.1, 0.3, 0.6, 1] {
                (notch.from, notch.to, notch.p) = (from, to, p)
                // A bright panel shows whether its contents can reach the camera too.
                let image = paint(notch) { Canvas.box(.init(x: 0, y: 32, width: 374, height: 236), 0, .white) }
                var stray = 0
                for x in stride(from: 209, through: 391, by: 2) {
                    for y in stride(from: 0, to: 32, by: 3) {
                        let c = image.colorAt(x: x, y: y)!
                        if c.redComponent + c.greenComponent + c.blueComponent > 0.02 || c.alphaComponent < 1 { stray += 1 }
                    }
                }
                #expect(stray == 0, "\(from) to \(to) at \(p)")
            }
        }
    }
}

/// A second recording can start while the first is still being transcribed, even halfway into that change.
@Test(.enabled(if: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion))
@MainActor func aNewRecordingReplacesTranscribingWithoutAJump() {
    let pill = Pill(frame: .init(x: 0, y: 0, width: 540, height: 330))
    pill.change(.listening, immediate: true, at: 0)
    pill.change(.transcribing, at: 1)
    var now = 1.0, last = pill.shape
    func step() {
        now += 1.0 / 120
        pill.tick(now)
        #expect(abs(pill.shape.left - last.left) < 8, "The edge jumped at \(now)")
        last = pill.shape
    }
    for _ in 0..<6 { step() }
    pill.change(.listening, at: now)
    let asked = now
    // The word for a state that is over must finish leaving before the next one arrives.
    #expect(pill.face == .listening && pill.moving)
    while pill.moving && now < 3 { step() }
    #expect(now - asked < 0.4)
    #expect(pill.face == .listening && !pill.moving)
}

@Test @MainActor func reducedMotionSettlesAtOnce() {
    MotionSettings.reduce = true
    defer { MotionSettings.reduce = false }
    let pill = Pill(frame: .init(x: 0, y: 0, width: 540, height: 330))
    pill.change(.transcribing)
    #expect(!pill.moving && !pill.live)
    pill.change(.listening)
    #expect(!pill.moving && pill.live)
}

/// Recordings are deleted after a day, so an empty library must not bring the first instruction back.
@Test @MainActor func theFirstInstructionNeverReturns() async throws {
    let name = UUID().uuidString, defaults = UserDefaults(suiteName: name)!
    let root = FileManager.default.temporaryDirectory.appending(path: name)
    defer {
        defaults.removePersistentDomain(forName: name)
        try? FileManager.default.removeItem(at: root)
    }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let archive = Archive(root: root)
    let app = AppWindows(Coordinator(), prefs: Preferences(defaults), archive: archive)
    app.refresh()
    await app.readTask?.value
    #expect(!app.prefs.hasRecorded)

    let writer = try Writer(root: root)
    try Data().write(to: writer.movie)
    let folder = try writer.publish(.init(
        manifest: .init(date: .now, duration: 1, width: 1, height: 1), transcript: .init(text: "One", words: []),
        events: .init(pointer: [], clicks: [], strokes: [])))
    app.refresh()
    await app.readTask?.value
    #expect(app.clips.count == 1)
    try FileManager.default.removeItem(at: folder)
    app.refresh()
    await app.readTask?.value
    #expect(app.clips.isEmpty)
    #expect(Preferences(UserDefaults(suiteName: name)!).hasRecorded)
}

@Test @MainActor func eachRecentRecordingOpensAndCopiesSeparately() {
    let name = UUID().uuidString, defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let app = AppWindows(Coordinator(), prefs: Preferences(defaults))
    app.fixture = true
    app.clips = (0..<5).map {
        Clip(url: URL(filePath: "/clip-\($0)"), date: .now, duration: 3, text: "Recording \($0)", bytes: 1)
    }
    let view = app.tray.content
    view.layOut()
    let opens = view.targets.filter { $0.label.hasPrefix("Open recording") }
    let copies = view.targets.filter { $0.label.hasPrefix("Copy recording") }
    let shares = view.targets.filter { $0.label.hasPrefix("Share recording") }
    #expect(shares.map(\.clip) == app.clips.prefix(3).map(\.url))
    #expect(opens.map(\.clip) == app.clips.prefix(3).map(\.url))
    #expect(copies.map(\.clip) == app.clips.prefix(3).map(\.url))
    #expect(copies.allSatisfy { $0.frame.size == CGSize(width: 78, height: 42) })
    for (i, a) in view.targets.enumerated() {
        for b in view.targets.dropFirst(i + 1) { #expect(!a.frame.intersects(b.frame), "\(a.label), \(b.label)") }
    }
    #expect(view.targets.suffix(2).map(\.label) == ["Recordings", "Settings"])
}

@Test @MainActor func silenceIsStillAndTheOpeningSoundIsBundled() {
    #expect(Indicator.loudness(0) == 0)
    #expect(Indicator.loudness(0.04) == 0)
    #expect(Indicator.loudness(1) > 0.99)
    #expect((Coast.detent?.duration ?? 0) > 0.05)
}
