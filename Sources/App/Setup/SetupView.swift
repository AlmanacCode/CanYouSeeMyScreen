import AgentSetup
import AppKit
import Coast

enum Action: Hashable {
    case advance, skip, back, forward
    case voice(Bool)
    case agent(Int)
    case skill, play, seek, close, minimize
}

@MainActor final class SetupView: FocusCanvas {
    // Remote accessibility clients retain identifiers across separate queries.
    var accessibleControls: [Action: AccessibleControl] = [:]
    var showingSkill = false
    var agentScanComplete = false
    var failedAgents = [Int: String]()
    var flow = SetupFlow()
    var stage: Stage { flow.stage }
    var reduced = false
    var elapsed = 10.0
    var insertedAt = -1.0
    var firstNewLine = 0
    var revealingPaste: Bool {
        !reduced && stage.chat && stage != .done && elapsed - insertedAt < 0.35
    }
    var opacity = 1.0
    var lastSky: String?
    var targetSky: String?
    var rise = 1.0
    lazy var firstLight = FirstLight()
    var renderSky = true
    var clock = 0.0
    var scale: CGFloat = 2
    /// While the window travels, its picture shows none of the glass behind a page's rows.
    var wordless = false
    var sky: SkyFrame {
        let name = showingSkill ? "skill" : stage.sky
        let glass = wordless && ["voice", "agents"].contains(name)
        var result = SkyFrame(
            glass ? "keys" : name, clock: reduced ? 0 : clock,
            celebration: stage == .ready && !reduced ? elapsed : 10, available: flow.available)
        if glass { result.altitude = SkyFrame(name).altitude }
        if let lastSky, let targetSky, rise < 1 {
            result.travel(from: lastSky, to: targetSky, fraction: rise)
        }
        return result
    }
    var paint = Paint()
    var targets: [(Action, CGRect)] = []
    var pressed: Action?
    var instructions = [String]()
    var primary = ""
    var playerPosition = 0.0
    var focus: Action?
    var action: ((Action, CGFloat) -> Void)?
    var preview: [Stage: (RecordingMedia, CGImage)] = [:]
    var trace: Int?
    var fixture = false
    var autoPaste = true
    var allowed = Set<SetupPermission>()
    var hasChoice = true
    var notice: String?
    var agentName: String { Layout.agents[flow.agent] }
    override func draw(_ dirtyRect: NSRect) {
        targets = []
        instructions = []
        primary = ""
        Canvas.group {
            NSBezierPath(roundedRect: bounds, xRadius: Coast.unit, yRadius: Coast.unit).addClip()
            if renderSky { firstLight.draw(sky, scale: scale) }
            if stage == .ready && !reduced { Canvas.celebration(elapsed) }
            if renderSky { drawButtons() }
            Canvas.group(opacity) {
                content()
                let heading = stage.heading(allowed: allowed)
                if !heading.isEmpty { spokenText(heading, Layout.status, 400, 21.6) }
                navigation()
                if let focus, let r = targets.first(where: { $0.0 == focus })?.1 {
                    Canvas.box(r.insetBy(dx: -3, dy: -3), Coast.corner, .clear, .white, 2)
                }
            }
            if !fixture { updateAccess() }
            if let notice {
                Canvas.box(Layout.notice, Coast.corner, Paint.guide)
                Canvas.notice(notice, in: Layout.notice, style: Layout.label)
            }
        }
    }
    func button(
        _ title: String, _ y: CGFloat, width: CGFloat = Layout.actionWidth,
        x: CGFloat = Layout.center,
        height: CGFloat = Layout.actionHeight, arrow: Bool = false, action: Action = .advance
    ) {
        let r = CGRect(x: x - width / 2, y: y, width: width, height: height)
        Canvas.button(
            title, in: r,
            style: action == .skip
                ? .secondary : stage.index >= Stage.handsHold.index ? .dark : .primary,
            pressed: pressed == action, focused: focus == action, arrow: arrow)
        if action == .advance { primary = title }
        targets.append((action, r))
    }
    func content() {
        if stage == .agents && showingSkill {
            spokenText("Recording skill", .title, 400, 59)
            instructions.append(AgentSetup.skill)
            Canvas.groupCard(.init(x: 58, y: 91, width: 684, height: 298))
            (AgentSetup.skill as NSString).draw(
                with: .init(x: 80, y: 105, width: 640, height: 274),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: [
                    .font: Coast.font(Layout.time.size, 440), .foregroundColor: Paint.label,
                ])
            button("Back", 406.7, action: .skill)
            return
        }
        if let permission = stage.permission, allowed.contains(permission) {
            let label = showForward ? "Next" : (permission == .direct ? "Continue" : nil)
            prompt(
                permission.confirmation, ["You’re ready for the next step."],
                label, Layout.actionWidth)
            return
        }
        switch stage {
        case .welcome:
            spokenText("Can you see my screen?", Layout.welcome, 400, 163.3)
            spokenText("Walk your agent through what’s on your screen.", Layout.lede, 400, 213.1)
            button("Start", 253.6)
            Canvas.privacy()
        case .mic:
            prompt(
                "Allow microphone", ["This records what you say."], "Allow microphone",
                Layout.micWidth)
        case .refused:
            prompt("Microphone is off", ["Turn it on in System Settings to record what you say."])
        case .screen:
            prompt(
                "Screen & System Audio Recording",
                ["Turn on Can You See My Screen in System Settings."])
        case .direct:
            if flow.sampled {
                prompt(
                    "Screen capture works", ["Finish any macOS prompt, then continue."],
                    "Continue", Layout.actionWidth)
            } else {
                prompt(
                    "Test screen capture", ["If macOS asks, choose Allow. Nothing is saved."],
                    "Test capture", Layout.actionWidth)
            }
        case .reopen:
            prompt(
                "Reopen the app",
                [
                    "Screen recording turns on when the app",
                    "reopens. Setup will pick up here.",
                ],
                "Reopen", Layout.actionWidth)
        case .keys:
            prompt("Allow the keyboard shortcut", ["This lets the shortcut work in any app."])
        case .voice, .apple:
            spokenText("Choose transcription", .title, 400, 116.5)
            let subtitle = stage == .voice
                ? "Allow Speech Recognition for an offline backup if Wispr stops."
                : "Allow Speech Recognition to transcribe on this Mac."
            spokenText(subtitle, .body, 400, 157.3)
            Canvas.row(
                Layout.wispr, icon: "voice0", name: "Wispr Flow",
                detail: hasChoice ? ["Uses your Wispr account."] : ["Not installed"],
                selected: stage == .voice, available: hasChoice, radio: true)
            Canvas.row(
                Layout.apple, icon: "voice1", name: "Apple Speech",
                detail: ["Works offline on this Mac."],
                selected: stage == .apple, radio: true)
            if hasChoice { targets.append((.voice(true), Layout.wispr)) }
            targets.append((.voice(false), Layout.apple))
            button("Continue", 362.6)
        case .agents:
            spokenText("Connect your agents", .title, 400, 72.3)
            Canvas.agentExplanation()
            targets.append((.skill, Layout.skill))
            for (i, name) in Layout.agents.enumerated() {
                let r = Layout.agent(i)
                let found = flow.available.contains(i)
                let status: String
                if failedAgents[i] != nil {
                    status = "Retry or uncheck"
                } else if found {
                    status = "Found"
                } else {
                    status = agentScanComplete ? "Not installed" : "Checking…"
                }
                Canvas.row(
                    r, icon: "agents\(i)", name: name, detail: [status],
                    selected: flow.selected.contains(i), available: found)
                if found { targets.append((.agent(i), r)) }
            }
            if !agentScanComplete {
                spokenText("Checking installed agents…", Layout.label, 400, 429)
                return
            }
            let n = flow.selected.count
            button(
                n == 0 ? "Continue" : "Connect \(n) agent" + (n == 1 ? "" : "s"), 406.7,
                width: 181.8)
        case .tryHold, .trySay: tryLesson()
        case .drawAsk, .drawHeld: drawLesson()
        case .tryReplay, .drawReplay: review()
        case .bridge:
            Canvas.image("agents\(flow.agent)", CGRect(x: 375, y: 93, width: 50, height: 50))
            prompt(
                "Try it with " + agentName,
                ["Point to Subscribe and ask for a bigger button.",
                 "This is a practice chat. Nothing will be sent to " + agentName + "."],
                "Start practice", 172)
        case .handsHold, .handsHeld, .handsLocked, .handsStop, .handsStopped: hands()
        case .login:
            Canvas.icon("power", CGRect(x: 380, y: 113, width: 40, height: 40), .white)
            spokenText("Open at login?", .title, 400, 201.3)
            spokenText("Then the shortcut is ready whenever your Mac starts.", .body, 400, 242.1)
            button("Open at login", 277.8, width: 150.2, x: 332)
            button("Not now", 277.8, x: 479.8, action: .skip)
        case .ready:
            Canvas.icon("checkmark.circle", CGRect(x: 380, y: 51, width: 40, height: 40), Paint.success)
            spokenText("You’re set.", Layout.end, 400, 122.5)
            Canvas.chord(317.6, 184.6, Layout.recallKey)
            let cue = autoPaste ? "Hold to record. Let go to finish." : "Hold to record. Let go to copy."
            spokenText(cue, Layout.recall, 400, 302.4)
            button("Done", 336.8)
        default: practice()
        }
    }
    func prompt(
        _ title: String, _ lines: [String], _ label: String? = "Open System Settings",
        _ width: CGFloat = Layout.permissionWidth
    ) {
        if let permission = stage.permission {
            let icon = allowed.contains(permission) ? "checkmark.circle" : permission.symbol
            let image = Coast.symbol(icon, color: allowed.contains(permission) ? Paint.success : .white)
            let scale = 40 / max(image.size.width, image.size.height)
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: CGRect(x: 400 - size.width / 2, y: 133 - size.height / 2,
                                  width: size.width, height: size.height), from: .zero, operation: .sourceOver,
                       fraction: 1, respectFlipped: true, hints: nil)
        }
        let offset = lines.count == 2 ? 12.25 : 0
        spokenText(title, .title, 400, 201.3 - offset)
        for (i, line) in lines.enumerated() {
            spokenText(line, .body, 400, 242.1 - offset + 24.5 * CGFloat(i))
        }
        if let label { button(label, 277.8 + offset, width: width) }
    }
}
