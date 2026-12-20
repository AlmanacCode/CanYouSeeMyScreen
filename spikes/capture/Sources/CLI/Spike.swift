import AVFoundation
import Capture
import CoreGraphics
import Darwin
import Foundation

@main struct Spike {
    @MainActor static func main() async {
        do { try await run() }
        catch {
            let ns = error as NSError
            fputs("\(error) [\(ns.domain) \(ns.code)]\n", stderr)
            exit(1)
        }
    }

    @MainActor static func run() async throws {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let command = args.first, command != "--help", command != "-h" else {
            print("""
                capture-spike record --seconds 5 --res 1080 --fps 30 [--mic] [--display ID]
                Options: --output DIR --mic-id ID --hevc --h264 --bitrate BPS --fragment
                         --native --cold --warm SECONDS --switch DISPLAY --color srgb|709|p3
                         --range rgb|full|video|422|444 --main10 --scale stream|encoder|post
                capture-spike permissions
                capture-spike synthetic --seconds 5 --output DIR
                capture-spike scale-probe --display ID --res 720 --output DIR
                capture-spike color-probe --display ID --color srgb --hevc --output DIR
                capture-spike pointer-probe --mode clean --hz 60 --output DIR
                capture-spike window-probe [--dual] --output DIR
                """)
            return
        }
        if command == "bundle-trial", args.count >= 2 {
            try await bundleTrial(root: URL(fileURLWithPath: args[1]))
            return
        }
        if command == "permissions" {
            print("screen=\(CGPreflightScreenCaptureAccess()) microphone=\(AVCaptureDevice.authorizationStatus(for: .audio).rawValue)")
            for device in AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external],
                                                          mediaType: .audio, position: .unspecified).devices {
                print("\(device.localizedName) \(device.uniqueID)")
            }
            return
        }
        func value(_ option: String) -> String? {
            guard let index = args.firstIndex(of: option), args.indices.contains(index + 1) else { return nil }
            return args[index + 1]
        }
        if command == "text-probe", let input = value("--input") {
            try countChartTokens(at: URL(fileURLWithPath: input))
            return
        }
        if command == "onset-probe", let output = value("--output"), let mode = value("--mode"),
           ["sck-cold", "sck-warm", "av-cold", "av-warm", "av-mux"].contains(mode) {
            try await onsetProbe(mode: mode, trials: Int(value("--trials") ?? "10") ?? 10,
                                 root: URL(fileURLWithPath: output), lead: Int(value("--lead-ms") ?? "200") ?? 200)
            return
        }
        if command == "cursor-shape-probe" {
            try await cursorShapeProbe()
            return
        }
        if command == "stitch-probe", let root = value("--output") {
            try await stitchProbe(root: URL(fileURLWithPath: root))
            return
        }
        if command == "snapshot-probe" {
            try await snapshotProbe()
            return
        }
        if command == "mic-probe" {
            try await microphoneProbe(engine: args.contains("--engine"), warm: args.contains("--warm"))
            return
        }
        if command == "window-probe", let output = value("--output") {
            try await windowProbe(in: URL(fileURLWithPath: output), dual: args.contains("--dual"))
            return
        }
        if command == "lifecycle", let output = value("--output") {
            try await lifecycle(in: URL(fileURLWithPath: output))
            return
        }
        var settings = Settings()
        settings.height = Int(value("--res") ?? "1080") ?? 0
        settings.fps = Int32(value("--fps") ?? "30") ?? 0
        settings.hevc = args.contains("--hevc")
        settings.fragment = args.contains("--fragment")
        settings.microphone = args.contains("--mic") || value("--mic-id") != nil
        settings.microphoneID = value("--mic-id")
        settings.clicks = args.contains("--clicks")
        settings.bitrate = value("--bitrate").flatMap(Int.init)
        settings.color = value("--color") ?? (command == "synthetic" ? "709" : "srgb")
        settings.main10 = args.contains("--main10")
        settings.range = value("--range") ?? "rgb"
        settings.scale = value("--scale") ?? "stream"
        settings.comparisonDisplay = args.contains("--dual") ? value("--switch").flatMap(UInt32.init) : nil
        guard ["srgb", "709", "p3"].contains(settings.color),
              ["rgb", "full", "video", "422", "444"].contains(settings.range),
              ["stream", "encoder", "post"].contains(settings.scale),
              settings.hevc || (!settings.main10 && settings.range != "422"),
              settings.bitrate.map({ $0 > 0 }) ?? true else {
            throw CaptureError.unsupportedSettings
        }
        if command == "pointer-pixel-probe", let output = value("--output") {
            try await pointerPixelProbe(root: URL(fileURLWithPath: output))
            return
        }
        if command == "pointer-probe", let output = value("--output") {
            try await pointerProbe(root: URL(fileURLWithPath: output), mode: value("--mode") ?? "baked",
                                   hz: Int(value("--hz") ?? "60") ?? 60)
            return
        }
        if command == "scale-probe", let output = value("--output"),
           let display = value("--display").flatMap(UInt32.init) {
            try await scaleProbe(root: URL(fileURLWithPath: output), display: display, height: settings.height)
            return
        }
        if command == "color-probe", let output = value("--output") {
            try await colorProbe(root: URL(fileURLWithPath: output), settings: settings,
                                 displayID: value("--display").flatMap(UInt32.init),
                                 switchTo: value("--switch").flatMap(UInt32.init))
            return
        }
        if command == "meter" {
            let mode = value("--mode") ?? "bare"
            let recorder = Recorder(settings: settings)
            if mode != "bare" { try await recorder.prepare() }
            if mode == "warm" { try await recorder.warm() }
            let start = clock()
            try await Task.sleep(for: .seconds(8))
            let cpu = Double(clock() - start) / Double(CLOCKS_PER_SEC) * 1000
            var usage = rusage()
            getrusage(RUSAGE_SELF, &usage)
            print("mode=\(mode) processCpuMs=\(cpu) peakRSSMiB=\(Double(usage.ru_maxrss) / 1_048_576)")
            withExtendedLifetime(recorder) {}
            return
        }
        guard let seconds = Double(value("--seconds") ?? "5"), seconds.isFinite, (0...600).contains(seconds),
              [720, 1080].contains(settings.height), [15, 30, 60].contains(settings.fps),
              ["record", "synthetic"].contains(command) else { throw CaptureError.unsupportedSettings }
        let root = value("--output").map { URL(fileURLWithPath: $0) } ??
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies/CanYouSeeMyScreen")
        if let limit = value("--file-limit").flatMap(UInt64.init) {
            signal(SIGXFSZ, SIG_IGN)
            var bounds = rlimit()
            guard getrlimit(RLIMIT_FSIZE, &bounds) == 0 else { throw CaptureError.writerFailed }
            bounds.rlim_cur = limit
            guard setrlimit(RLIMIT_FSIZE, &bounds) == 0 else { throw CaptureError.writerFailed }
        }
        let prepareMs: Double
        let cpuStart = clock()
        let wall = DispatchTime.now().uptimeNanoseconds
        let url: URL
        let stats: Stats
        var switchResult: [String: Double] = [:]
        if command == "synthetic" {
            let folder = root.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            (url, stats) = try await synthetic(in: folder, settings: settings, seconds: seconds,
                                               staticScreen: args.contains("--static"),
                                               reference: args.contains("--reference"))
            prepareMs = 0
        } else {
            let recorder = Recorder(settings: settings)
            var start = DispatchTime.now().uptimeNanoseconds
            try await recorder.prepare(displayID: value("--display").flatMap(UInt32.init))
            prepareMs = elapsed(start)
            let warm = Double(value("--warm") ?? "0") ?? 0
            if warm > 0 {
                try await recorder.warm()
                try await Task.sleep(for: .seconds(warm))
            }
            if !args.contains("--cold") { start = DispatchTime.now().uptimeNanoseconds }
            let release = DispatchTime.now().uptimeNanoseconds + UInt64(seconds * 1_000_000_000)
            try await recorder.start(in: root, since: start, systemWriter: args.contains("--native"))
            if let id = value("--switch").flatMap(UInt32.init) {
                try await Task.sleep(for: .seconds(seconds / 2))
                let result = try await recorder.switchDisplay(to: id)
                switchResult["filterAckMs"] = result.updateMs
                switchResult["postAckFrameGapMs"] = result.frameGapMs
            }
            let now = DispatchTime.now().uptimeNanoseconds
            if release > now { try await Task.sleep(nanoseconds: release - now) }
            url = try await recorder.stop()
            stats = recorder.stats
        }
        var result = try JSONSerialization.jsonObject(with: JSONEncoder().encode(stats)) as! [String: Any]
        result["path"] = url.path
        result["bytes"] = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        result["totalMs"] = elapsed(wall)
        result["prepareMs"] = prepareMs
        result["processCpuMs"] = Double(clock() - cpuStart) / Double(CLOCKS_PER_SEC) * 1000
        var usage = rusage()
        if getrusage(RUSAGE_SELF, &usage) == 0 {
            result["peakRSSMiB"] = Double(usage.ru_maxrss) / 1_048_576
        }
        result.merge(switchResult) { _, latest in latest }
        print(String(decoding: try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]), as: UTF8.self))
    }

    static func elapsed(_ start: UInt64) -> Double {
        Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
    }
}
