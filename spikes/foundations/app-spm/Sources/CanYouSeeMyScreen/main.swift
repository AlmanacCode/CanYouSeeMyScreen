import AppKit
import CYSMSCore
import DesignSystem
import ServiceManagement

// Minimal agent app (LSUIElement = YES in Info.plist): no Dock icon, no menu bar.
// `--selftest` prints what the spike needs to prove, then quits.

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let selfTest = CommandLine.arguments.contains("--selftest")

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Single instance: another copy with our bundle id already running -> hand over and quit.
        let me = NSRunningApplication.current
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
            .filter { $0.processIdentifier != me.processIdentifier }
        if let first = others.first, !selfTest {
            first.activate()
            NSApp.terminate(nil)
            return
        }

        if CommandLine.arguments.contains("--relaunch") {
            Relaunch.now()                 // as after the Screen Recording grant
            return
        }
        if CommandLine.arguments.contains("--relaunched") {
            Relaunch.markRelaunched()      // the new copy records that it is up
        }
        if let i = CommandLine.arguments.firstIndex(of: "--login-item") {
            // Open at login: register / unregister the app itself with SMAppService.
            let service = SMAppService.mainApp
            do {
                switch CommandLine.arguments[i + 1] {
                case "register": try service.register()
                case "unregister": try service.unregister()
                default: break
                }
                print("loginItemStatus=\(service.status.rawValue)")
            } catch {
                print("loginItemError=\(error)")
            }
            fflush(stdout)
            NSApp.terminate(nil)
            return
        }
        let fonts = BundledFonts.register()
        if selfTest {
            var lines: [String] = []
            lines.append("bundleId=\(Bundle.main.bundleIdentifier ?? "nil")")
            lines.append("LSUIElement=\(Bundle.main.object(forInfoDictionaryKey: "LSUIElement") ?? "nil")")
            lines.append("activationPolicy.start=\(NSApp.activationPolicy().rawValue) (0 regular,1 accessory)")
            NSApp.setActivationPolicy(.regular)
            lines.append("activationPolicy.afterShowInDock=\(NSApp.activationPolicy().rawValue)")
            NSApp.setActivationPolicy(.accessory)
            lines.append("activationPolicy.afterHide=\(NSApp.activationPolicy().rawValue)")
            lines.append("fontsRegistered=\(fonts)")
            lines.append("hostGroteskResolves=\(BundledFonts.body(size: 13)?.fontName ?? "nil")")
            let cli = Bundle.main.bundleURL.appending(path: "Contents/Helpers/cysms")
            lines.append("cliInBundle=\(FileManager.default.isExecutableFile(atPath: cli.path))")
            lines.append("loginItemStatus=\(SMAppService.mainApp.status.rawValue) (0 notRegistered,1 enabled,2 requiresApproval,3 notFound)")
            lines.append("rebuildMarker=\(rebuildMarker)")
            lines.append("otherInstances=\(others.count)")
            lines.append("recordingsRoot=\(RecordingStore.root.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))")
            print(lines.joined(separator: "\n"))
            fflush(stdout)
            NSApp.terminate(nil)
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
