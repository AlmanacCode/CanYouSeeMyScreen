import AppKit

/// What the handoff needs from the desktop, so the rules can be tested without one.
@MainActor protocol SetupDesk: AnyObject {
    /// System Settings on screen, or nil when it is closed, minimised or on another Space.
    var settings: CGRect? { get }
    /// No System Settings window anywhere, so nothing it was asking can still be up.
    var settingsClosed: Bool { get }
    var promptVisible: Bool { get }
    var front: FrontApp { get }
    /// The usable part of each display, starting with the one that holds most of `frame`.
    func areas(near frame: CGRect) -> [CGRect]
    /// This app's row on a System Settings page, when macOS lets us read it.
    func row(on page: String) async -> CGRect?
    func place(_ order: SetupOrder)
    /// Above other normal windows, even when macOS leaves another app active.
    func orderFront()
    /// Onto the Space in use, in front, and asking to be the active app.
    func comeForward()
    func raiseSettings()
}

enum FrontApp { case setup, settings, other }

enum SetupOrder {
    case normal
    /// Under every normal window.
    case below
    /// Just under System Settings, and over other apps, while the shape is still leaving it.
    case behind
    /// Over other windows, once the card is clear of System Settings.
    case beside
}

/// The only owner of the setup window's order while the person is in System Settings.
///
/// Two windows at one level are ordered by whichever app was activated last, and macOS
/// activates setup again each time one of its prompts closes. So the window floats only while
/// it is clear of Settings, and otherwise sits where activation cannot leave it on top.
@MainActor final class SettingsHandoff {
    let desk: any SetupDesk
    private(set) var away = false
    private(set) var settings: CGRect?
    private(set) var prompt = false
    private(set) var front = FrontApp.setup
    /// Where the window is while it can be a card. Nil when there is no card to show.
    var card: CGRect? { didSet { arrange() } }
    private var order: SetupOrder?
    private var seen = false
    private var raised = false

    init(_ desk: any SetupDesk) { self.desk = desk }

    func begin(card: CGRect? = nil) {
        away = false
        self.card = card
        away = true
        order = nil
        seen = false
        raised = false
        update()
    }

    func update() {
        guard away else { return }
        prompt = desk.promptVisible
        settings = desk.settings
        front = desk.front
        // Settings can change its own place in the stack, so ask to sit under it each time.
        if order == .behind { order = nil }
        arrange()
        if !prompt && settings == nil && seen { desk.orderFront() }
        seen = settings != nil || (seen && prompt)
        if prompt || settings == nil {
            // Closing a prompt hands focus back to setup, so Settings must be raised again.
            raised = false
        } else if front == .settings {
            raised = true
        } else if !raised && front == .setup {
            // Only setup can pass its focus on. Never pull focus from another app.
            desk.raiseSettings()
        }
    }

    private func arrange() {
        guard away else { return }
        let next: SetupOrder
        if prompt {
            next = .below
        } else if let settings {
            if let card, front != .other {
                next = card.intersects(settings) ? .behind : .beside
            } else {
                next = .below
            }
        } else {
            next = .normal
        }
        guard next != order else { return }
        order = next
        desk.place(next)
    }

    func finish() {
        cancel()
        desk.place(.normal)
        desk.comeForward()
    }

    /// Stops ordering the window, for example because the app is quitting.
    func cancel() {
        away = false
        card = nil
        settings = nil
        prompt = false
    }

    /// After a launch, Settings can still take the front back once.
    func confirmArrival() {
        if !away && desk.front == .settings { desk.orderFront() }
    }
}

@MainActor final class MacDesk: SetupDesk {
    private let window: NSWindow
    private var settingsNumber: Int?
    init(_ window: NSWindow) { self.window = window }
    var settings: CGRect? {
        let found = SetupSettings.window()
        settingsNumber = found?.number
        return found?.frame
    }
    var settingsClosed: Bool { SetupSettings.window(onScreen: false) == nil }
    var promptVisible: Bool { SetupSettings.promptShowing() }
    var front: FrontApp {
        let app = NSWorkspace.shared.frontmostApplication
        if app?.bundleIdentifier == SetupSettings.bundleID { return .settings }
        return app == .current ? .setup : .other
    }
    func areas(near frame: CGRect) -> [CGRect] {
        func overlap(_ screen: NSScreen) -> CGFloat {
            let part = screen.frame.intersection(frame)
            return part.width * part.height
        }
        return NSScreen.screens.sorted { overlap($0) > overlap($1) }.map(\.visibleFrame)
    }
    func row(on page: String) async -> CGRect? { await SetupSettings.row(on: page) }
    func place(_ order: SetupOrder) {
        guard !window.isMiniaturized else { return }
        // Follow Settings to its Space, and stay out of Stage Manager's strip.
        window.collectionBehavior = [
            .canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications,
        ]
        let level: NSWindow.Level =
            switch order {
            case .below: .init(rawValue: NSWindow.Level.normal.rawValue - 1)
            case .beside: .floating
            case .normal, .behind: .normal
            }
        if window.level != level { window.level = level }
        if order == .behind, let settingsNumber {
            window.order(.below, relativeTo: settingsNumber)
        }
    }
    func orderFront() {
        guard !window.isMiniaturized else { return }
        window.collectionBehavior = [.moveToActiveSpace]
        window.orderFrontRegardless()
    }
    func comeForward() {
        window.collectionBehavior = [.moveToActiveSpace]
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
        // An inactive app cannot otherwise order its window over the active one.
        window.orderFrontRegardless()
        NSApp.activate()
    }
    func raiseSettings() {
        guard
            let app = NSRunningApplication.runningApplications(
                withBundleIdentifier: SetupSettings.bundleID
            ).first
        else { return }
        NSApp.yieldActivation(to: app)
        app.activate(from: .current)
    }
}
