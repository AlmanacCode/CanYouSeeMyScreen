import CoreGraphics
import Foundation
import Recording
import Shortcut

enum Stage: String, CaseIterable {
    case welcome, mic, refused, screen, reopen, direct, keys, voice, apple, agents
    case tryHold, trySay, tryReplay
    case drawAsk, drawHeld, drawReplay
    case bridge, juniperHold, juniperHeld, receiving, manual, pasted, done
    case handsHold, handsHeld, handsLocked, handsStop, handsStopped, login, ready
    static let steps: [[Self]] = [
        [.welcome], [.mic, .refused], [.screen, .reopen], [.direct], [.keys], [.voice, .apple],
        [.agents],
        [.tryHold, .trySay, .tryReplay],
        [.drawAsk, .drawHeld, .drawReplay],
        [.bridge, .juniperHold, .juniperHeld, .receiving, .manual, .pasted, .done],
        [.handsHold, .handsHeld, .handsLocked, .handsStop, .handsStopped], [.login], [.ready],
    ]
    var index: Int { Self.steps.firstIndex { $0.contains(self) }! }
    var sky: String {
        switch self {
        case .direct: return "screen"
        case .tryReplay: return rawValue
        case .drawReplay: return Stage.juniperHold.rawValue
        case _ where practice: return Stage.juniperHold.rawValue
        default: return Self.steps[index][0].rawValue
        }
    }
    var lesson: Bool { (Stage.tryHold.index...Stage.handsHold.index).contains(index) }
    var replay: Bool { self == .tryReplay || self == .drawReplay }
    var practice: Bool { index == Stage.bridge.index && self != .bridge }
    var chat: Bool { [Self.receiving, .manual, .pasted, .done].contains(self) }
    var acceptsPaste: Bool { self == .juniperHeld || (chat && self != .done) }
    var forwardLabel: String { "Next" }
    var waiting: Bool { [Self.tryHold, .drawAsk, .juniperHold, .handsHold].contains(self) }
}

struct SetupFlow {
    var stage: Stage = .welcome {
        didSet {
            guard stage != oldValue else { return }
            furthest = max(furthest, oldValue.index, stage.index)
            confirming = false
            sampled = false
        }
    }
    private(set) var furthest = 0
    var revisiting: Bool { stage.index < furthest }
    var confirming = false
    /// A frame arrived. Only the person can confirm they finished the macOS prompt.
    var sampled = false
    var available = Set<Int>()
    var selected = [Int]()
    var explicit = [Int]()
    var agent: Int { explicit.first ?? selected.first ?? 0 }
    var keys: CGEventFlags = []
    var ink = [CGPoint]()
    var awaiting: Stage?
    var draft = ""
    var preview = ""
    var transcript = ""
    var locked = false

    mutating func choose(_ i: Int) {
        guard available.contains(i) else { return }
        if selected.contains(i) {
            selected.removeAll { $0 == i }
            explicit.removeAll { $0 == i }
        } else {
            selected.append(i)
            explicit.append(i)
        }
    }
    mutating func next() {
        switch stage {
        case .welcome, .mic, .refused, .screen, .reopen, .direct, .keys, .voice, .apple, .agents,
            .tryReplay, .drawReplay, .done, .handsStopped, .login:
            stage = Stage.steps[stage.index + 1][0]
        case .bridge: stage = .juniperHold
        case .pasted: stage = .done
        default: break
        }
    }
    mutating func updateKeys(_ flags: CGEventFlags) -> Bool {
        let previous = keys
        keys = flags.intersection([.maskSecondaryFn, .maskControl])
        return previous != keys
    }

    mutating func point(_ point: CGPoint) {
        guard !locked, awaiting == nil, stage == .drawHeld || stage == .juniperHeld else { return }
        ink.append(point)
    }

    mutating func shortcut(_ event: ShortcutEvent) {
        guard awaiting == nil else { return }
        switch event {
        case .warm: keys.insert(.maskSecondaryFn)
        case .down where stage.waiting:
            keys = [.maskControl, .maskSecondaryFn]
            ink = []
            draft = ""
            preview = ""
            locked = false
            switch stage {
            case .tryHold: stage = .trySay
            case .drawAsk: stage = .drawHeld
            case .juniperHold: stage = .juniperHeld
            case .handsHold: stage = .handsHeld
            default: break
            }
        case .lock:
            locked = true
            if stage == .handsHeld { stage = .handsLocked }
        case .up:
            keys = []
            locked = false
            switch stage {
            case .trySay: awaiting = .tryReplay
            case .drawHeld: awaiting = .drawReplay
            case .juniperHeld:
                stage = .receiving
                awaiting = .receiving
            case .handsHeld: awaiting = .handsHold
            case .handsLocked, .handsStop: awaiting = .handsStopped
            default: break
            }
        default: break
        }
    }

    mutating func resetLesson() {
        awaiting = nil
        locked = false
        keys = []
        stage = stage.checkpoint
    }

    mutating func result(_ report: TakeReport) -> (next: Stage, notice: String?) {
        defer { awaiting = nil }
        switch report {
        case .saved(let take):
            // Stopping from the notch can publish without a shortcut release.
            if awaiting == nil { shortcut(.up) }
            transcript = take.text
            if awaiting == .handsHold {
                resetLesson()
                return (stage, "Keep holding both keys and tap space before letting go.")
            }
            guard awaiting == .receiving else { return (awaiting ?? stage, nil) }
            preview = RecordingPaste.message(text: take.text, folder: take.folder)
            if draft == preview { return (.pasted, nil) }
            draft = ""
            guard take.copied else {
                resetLesson()
                return (stage, "Recording saved. Couldn’t copy it. Try again.")
            }
            return (take.pasted ? .receiving : .manual, nil)
        case .failed(let sentence):
            resetLesson()
            return (stage, sentence)
        case .tooShort:
            resetLesson()
            return (stage, Self.retry)
        case .cancelled:
            resetLesson()
            return (stage, "Recording cancelled.")
        }
    }

    var needsManualPaste: Bool {
        stage == .receiving && awaiting == nil
    }

    static let retry = "Hold both keys a little longer."

    @discardableResult
    mutating func paste(_ text: String) -> String? {
        guard stage.acceptsPaste, stage != .pasted else { return nil }
        // The editor can receive the words and folder before we know the saved payload.
        if awaiting != nil || stage == .juniperHeld {
            draft += text
            return nil
        }
        guard !preview.isEmpty, text == preview else {
            return "Paste this recording with its folder path, or go back and try again."
        }
        draft = text
        stage = .pasted
        return nil
    }
}
