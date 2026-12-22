import AVFoundation
import AppKit
import Coast
import Shortcut
import Testing

@testable import App

/// Window order the way macOS keeps it: by level first, then by who came forward last.
@MainActor private final class FakeDesk: SetupDesk {
    var settings: CGRect? { didSet { if settings != nil && oldValue == nil { stack.append(.settings) } } }
    var minimised = false
    var settingsClosed: Bool { settings == nil && !minimised }
    var promptVisible = false
    var front = FrontApp.setup
    var order = SetupOrder.normal
    var stack = [FrontApp.setup]
    var displays = [CGRect(x: 0, y: 0, width: 1512, height: 945)]
    /// Whether macOS honours a request to make an app active.
    var activates = true
    var raises = 0
    var forward = 0
    /// Setup's window. Without one, assume it overlaps Settings.
    weak var window: NSWindow?
    func activate(_ app: FrontApp) {
        front = app
        lift(app)
    }
    func lift(_ app: FrontApp) {
        stack.removeAll { $0 == app }
        stack.append(app)
    }
    func areas(near frame: CGRect) -> [CGRect] {
        func overlap(_ area: CGRect) -> CGFloat {
            let part = area.intersection(frame)
            return part.width * part.height
        }
        return displays.sorted { overlap($0) > overlap($1) }
    }
    func row(on page: String) async -> CGRect? { nil }
    func place(_ order: SetupOrder) {
        self.order = order
        guard order == .behind, settings != nil else { return }
        stack.removeAll { $0 == .setup }
        stack.insert(.setup, at: stack.lastIndex(of: .settings)!)
    }
    func orderFront() { lift(.setup) }
    func comeForward() {
        forward += 1
        lift(.setup)
        if activates { front = .setup }
    }
    func raiseSettings() {
        raises += 1
        if activates { activate(.settings) }
    }
    var settingsCovered: Bool {
        guard let settings, window?.frame.intersects(settings) != false else { return false }
        switch order {
        case .below: return false
        case .beside: return true
        case .normal, .behind:
            return stack.lastIndex(of: .setup)! > stack.lastIndex(of: .settings)!
        }
    }
}

private let middle = CGRect(x: 395, y: 250, width: 723, height: 600)

@MainActor @Test func settingsStayOnTopWhateverAppIsActivatedLast() {
    for activates in [true, false] {
        for card in [nil, middle] {
            let desk = FakeDesk()
            desk.activates = activates
            let handoff = SettingsHandoff(desk)
            handoff.begin(card: card)
            desk.settings = middle
            // macOS hands focus back to setup after Settings has already opened.
            desk.activate(.setup)
            handoff.update()
            #expect(!desk.settingsCovered)
            #expect(desk.raises == 1)
            desk.activate(.setup)
            handoff.update()
            #expect(!desk.settingsCovered)
        }
    }
}

@MainActor @Test func settingsAreRaisedAgainAfterALatePrompt() {
    let desk = FakeDesk()
    let handoff = SettingsHandoff(desk)
    desk.settings = middle  // Already open on another page.
    handoff.begin(card: middle)
    #expect(desk.front == .settings)
    handoff.update()
    desk.promptVisible = true
    desk.activate(.other)
    handoff.update()
    #expect(desk.order == .below)
    desk.promptVisible = false
    desk.activate(.setup)
    handoff.update()
    #expect(!desk.settingsCovered)
    #expect(desk.front == .settings)
    handoff.update()  // The activation notification.
    // A click on setup's visible edge must not start a tug of war.
    let raises = desk.raises
    desk.activate(.setup)
    handoff.update()
    #expect(desk.raises == raises)
    #expect(!desk.settingsCovered)
}

@MainActor @Test func anotherAppKeepsItsFocus() {
    let desk = FakeDesk()
    let handoff = SettingsHandoff(desk)
    handoff.begin(card: middle)
    desk.settings = middle
    desk.activate(.other)
    handoff.update()
    #expect(desk.raises == 0)
    #expect(desk.front == .other)
    #expect(desk.order == .below)
}

@MainActor @Test func aRelaunchTakesTheFrontBackFromSettingsOnce() {
    let desk = FakeDesk()
    let handoff = SettingsHandoff(desk)
    desk.settings = middle
    desk.comeForward()
    desk.activate(.settings)
    handoff.confirmArrival()
    #expect(desk.settingsCovered)
    desk.activate(.settings)
    handoff.update()
    #expect(!desk.settingsCovered)
}

@MainActor @Test func theCardNeverCoversSettings() {
    // Laptop sizes, with and without a second display to the right.
    for size in [CGSize(width: 1024, height: 628), .init(width: 1280, height: 763),
        .init(width: 1440, height: 863), .init(width: 1512, height: 945), .init(width: 2560, height: 1400)]
    {
        let area = CGRect(origin: .zero, size: size)
        let second = CGRect(x: size.width, y: 200, width: 1920, height: 1055)
        for height in [500, size.height] {
            for x in stride(from: 0, through: size.width - 723, by: 50) {
                let settings = CGRect(x: x, y: size.height - height, width: 723, height: height)
                for areas in [[area], [area, second]] {
                    let card = PermissionGuide.place(settings, areas, nil)
                    #expect(card?.intersects(settings) != true)
                    if let card { #expect(areas.contains { $0.contains(card) }) }
                    // Nowhere is free only on one very small display filled by Settings.
                    if size.width >= 1280 || areas.count == 2 { #expect(card != nil) }
                }
            }
        }
    }
}

@MainActor private final class FakeServices: SetupServices {
    var menuWindow: NSWindow?
    var wispr = false
    var microphone = AVAuthorizationStatus.authorized
    var screen = false
    var keys = false
    var opens = true
    var approved = false
    var afterReopening = false
    var requests = [Stage]()
    func screenAfterReopening() async -> Bool? { afterReopening }
    func request(_ stage: Stage) async throws {
        requests.append(stage)
        if !opens { throw CocoaError(.fileNoSuchFile) }
    }
    func choose(wispr: Bool) {}
    func agents() async -> Set<Int> { [] }
    func connect(_ index: Int) async throws {}
    func login() async throws { if !approved { throw LoginNeedsApproval() } }
    func opensAtLogin() async -> Bool { approved }
    func start(
        _ accepts: @escaping (ShortcutEvent) -> Bool, pointer: @escaping (CGPoint) -> Void,
        report: @escaping (TakeReport) -> Void
    ) async throws {}
    var listening = true
    func listen(_ active: Bool) { listening = active }
    func stop() {}
    func finishBeforeQuit() async {}
}

/// The real controller and its real window, never put on screen, on a clock the test turns.
@MainActor private final class Trip {
    let desk = FakeDesk()
    let services = FakeServices()
    let setup: SetupController
    let home: CGRect
    var now = 1000.0
    /// Every change to the window, and the longest move of any edge in one frame.
    var moves = 0
    var stride = 0.0
    private var nextPoll = 0.0
    /// When Settings last jumped. The next look at the window list has to notice first.
    private var jumped = 0.0
    private var lastSettings: CGRect?
    /// Whether the drawn switch is on.
    var on = false

    init(_ stage: Stage = .keys, reduced: Bool = false) {
        _ = NSApplication.shared
        // Every step before this one is done.
        services.screen = stage.index > Stage.screen.index
        services.keys = stage.index > Stage.keys.index
        UserDefaults.standard.set(stage.index > Stage.direct.index, forKey: SetupController.directKey)
        UserDefaults.standard.removeObject(forKey: SetupController.choiceKey)
        setup = SetupController(services, desk: desk) {}
        setup.flight.window.setFrameOrigin(CGPoint(x: 356, y: 230))
        home = setup.flight.window.frame
        desk.window = setup.flight.window
        setup.measuring = true  // Keeps checkpoints out of the defaults.
        setup.view.reduced = reduced
        setup.view.hasChoice = false
        setup.view.flow.stage = stage
        setup.clock = { [weak self] in self?.now ?? 0 }
    }
    var frame: CGRect { setup.flight.window.frame }
    var seat: CGRect? {
        PermissionGuide.place(desk.settings!, desk.areas(near: desk.settings!), nil)
    }
    /// Opens System Settings the way the button does.
    func open(_ settings: CGRect = middle) async {
        setup.handle(.advance, 0)
        await setup.permissionRequest?.value
        desk.settings = settings
        desk.activate(.settings)
        setup.appChanged()
    }
    func run(_ seconds: Double) async {
        for _ in 0..<Int((seconds * 60).rounded()) {
            now += 1.0 / 60
            let before = frame
            if desk.settings != lastSettings { jumped = now }
            lastSettings = desk.settings
            if setup.swap != nil { setup.frame() }
            if now >= nextPoll {
                setup.pollPermission()
                await setup.probe?.value
                nextPoll = now + setup.untilNextPoll
            } else {
                setup.reshape()
            }
            if frame != before { moves += 1 }
            stride = max(
                stride, abs(frame.minX - before.minX), abs(frame.maxX - before.maxX),
                abs(frame.minY - before.minY), abs(frame.maxY - before.maxY))
            #expect(setup.shape.pageInk == 0 || setup.shape.cardInk == 0)
            if setup.handoff.away && now - jumped > 0.2 { #expect(!desk.settingsCovered) }
        }
    }
    /// The desktop as the person would see it, with drawn stand-ins for the other windows.
    func picture() -> Data {
        let screen = desk.displays[0]
        @MainActor func flip(_ r: CGRect) -> CGRect {
            CGRect(x: r.minX, y: screen.maxY - r.maxY, width: r.width, height: r.height)
        }
        let shape = setup.shape
        let view = setup.view
        let lit = AccessGallery.shape(
            view, setup.card, frame.size, pageInk: shape.pageInk, cardInk: shape.cardInk, scale: 1)
        let image = Canvas.snapshot(screen, scale: 1) {
            NSColor(white: 0.62, alpha: 1).setFill()
            screen.fill()
            Canvas.box(CGRect(x: 120, y: 90, width: 1000, height: 700), 12, .white)
            @MainActor func ours() {
                NSImage(cgImage: lit, size: frame.size).draw(
                    in: flip(frame), from: .zero, operation: .sourceOver, fraction: 1,
                    respectFlipped: true, hints: nil)
            }
            @MainActor func settings() {
                guard let settings = desk.settings else { return }
                let r = flip(settings)
                Canvas.box(r, 12, NSColor(white: 0.16, alpha: 1), .black)
                let row = CGRect(x: r.minX + 220, y: r.minY + 150, width: 480, height: 46)
                Canvas.box(row, 9, NSColor(white: 0.21, alpha: 1), Paint().drawing, 2)
                Canvas.text(
                    "Can You See My Screen", .init(14), row.minX + 16, row.midY, left: true)
                let track = CGRect(x: row.maxX - 54, y: row.midY - 11, width: 38, height: 22)
                Canvas.box(track, 11, on ? .systemBlue : .gray)
                Canvas.box(
                    CGRect(x: on ? track.maxX - 20 : track.minX + 2, y: track.minY + 2, width: 18,
                        height: 18), 9, .white)
            }
            let over = desk.order == .beside
                || desk.stack.lastIndex(of: .setup)! > desk.stack.lastIndex(of: .settings) ?? -1
            if over { settings(); ours() } else { ours(); settings() }
        }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
    }
    func expectCard(_ comment: Comment? = nil) {
        #expect(frame == seat, comment)
        #expect(setup.card.alphaValue == 1 && setup.view.alphaValue == 0, comment)
        #expect(desk.order == .beside, comment)
    }
    /// Full size, in front, and exactly as the closing flight expects to find it.
    func expectWindow(_ comment: Comment? = nil, at place: CGRect? = nil) {
        #expect(frame == place ?? home, comment)
        #expect(setup.shape.atHome && setup.dressed && setup.shapeClock == nil, comment)
        #expect(setup.view.alphaValue == 1 && setup.card.superview == nil, comment)
        #expect(setup.flight.card.frame.origin == .zero, comment)
        #expect(setup.flight.window.contentView?.layer?.masksToBounds == false, comment)
        #expect(desk.order == .normal && desk.stack.last == .setup, comment)
    }
}

@MainActor @Suite(.serialized) struct SettingsTrip {
    @Test func theWindowBecomesTheCardAndComesBack() async {
        let trip = Trip()
        await trip.open()
        await trip.run(1.2)
        trip.expectCard()
        // The switch goes on. Nothing moves until the person has seen it.
        trip.services.keys = true
        trip.moves = 0
        await trip.run(HandoffTiming.settle)
        #expect(trip.moves == 0)
        #expect(trip.setup.stage == .keys)
        await trip.run(1.4)
        #expect(trip.setup.stage == .keys)
        #expect(trip.setup.view.flow.confirming)
        #expect(!trip.setup.handoff.away)
        trip.expectWindow()
        await trip.run(2)
        #expect(trip.setup.stage == .apple)
        trip.expectWindow()
        #expect(trip.stride < 45)
    }

    @Test func microphoneConfirmsBeforeAdvancingAndBackStaysPut() async {
        let trip = Trip(.mic, reduced: true)
        trip.services.microphone = .notDetermined
        trip.setup.handle(.advance, 0)
        await trip.setup.permissionRequest?.value
        trip.services.microphone = .authorized
        trip.setup.pollPermission()
        #expect(trip.setup.view.allowed.contains(.microphone))
        #expect(!trip.setup.view.showForward)
        trip.setup.handle(.advance, 0)
        await trip.run(1.45)
        #expect(trip.setup.stage == .mic)
        await trip.run(0.1)
        #expect(trip.setup.stage == .screen)
        trip.setup.navigate(back: true)
        await trip.run(2)
        #expect(trip.setup.stage == .mic)
        #expect(trip.setup.view.showForward)
        trip.setup.navigate(back: false)
        #expect(trip.setup.stage == .screen)
    }

    @Test func aSampleAloneCannotCompleteDirectCapture() async {
        let trip = Trip(.direct, reduced: true)
        trip.setup.view.flow.sampled = true
        trip.desk.promptVisible = true
        trip.setup.handle(.advance, 0)
        await trip.run(2)
        #expect(!trip.setup.grants.contains(.direct))
        trip.desk.promptVisible = false
        await trip.run(2)
        #expect(trip.setup.stage == .direct)
        #expect(!trip.setup.view.allowed.contains(.direct))
        trip.setup.handle(.advance, 0)
        #expect(trip.setup.grants.contains(.direct))
        await trip.run(1.4)
        #expect(trip.setup.stage == .direct && trip.setup.view.flow.confirming)
        await trip.run(0.3)
        #expect(trip.setup.stage == .keys)
    }

    @Test func aSwitchTurnedStraightBackOffKeepsTheCard() async {
        let trip = Trip()
        await trip.open()
        await trip.run(1.2)
        trip.services.keys = true
        await trip.run(0.4)
        trip.services.keys = false
        await trip.run(1.5)
        #expect(trip.setup.stage == .keys)
        trip.expectCard()
    }

    @Test func backAndNextWorkAtAnyMoment() async {
        for moment in [0, 0.07, 0.2, 0.4, 0.62] {
            let away = Trip()
            await away.open()
            await away.run(moment)
            away.setup.navigate(back: false)  // Forward is unavailable on a first visit.
            await away.setup.permissionRequest?.value
            await away.run(1.2)
            away.expectCard("next while shrinking, \(moment)")
            #expect(away.stride < 45)

            let back = Trip()
            await back.open()
            await back.run(moment)
            back.setup.navigate(back: true)
            await back.run(1.5)
            #expect(back.setup.stage == .direct)
            back.expectWindow("back while shrinking, \(moment)")
            #expect(back.stride < 45)

            for goesBack in [true, false] {
                let trip = Trip()
                await trip.open()
                await trip.run(1.2)
                trip.services.keys = true
                await trip.run(HandoffTiming.settle + 0.2 + moment)
                #expect(trip.setup.stage == .keys)
                trip.setup.navigate(back: goesBack)
                await trip.run(1.2)
                #expect(trip.setup.stage == (goesBack ? .direct : .keys))
                await trip.run(2.5)
                #expect(trip.setup.stage == (goesBack ? .direct : .apple))
                trip.expectWindow("while growing, \(moment)")
                #expect(trip.stride < 45)
            }
        }
    }

    @Test func aSwitchCanGoOnBeforeTheCardArrives() async {
        for moment in [0, 0.07, 0.2, 0.4, 0.62] {
            let trip = Trip()
            await trip.open()
            await trip.run(moment)
            trip.services.keys = true
            await trip.run(4.5)
            #expect(trip.setup.stage == .apple)
            trip.expectWindow()
            #expect(trip.stride < 45)
        }
    }

    @Test func settingsThatNeverOpenLeaveTheWindowAlone() async {
        let trip = Trip()
        trip.services.opens = false
        trip.setup.handle(.advance, 0)
        await trip.setup.permissionRequest?.value
        await trip.run(1)
        #expect(trip.setup.view.notice != nil)
        #expect(!trip.setup.handoff.away)
        #expect(trip.moves == 0)
        trip.expectWindow()
        // Reported as opened, but no window ever appears.
        let silent = Trip()
        silent.setup.handle(.advance, 0)
        await silent.setup.permissionRequest?.value
        await silent.run(2)
        #expect(silent.moves == 0)
        silent.expectWindow()
    }

    @Test func theCardFollowsSettingsAndComesBackWhenTheyClose() async {
        let trip = Trip()
        await trip.open()
        await trip.run(1.2)
        for origin in [CGPoint(x: 40, y: 200), CGPoint(x: 780, y: 20), CGPoint(x: 395, y: 250)] {
            trip.desk.settings?.origin = origin
            await trip.run(1.2)
            trip.expectCard()
        }
        // A gap in the window list is not a closed window.
        let open = trip.desk.settings
        trip.moves = 0
        trip.desk.settings = nil
        await trip.run(0.2)
        trip.desk.settings = open
        await trip.run(0.6)
        #expect(trip.moves == 0)
        trip.expectCard()

        trip.desk.settings = nil
        await trip.run(1.8)
        #expect(trip.setup.stage == .keys)
        trip.expectWindow()
        trip.desk.settings = middle
        await trip.run(1.4)
        trip.expectCard()
    }

    @Test func withNoRoomTheWindowWaitsUnderSettings() async {
        let trip = Trip()
        trip.desk.displays = [CGRect(x: 0, y: 0, width: 1024, height: 628)]
        await trip.open(CGRect(x: 150, y: 0, width: 723, height: 628))
        await trip.run(1)
        #expect(trip.seat == nil)
        #expect(trip.moves == 0)
        #expect(trip.desk.order == .below)
        trip.services.keys = true
        await trip.run(3.5)
        #expect(trip.setup.stage == .apple)
        trip.expectWindow()
    }

    @Test func onASecondDisplayItGrowsWhereThePersonIsLooking() async {
        let trip = Trip()
        let second = CGRect(x: 1512, y: -100, width: 1920, height: 1055)
        trip.desk.displays.append(second)
        await trip.open(middle.offsetBy(dx: 1700, dy: 0))
        await trip.run(1.4)
        trip.expectCard()
        #expect(second.contains(trip.frame))
        trip.services.keys = true
        await trip.run(2.2)
        trip.expectWindow(
            at: CGRect(
                x: second.midX - 400, y: round(second.midY - 242), width: 800, height: 484))
    }

    @Test func reducedMotionSettlesAtOnce() async {
        let trip = Trip(reduced: true)
        await trip.open()
        await trip.run(0.2)
        #expect(trip.moves == 1)
        trip.expectCard()
        trip.services.keys = true
        await trip.run(HandoffTiming.settle)
        #expect(trip.moves == 1)
        await trip.run(0.3)
        #expect(trip.moves == 2)
        #expect(trip.setup.stage == .keys)
        await trip.run(1.6)
        #expect(trip.setup.stage == .apple)
        trip.expectWindow()
    }

    @Test func aPromptIsNeverCovered() async {
        let trip = Trip(.screen)
        trip.desk.promptVisible = true
        await trip.open()
        await trip.run(1)
        #expect(trip.moves == 0)
        #expect(trip.desk.order == .below)
        trip.desk.promptVisible = false
        await trip.run(1.4)
        trip.expectCard()
        trip.desk.promptVisible = true
        await trip.run(0.3)
        #expect(trip.desk.order == .below)
    }

    @Test func quittingStopsTheTripWhereItIs() async {
        for moment in [0.1, 0.3, 1.2] {
            let trip = Trip()
            await trip.open()
            await trip.run(moment)
            trip.setup.cleanUp()
            let forward = trip.desk.forward
            let order = trip.desk.order
            trip.moves = 0
            trip.desk.settings = nil
            trip.setup.appChanged()
            #expect(trip.setup.shapeClock == nil && !trip.setup.handoff.away)
            #expect(trip.moves == 0 && trip.desk.forward == forward && trip.desk.order == order)
        }
    }

    @Test func ourReopenStepWaitsUntilTheMacOSOfferHasGone() async {
        let trip = Trip(.screen)
        trip.services.afterReopening = true
        await trip.open()
        await trip.run(1.4)
        #expect(trip.setup.card.message == SetupController.reopenCue)
        await trip.run(8)
        #expect(trip.setup.stage == .screen)
        trip.expectCard()
        // Minimised or on another Space, Settings can still be asking.
        trip.desk.minimised = true
        trip.desk.settings = nil
        await trip.run(3)
        #expect(trip.setup.stage == .screen)
        trip.desk.minimised = false
        await trip.run(1.5)
        #expect(trip.setup.stage == .reopen)
        trip.expectWindow()
    }

    @Test func leavingHandsFreeKeepsTheStopShortcut() {
        let trip = Trip(.handsStop)
        trip.setup.recording = true
        trip.setup.resigned()
        #expect(trip.services.listening)
        #expect(trip.setup.shortcut(.up))
        #expect(!trip.services.listening)
        #expect(trip.setup.view.flow.awaiting == .handsStopped)
    }

    @Test func aRelaunchResumesAfterScreenRecording() async throws {
        let trip = Trip(.screen)
        let suite = "setup-test-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        for saved in [Stage.screen, .reopen] {
            defaults.set(true, forKey: SetupController.directKey)
            trip.setup.persist(saved, defaults: defaults)
            trip.setup.view.flow = SetupFlow()
            trip.setup.restore(defaults: defaults)
            #expect(!defaults.bool(forKey: SetupController.directKey))
            let granted: Set<SetupPermission> = [.microphone, .screen]
            #expect(SetupPermission.resume(trip.setup.stage, granted: granted) == .screen)
            trip.services.screen = true
            trip.setup.pollPermission()
            #expect(trip.setup.view.flow.confirming)
            await trip.run(2.2)
            #expect(trip.setup.stage == .direct)
        }
    }

    @Test func openAtLoginTakesTheSameTrip() async {
        let trip = Trip(.login)
        trip.setup.handle(.advance, 0)
        while trip.setup.requesting { await Task.yield() }
        trip.desk.settings = middle
        trip.desk.activate(.settings)
        await trip.run(1.2)
        trip.expectCard()
        trip.services.approved = true
        await trip.run(0.6)
        #expect(trip.setup.stage == .login)
        await trip.run(2)
        #expect(trip.setup.stage == .ready)
        trip.expectWindow()
    }

    /// Set SETUP_HANDOFF_FRAMES to a folder to draw the trip frame by frame.
    @Test func frames() async throws {
        guard let path = ProcessInfo.processInfo.environment["SETUP_HANDOFF_FRAMES"] else { return }
        for (name, stage) in [("screen", Stage.screen), ("keys", .keys), ("login", .login)] {
            let trip = Trip(stage)
            if let icon = NSImage(contentsOfFile: "design/logo/app-icon-128.png") {
                trip.setup.card.appIcon = icon
            }
            let folder = URL(fileURLWithPath: path).appendingPathComponent(name)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var count = 0
            func shoot(_ frames: Int) async throws {
                for _ in 0..<frames {
                    await trip.run(1.0 / 60)
                    try trip.picture().write(
                        to: folder.appendingPathComponent(String(format: "%03d.png", count)))
                    count += 1
                }
            }
            try await shoot(6)
            if stage == .login {
                trip.setup.handle(.advance, 0)
                while trip.setup.requesting { await Task.yield() }
                trip.desk.settings = middle
                trip.desk.activate(.settings)
            } else {
                await trip.open()
            }
            try await shoot(66)
            trip.services.approved = true
            trip.services.keys = true
            trip.services.screen = true
            trip.on = true
            try await shoot(120)
        }
    }
}
