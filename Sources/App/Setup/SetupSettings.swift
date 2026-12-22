// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Front Desk contributors

import AppKit
import ApplicationServices
import CoreGraphics

/// What setup knows about System Settings and macOS's own prompts, read from the window list
/// (owners and frames only, which need no switch), and how it asks for each switch.
enum SetupSettings {
    static let bundleID = "com.apple.systempreferences"
    /// The process that draws macOS's "would like to control this computer" and "would like to
    /// record this computer's screen" prompts.
    static let promptOwner = "com.apple.accessibility.universalAccessAuthWarn"

    /// The System Settings window, in AppKit screen coordinates. On screen, that is nil when it is
    /// closed, minimised or tucked into Stage Manager's strip. Otherwise only when it is closed.
    @MainActor static func window(onScreen: Bool = true) -> (frame: NSRect, number: Int)? {
        largestWindow(ownedBy: bundleID, minimumWidth: 300, onScreen: onScreen)
    }

    /// Whether one of macOS's switch prompts is on screen.
    @MainActor static func promptShowing() -> Bool {
        largestWindow(ownedBy: promptOwner, minimumWidth: 200) != nil
    }

    @MainActor private static func largestWindow(
        ownedBy bundleID: String, minimumWidth: CGFloat, onScreen: Bool = true
    ) -> (frame: NSRect, number: Int)? {
        let owners = Set(
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).map(
                \.processIdentifier))
        guard !owners.isEmpty,
            let windows = CGWindowListCopyWindowInfo(
                onScreen ? [.optionOnScreenOnly, .excludeDesktopElements] : .optionAll,
                kCGNullWindowID)
                as? [[CFString: Any]]
        else { return nil }
        let found = windows.compactMap { window -> (frame: CGRect, number: Int)? in
            guard let pid = window[kCGWindowOwnerPID] as? pid_t, owners.contains(pid),
                window[kCGWindowLayer] as? Int == 0,
                let number = window[kCGWindowNumber] as? Int,
                let bounds = window[kCGWindowBounds] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds), frame.width >= minimumWidth
            else { return nil }
            return (frame, number)
        }
        guard
            let largest = found.max(by: {
                $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height
            })
        else { return nil }
        return (appKitFrame(largest.frame), largest.number)
    }

    /// Window-list frames start at the top left of the main display; AppKit's at its bottom left.
    static func appKitFrame(_ frame: CGRect) -> NSRect {
        let mainHeight = CGDisplayBounds(CGMainDisplayID()).height
        return NSRect(
            x: frame.minX, y: mainHeight - frame.maxY, width: frame.width, height: frame.height)
    }

    /// This app's row on the open page, or nil when macOS does not let us read it.
    @MainActor static func row(on page: String) async -> CGRect? {
        guard AXIsProcessTrusted(),
            let settings = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .first
        else { return nil }
        let pid = settings.processIdentifier
        let names: Set<String> = [
            "Can You See My Screen",
            Bundle.main.bundleURL.deletingPathExtension().lastPathComponent,
            Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                ?? "Can You See My Screen Dev",
        ]
        return await Task.detached(priority: .utility) {
            row(pid: pid, title: page, names: names)
        }.value
    }

    private static func row(pid: pid_t, title: String, names: Set<String>) -> CGRect? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.15)
        guard let window = element(app, kAXFocusedWindowAttribute),
            string(window, kAXTitleAttribute) == title
        else { return nil }
        var matches = 0
        var found: CGRect?
        let deadline = ContinuousClock.now + .milliseconds(500)
        walk(window) { item, role in
            if role == kAXStaticTextRole, let value = string(item, kAXValueAttribute),
                names.contains(value)
            {
                matches += 1
                if let row = rowContaining(item) { found = visibleFrame(of: row) }
            }
            return matches < 2 && ContinuousClock.now < deadline
        }
        return matches == 1 && ContinuousClock.now < deadline ? found : nil
    }
    /// The row's frame, or nil when it is gone or scrolled out of its list.
    private static func visibleFrame(of element: AXUIElement) -> NSRect? {
        guard let frame = Self.frame(element) else { return nil }
        var parent = Self.element(element, kAXParentAttribute)
        for _ in 0..<16 {
            guard let current = parent else { break }
            if Self.string(current, kAXRoleAttribute) == kAXScrollAreaRole {
                guard let visible = Self.frame(current), visible.intersects(frame) else {
                    return nil
                }
                return frame.intersection(visible)
            }
            parent = Self.element(current, kAXParentAttribute)
        }
        return frame
    }

    /// Match a row containing a switch. Changed Settings layouts use the manual path.
    private static func rowContaining(_ text: AXUIElement) -> AXUIElement? {
        var current = text
        for _ in 0..<4 {
            guard let parent = element(current, kAXParentAttribute) else { return nil }
            let role = string(parent, kAXRoleAttribute)
            if role == kAXRowRole { return parent }
            current = parent
        }
        return nil
    }

    /// Visits the tree breadth first until `visit` returns false, at most 4,000 elements.
    private static func walk(_ root: AXUIElement, _ visit: (AXUIElement, String) -> Bool) {
        var queue = [root]
        var index = 0
        while index < queue.count, index < 4_000 {
            let element = queue[index]
            index += 1
            guard visit(element, string(element, kAXRoleAttribute) ?? kAXUnknownRole) else {
                return
            }
            var children: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &children)
                == .success,
                let list = children as? [AXUIElement]
            {
                queue.append(contentsOf: list)
            }
        }
    }

    private static func element(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
            let value,
            CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return unsafeDowncast(value, to: AXUIElement.self)
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success
        else { return nil }
        return value as? String
    }

    /// The element's frame in AppKit screen coordinates.
    private static func frame(_ element: AXUIElement) -> NSRect? {
        var position: CFTypeRef?
        var size: CFTypeRef?
        guard
            AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &position)
                == .success,
            AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &size) == .success,
            let position, let size, CFGetTypeID(position) == AXValueGetTypeID(),
            CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var point = CGPoint.zero
        var extent = CGSize.zero
        guard AXValueGetValue(unsafeDowncast(position, to: AXValue.self), .cgPoint, &point),
            AXValueGetValue(unsafeDowncast(size, to: AXValue.self), .cgSize, &extent),
            extent.width > 0
        else { return nil }
        return SetupSettings.appKitFrame(CGRect(origin: point, size: extent))
    }
}

@MainActor extension SetupSettings {
    static func open(_ permission: SetupPermission) async throws {
        if permission == .shortcut {
            // Accessibility can post its registration prompt asynchronously.
            try await Task.sleep(for: .milliseconds(220))
            while promptShowing() { try await Task.sleep(for: .milliseconds(180)) }
        }
        try Task.checkCancellation()
        let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_"
                + permission.anchor)!
        NSApp.yieldActivation(toApplicationWithBundleIdentifier: bundleID)
        _ = try await NSWorkspace.shared.open(url, configuration: .init())
    }

    static func restart() throws {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = [
            "-c",
            """
            while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 0.1; done
            exec /usr/bin/open -n -a "$2" --args --setup
            """, "restart", String(ProcessInfo.processInfo.processIdentifier),
            Bundle.main.bundlePath,
        ]
        try process.run()
        NSApp.terminate(nil)
    }
}
