import AppKit

/// Quit and reopen the app, for when macOS only applies a permission
/// (Screen Recording) to a fresh process. A tiny shell waits for this process
/// to exit, then opens the same bundle again with `--relaunched`, so setup can
/// resume at the step it was on (the step itself is stored in UserDefaults).
@MainActor
enum Relaunch {
    static let marker = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: "cysms-relaunched")

    static func now() {
        let pid = ProcessInfo.processInfo.processIdentifier
        let script = "while /bin/kill -0 \(pid) 2>/dev/null; do /bin/sleep 0.05; done; /usr/bin/open \"$0\" --args --relaunched"
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", script, Bundle.main.bundlePath]
        try? p.run()
        NSApp.terminate(nil)
    }

    static func markRelaunched() {
        try? "\(Date().timeIntervalSince1970)".write(to: marker, atomically: true, encoding: .utf8)
    }
}
