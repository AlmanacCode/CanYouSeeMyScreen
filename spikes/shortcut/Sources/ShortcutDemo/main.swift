import AppKit
import Carbon
import IOKit.hid
import ShortcutKit

setbuf(stdout, nil)
let args = Set(CommandLine.arguments.dropFirst())
let fn = CGEventFlags.maskSecondaryFn
let ctrl = CGEventFlags.maskControl
let chord: CGEventFlags = [fn, ctrl]
let machTimebase: mach_timebase_info_data_t = {
    var info = mach_timebase_info_data_t()
    mach_timebase_info(&info)
    return info
}()
let keyboardMask: CGEventMask = [CGEventType.flagsChanged, .keyDown, .keyUp].reduce(0) {
    $0 | (1 << $1.rawValue)
}

func timestamp() -> UInt64 { DispatchTime.now().uptimeNanoseconds }

func assertTransitions() {
    var count = 0
    func check(_ state: inout ShortcutState, _ type: CGEventType, _ flags: CGEventFlags,
               _ key: CGKeyCode, _ expected: ShortcutEvent?, swallow: Bool = false, repeatKey: Bool = false) {
        let result = state.handle(type, flags: flags, key: key, repeated: repeatKey)
        precondition(result.event == expected && result.swallow == swallow,
                     "step \(count) returned \(result)")
        count += 1
    }
    for (first, last, firstKey, lastKey) in [(fn, ctrl, 63, 59), (ctrl, fn, 59, 63)] {
        for releaseFirst in [false, true] {
            var state = ShortcutState()
            check(&state, .flagsChanged, first, CGKeyCode(firstKey), nil)
            check(&state, .flagsChanged, chord, CGKeyCode(lastKey), .down)
            check(&state, .flagsChanged, releaseFirst ? last : first,
                  CGKeyCode(releaseFirst ? firstKey : lastKey), .up)
            check(&state, .flagsChanged, [], CGKeyCode(releaseFirst ? lastKey : firstKey), nil)
        }
    }
    var state = ShortcutState()
    check(&state, .flagsChanged, chord, 59, .down)
    check(&state, .keyDown, chord, 49, .lock, swallow: true)
    check(&state, .keyDown, chord, 49, nil, swallow: true, repeatKey: true)
    check(&state, .keyUp, chord, 49, nil, swallow: true)
    check(&state, .flagsChanged, ctrl, 63, nil)
    check(&state, .flagsChanged, [], 59, nil)
    check(&state, .flagsChanged, chord, 63, .up)
    check(&state, .flagsChanged, ctrl, 63, nil)
    check(&state, .flagsChanged, chord, 63, nil)
    check(&state, .flagsChanged, ctrl, 63, nil)
    check(&state, .flagsChanged, [], 59, nil)
    check(&state, .flagsChanged, chord, 63, .down)
    check(&state, .keyDown, chord, 123, .cancel)
    check(&state, .keyUp, chord, 123, nil)
    check(&state, .flagsChanged, chord, 63, nil)
    precondition(state.reconcile(flags: [], keyDown: false) == nil)
    check(&state, .flagsChanged, chord, 63, .down)
    precondition(state.reconcile(flags: ctrl, keyDown: false) == .cancel)
    precondition(state.reconcile(flags: [], keyDown: false) == nil)
    check(&state, .flagsChanged, chord, 63, .down)
    precondition(state.cancel() == .cancel)
    precondition(state.cancel() == nil)

    let custom = Shortcut(flags: [.maskControl, .maskShift], key: 40)!
    state = ShortcutState(shortcut: custom)
    check(&state, .keyDown, custom.flags, 40, .down, swallow: true)
    check(&state, .keyDown, custom.flags, 40, nil, swallow: true, repeatKey: true)
    check(&state, .keyUp, custom.flags, 40, .up, swallow: true)
    check(&state, .keyDown, custom.flags, 40, .down, swallow: true)
    precondition(state.cancel() == .cancel)
    precondition(state.reconcile(flags: [], keyDown: false) == nil)
    check(&state, .keyDown, custom.flags, 40, .down, swallow: true)
    check(&state, .keyUp, custom.flags, 40, .up, swallow: true)
    precondition(Shortcut(flags: .maskCommand, key: 8) == nil)
    print("PASS \(count) event transitions plus interruption, missed release and validation")
}

func describe(_ label: String, _ type: CGEventType, _ event: CGEvent) {
    let key = event.getIntegerValueField(.keyboardEventKeycode)
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        print("\(label) t=\(timestamp()) disabled=\(type.rawValue)")
    } else if type == .flagsChanged || [49, 123, 124].contains(key) {
        let age = Double(Int64(timestamp()) - Int64(event.timestamp)) / 1_000_000
        print("\(label) t=\(timestamp()) type=\(type.rawValue) key=\(key) flags=\(String(event.flags.rawValue, radix: 16)) age_ms=\(String(format: "%.3f", age))")
    }
}

func installTap(_ options: CGEventTapOptions, _ location: CGEventTapLocation) -> CFMachPort? {
    let isActive = options == .defaultTap
    let probeID = isActive ? 1 : (location == .cghidEventTap ? 2 : 3)
    guard let port = CGEvent.tapCreate(
        tap: location, place: isActive ? .headInsertEventTap : .tailAppendEventTap,
        options: options, eventsOfInterest: keyboardMask, callback: { _, type, event, info in
            let probeID = Int(bitPattern: info)
            let active = probeID == 1
            let label = active ? "active" : (probeID == 2 ? "hid-tap" : "listen")
            describe(label, type, event)
            if type == .tapDisabledByTimeout && active, let activeProbe {
                CGEvent.tapEnable(tap: activeProbe, enable: true)
            }
            if active && args.contains("block-synthetic"), event.getIntegerValueField(.eventSourceUserData) == 7811 {
                return nil
            }
            if active && type == .keyDown && event.flags.contains(chord) {
                let key = event.getIntegerValueField(.keyboardEventKeycode)
                if key == 49 && args.contains("stall") { Thread.sleep(forTimeInterval: 1) }
                if key == 49 && args.contains("block-space") { return nil }
            }
            return Unmanaged.passUnretained(event)
        }, userInfo: UnsafeMutableRawPointer(bitPattern: probeID)
    ), let source = CFMachPortCreateRunLoopSource(nil, port, 0) else { return nil }
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    return port
}

func synthetic(_ variant: String, holdSeconds: Double = 0) {
    guard CGPreflightPostEventAccess() else {
        print("post denied")
        exit(2)
    }
    let source = CGEventSource(stateID: .privateState)
    func post(_ key: CGKeyCode, _ type: CGEventType, _ flags: CGEventFlags) {
        let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: type != .keyUp)!
        event.type = type
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: 7811)
        event.timestamp = timestamp()
        print("posted t=\(event.timestamp) type=\(type.rawValue) key=\(key)")
        event.post(tap: .cghidEventTap)
        Thread.sleep(forTimeInterval: 0.025)
    }
    post(63, .flagsChanged, fn)
    post(59, .flagsChanged, chord)
    Thread.sleep(forTimeInterval: holdSeconds)
    if variant != "hold" {
        let key: CGKeyCode = variant == "arrow" ? 123 : 49
        post(key, .keyDown, chord)
        post(key, .keyUp, chord)
    }
    post(59, .flagsChanged, fn)
    post(63, .flagsChanged, [])
    if variant == "lock" {
        post(59, .flagsChanged, ctrl)
        post(63, .flagsChanged, chord)
        post(63, .flagsChanged, ctrl)
        post(59, .flagsChanged, [])
    }
}

func reportPermissions() {
    print("ax=\(AXIsProcessTrusted()) listen=\(CGPreflightListenEventAccess()) post=\(CGPreflightPostEventAccess()) hid=\(IOHIDCheckAccess(kIOHIDRequestTypeListenEvent).rawValue) secure=\(IsSecureEventInputEnabled())")
}

func reportWispr() {
    for app in NSRunningApplication.runningApplications(withBundleIdentifier: "com.electron.wispr-flow") {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(AXUIElementCreateApplication(app.processIdentifier),
                                                  kAXWindowsAttribute as CFString, &value)
        print("Wispr AX windows status=\(error.rawValue) count=\((value as? [AXUIElement])?.count ?? 0)")
    }
    let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        as? [[String: Any]] ?? []
    let visible = windows.filter { ($0[kCGWindowOwnerName as String] as? String)?.hasPrefix("Wispr Flow") == true }
    let layers = visible.compactMap { $0[kCGWindowLayer as String] as? Int }
    print("Wispr on-screen windows=\(visible.count) layers=\(layers)")
    var count: UInt32 = 0
    _ = CGGetEventTapList(0, nil, &count)
    var taps = Array(repeating: CGEventTapInformation(), count: Int(count))
    let status = CGGetEventTapList(count, &taps, &count)
    print("tap inventory status=\(status.rawValue) count=\(count)")
    for tap in taps.prefix(Int(count)) {
        let app = NSRunningApplication(processIdentifier: tap.tappingProcess)
        print("tap=\(tap.eventTapID) location=\(tap.tapPoint.rawValue) options=\(tap.options.rawValue) mask=\(String(tap.eventsOfInterest, radix: 16)) enabled=\(tap.enabled) app=\(app?.bundleIdentifier ?? "unknown")")
    }
}

var activeProbe: CFMachPort?
if args.contains("self-test") { assertTransitions(); exit(0) }
reportPermissions()
if args.contains("permissions") { exit(0) }
if args.contains("virtual"), #available(macOS 15, *) {
    Task.detached {
        print("corehid virtual keyboard created=\(await checkVirtualKeyboard())")
        exit(0)
    }
    RunLoop.main.run(until: Date().addingTimeInterval(3))
    exit(3)
}
if !args.contains("sink"), let variant = CommandLine.arguments.dropFirst().first(where: { ["hold", "lock", "arrow"].contains($0) }) {
    synthetic(variant, holdSeconds: args.contains("long") ? 1.5 : 0.25)
    exit(0)
}
if args.contains("wispr") { reportWispr(); exit(0) }

if args.contains("request-listen") { print("request listen=\(CGRequestListenEventAccess())") }
if args.contains("request-ax") {
    let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
    print("request ax=\(AXIsProcessTrustedWithOptions(options))")
}

let monitor = ShortcutMonitor { event, stamp in
    let now = timestamp()
    print("shortcut \(event.rawValue) t=\(now) age_ms=\(Double(Int64(now) - Int64(stamp)) / 1_000_000)")
}
let probe = args.contains("probe")
var listenProbe: CFMachPort?
var appKit: Any?
var hid: IOHIDManager?

let appKitLoop = args.contains("appkit-loop")
if appKitLoop {
    NSApplication.shared.setActivationPolicy(.accessory)
    NSApplication.shared.finishLaunching()
}
var coreHID: Task<Void, Never>?
if probe {
    if #available(macOS 15, *) { coreHID = startCoreHIDProbe() }
    listenProbe = installTap(.listenOnly, .cgSessionEventTap)
    activeProbe = installTap(.defaultTap, .cgSessionEventTap)
    let hidTap = installTap(.listenOnly, .cghidEventTap)
    print("tap session listen=\(listenProbe != nil) active=\(activeProbe != nil) hidListen=\(hidTap != nil)")
    appKit = NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged, .keyDown, .keyUp]) { event in
        if event.type == .flagsChanged || [49, 123, 124].contains(event.keyCode) {
            print("appkit t=\(timestamp()) type=\(event.type.rawValue) key=\(event.keyCode) flags=\(String(event.modifierFlags.rawValue, radix: 16)) age_ms=\(Double(timestamp()) / 1e6 - event.timestamp * 1e3)")
        }
    }
    print("appkit token=\(appKit != nil)")
    let manager = IOHIDManagerCreate(nil, IOOptionBits(kIOHIDOptionsTypeNone))
    hid = manager
    IOHIDManagerSetDeviceMatching(manager, ["DeviceUsagePage": 1, "DeviceUsage": 6] as CFDictionary)
    IOHIDManagerRegisterInputValueCallback(manager, { _, _, _, value in
        let element = IOHIDValueGetElement(value)
        let page = IOHIDElementGetUsagePage(element)
        let usage = IOHIDElementGetUsage(element)
        if page != 7 || usage >= 224 || usage == 44 {
            let elapsedTicks = Int64(mach_absolute_time()) - Int64(IOHIDValueGetTimeStamp(value))
            let age = Double(elapsedTicks) * Double(machTimebase.numer) / Double(machTimebase.denom) / 1e6
            print("hid t=\(timestamp()) page=\(page) usage=\(usage) value=\(IOHIDValueGetIntegerValue(value)) age_ms=\(age)")
        }
    }, nil)
    IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
    let result = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    let devices = IOHIDManagerCopyDevices(manager)
    print("hid open=\(String(UInt32(bitPattern: result), radix: 16)) devices=\(devices.map(CFSetGetCount) ?? 0)")
} else {
    print("monitor started=\(monitor.start())")
}

if args.contains("sink") {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    app.finishLaunching()
    let box = NSTextField(frame: NSRect(x: 20, y: 25, width: 380, height: 30))
    let window = NSWindow(contentRect: NSRect(x: 100, y: 200, width: 420, height: 100),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
    window.title = "Shortcut probe — scratch field"
    window.contentView?.addSubview(box)
    window.makeKeyAndOrderFront(nil)
    window.makeFirstResponder(box)
    app.activate(ignoringOtherApps: true)
    let local = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { event in
        if event.type == .flagsChanged || [49, 123, 124].contains(event.keyCode) {
            print("sink t=\(timestamp()) type=\(event.type.rawValue) key=\(event.keyCode)")
        }
        return event
    }
    func pump(_ seconds: Double) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if let event = app.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) {
                app.sendEvent(event)
            }
        }
    }
    pump(0.7)
    if !app.isActive {
        app.activate(ignoringOtherApps: true)
        pump(1.2)
    }
    guard app.isActive && window.isKeyWindow else {
        print("scratch field did not gain focus: active=\(app.isActive) key=\(window.isKeyWindow) front=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "none")")
        exit(3)
    }
    let clipboard = NSPasteboard.general.changeCount
    print("sink ready t=\(timestamp())")
    if args.contains("secure") {
        print("secure enable=\(EnableSecureEventInput()) status=\(IsSecureEventInputEnabled())")
        RunLoop.main.run(until: Date().addingTimeInterval(4))
        print("secure disable=\(DisableSecureEventInput()) status=\(IsSecureEventInputEnabled())")
    } else if args.contains("wait") {
        Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { _ in
            print("sink clipboard_changes=\(NSPasteboard.general.changeCount - clipboard) field_length=\(box.currentEditor()?.string.count ?? box.stringValue.count)")
            exit(0)
        }
        app.run()
    } else if args.contains("url") {
        let workspace = NSWorkspace.shared
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        for action in ["start-hands-free", "stop-hands-free"] {
            let url = URL(string: "wispr-flow://\(action)")!
            workspace.open(url, configuration: config) { app, error in
                print("url \(action) t=\(timestamp()) receiver=\(app?.bundleIdentifier ?? "none") result=\(error == nil)")
            }
            if action == "start-hands-free", args.contains("speak") {
                let voice = Process()
                voice.executableURL = URL(fileURLWithPath: "/usr/bin/say")
                voice.arguments = ["The purple lighthouse is ready."]
                pump(0.55)
                do { try voice.run() } catch { print("speech playback failed: \(error)") }
                pump(2.0)
            } else {
                pump(3)
            }
        }
    } else {
        let variant = ["hold", "lock", "arrow"].first(where: args.contains) ?? "hold"
        DispatchQueue.global().async { synthetic(variant, holdSeconds: 0.25) }
        RunLoop.main.run(until: Date().addingTimeInterval(2))
    }
    let field = box.currentEditor()?.string ?? box.stringValue
    print("sink clipboard_changes=\(NSPasteboard.general.changeCount - clipboard) field_length=\(field.count) known_phrase=\(field.localizedCaseInsensitiveContains("purple lighthouse"))")
    if let local { NSEvent.removeMonitor(local) }
    monitor.stop()
    exit(0)
}

if appKitLoop {
    Timer.scheduledTimer(withTimeInterval: 8, repeats: false) { _ in exit(0) }
    NSApplication.shared.run()
}
let deadline = Date().addingTimeInterval(args.contains("poll") ? 30 : 8)
repeat {
    RunLoop.main.run(until: min(deadline, Date().addingTimeInterval(1)))
    if args.contains("poll") {
        reportPermissions()
        if probe {
            if listenProbe == nil { listenProbe = installTap(.listenOnly, .cgSessionEventTap) }
            if activeProbe == nil { activeProbe = installTap(.defaultTap, .cgSessionEventTap) }
            print("retry listen=\(listenProbe != nil) active=\(activeProbe != nil)")
        } else {
            print("retry active=\(monitor.start())")
        }
    }
} while Date() < deadline
monitor.stop()
if let appKit { NSEvent.removeMonitor(appKit) }
coreHID?.cancel()
if let hid { IOHIDManagerClose(hid, IOOptionBits(kIOHIDOptionsTypeNone)) }
