import AppKit
import Coast
import Motion
import Synchronization

extension SetupView {
    func snapshot() -> CGImage {
        let previous = renderSky
        renderSky = true
        defer { renderSky = previous }
        return Canvas.snapshot(self, scale: scale)
    }
    func stageFixture(_ state: Stage, time: Double) {
        fixture = true
        agentScanComplete = true
        paint = Paint(choice: 0)
        elapsed = time
        flow = SetupFlow()
        flow.stage = state
        flow.available = Set(0..<4)
        flow.selected = Array(0..<4)
        if [.drawTracing, .drawStop, .drawReplay].contains(state) {
            flow.stage = .drawHeld
            for i in 0...(trace ?? (state == .drawTracing ? 19 : 40)) {
                let u = Double(i) / 40
                let v = 1 - u
                let x = 48 * v * v * v + 432 * u * v * v + 810 * u * u * v + 392 * u * u * u
                let y = 99 * v * v * v - 219 * u * v * v + 666 * u * u * v + 47 * u * u * u
                flow.point(.init(x: x / 440, y: y / 148), at: 0)
            }
            flow.stage = state
        }
        if state == .juniperCircle { flow.sectors = Set(0..<20) }

    }
    static func gallery(_ args: [String]) throws -> Bool {
        if args.contains("--setup-states") {
            print(
                (Stage.allCases.map(\.rawValue) + AccessGallery.states.keys.sorted()).joined(
                    separator: "\n"))
            return true
        }
        guard let i = args.firstIndex(of: "--setup-state") else { return false }
        guard args.indices.contains(i + 1), let path = args.firstIndex(of: "--png"),
            args.indices.contains(path + 1)
        else { throw CocoaError(.fileWriteInvalidFileName) }
        let view = SetupView(frame: Canvas.bounds)
        view.installButtons()
        if let j = args.firstIndex(of: "--trace"), args.indices.contains(j + 1),
            let count = Int(args[j + 1])
        {
            view.trace = min(40, max(0, count))
        }
        if args.contains("--1x") { view.scale = 1 }
        let all = args[i + 1] == "all"
        let destination = URL(fileURLWithPath: args[path + 1])
        let extra = all ? AccessGallery.states.keys.sorted() : [args[i + 1]]
        for name in extra {
            if let image = AccessGallery.render(name, scale: view.scale) {
                try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
                    .write(
                        to: all
                            ? destination.appendingPathComponent(name + "-native.png") : destination
                    )
                if !all { return true }
            }
        }
        let states = all ? Stage.allCases : [Stage(rawValue: args[i + 1])].compactMap { $0 }
        guard !states.isEmpty else { throw CocoaError(.fileReadUnknown) }
        for state in states {
            try autoreleasepool {
                let destination = URL(fileURLWithPath: args[path + 1])
                let time =
                    args.firstIndex(of: "--at").flatMap {
                        args.indices.contains($0 + 1) ? Double(args[$0 + 1]) : nil
                    }
                    ?? ([Stage.trySay, .juniperCircled, .copied, .pasted].contains(state)
                        ? 0.4 : 10)
                view.stageFixture(state, time: time)
                view.showingSkill = state == .agents && args.contains("--skill")
                if let i = args.firstIndex(of: "--from"), args.indices.contains(i + 1),
                    let from = Stage(rawValue: args[i + 1])
                {
                    if time < Layout.swap { view.stageFixture(from, time: 10) }
                    view.transition(from: from, to: state, time: time)
                }
                if view.stage.replay, view.preview[view.stage] == nil {
                    try view.loadPreview(view.stage)
                }
                if state == .ready && args.contains("--flight") {
                    for (i, image) in try Flight.frames(view.snapshot(), count: 9).enumerated() {
                        try NSBitmapImageRep(cgImage: image).representation(
                            using: .png, properties: [:])!
                            .write(to: destination.appendingPathComponent("flight-\(i).png"))
                    }
                    return
                }
                let rep = NSBitmapImageRep(cgImage: view.snapshot())
                try rep.representation(using: .png, properties: [:])!.write(
                    to: all
                        ? destination.appendingPathComponent(state.rawValue + "-native.png")
                        : destination
                )
            }
        }
        return true
    }
    func transition(from: Stage, to: Stage, time: Double) {
        lastSky = from.sky
        targetSky = to.sky
        rise = 1 - pow(Layout.skySettle, time * 60)
        flow.stage = time < Layout.swap ? from : to
        opacity =
            time < Layout.swap
            ? 1 - Layout.ease(time / Layout.duration)
            : Layout.ease((time - Layout.swap) / Layout.duration)
        elapsed = time < Layout.swap ? 10 : time - Layout.swap
    }
}
extension Stage {
    var replayFraction: Double { self == .drawReplay ? 0.85 : 0.5 }
}
extension SetupView {
    // Only the synchronous command-line exporter waits for AVFoundation.
    func loadPreview(_ state: Stage) throws {
        let args = CommandLine.arguments
        let folder =
            args.firstIndex(of: "--recording").flatMap {
                args.indices.contains($0 + 1) ? args[$0 + 1] : nil
            } ?? "design/native/setup/takes/" + state.rawValue
        let result = Mutex<Result<(RecordingMedia, CGImage), Error>?>(nil)
        let ready = DispatchSemaphore(value: 0)
        Task.detached {
            defer { ready.signal() }
            do {
                let media = try await RecordingMedia.read(URL(fileURLWithPath: folder))
                let image = try await media.frame(at: media.duration * state.replayFraction)
                result.withLock { $0 = .success((media, image)) }
            } catch { result.withLock { $0 = .failure(error) } }
        }
        ready.wait()
        preview[state] = try result.withLock { try $0!.get() }
    }
}
