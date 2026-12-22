import AppKit

/// Watches which app and window are in front while a recording runs.
@MainActor final class FrontWindow {
    private var watch: Task<Void, Never>?
    private var observer: NSObjectProtocol?

    /// Reports now, at every app switch, and once a second for windows and tabs changing inside one app.
    func start(_ report: @escaping @MainActor (_ app: String, _ window: String?, _ time: UInt64) -> Void) {
        stop()
        let (switches, feed) = AsyncStream.makeStream(of: UInt64.self, bufferingPolicy: .bufferingNewest(8))
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { _ in
            feed.yield(DispatchTime.now().uptimeNanoseconds)
        }
        watch = Task {
            let ticks = Task {
                while !Task.isCancelled {
                    feed.yield(DispatchTime.now().uptimeNanoseconds)
                    try? await Task.sleep(for: .seconds(1), tolerance: .milliseconds(200))
                }
            }
            defer { ticks.cancel() }
            for await time in switches {
                guard let app = NSWorkspace.shared.frontmostApplication, let name = app.localizedName else { continue }
                let pid = app.processIdentifier
                // Asking the window server takes about a millisecond. Keep it off the thread that draws the ink.
                let title = await Task.detached(priority: .utility) { Self.title(pid) }.value
                guard !Task.isCancelled else { return }
                report(name, title, time)
            }
        }
    }

    func stop() {
        watch?.cancel()
        watch = nil
        if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        observer = nil
    }

    /// The title of an app's front window. Reading it uses the screen recording permission the app already has.
    nonisolated static func title(_ pid: pid_t) -> String? {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[CFString: Any]] ?? []
        // The list runs from front to back. Layer 0 holds ordinary windows.
        let front = windows.first { $0[kCGWindowOwnerPID] as? pid_t == pid && $0[kCGWindowLayer] as? Int == 0 }
        let title = (front?[kCGWindowName] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return title?.isEmpty == false ? title : nil
    }
}
