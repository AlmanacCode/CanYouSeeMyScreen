import Foundation
import Shortcut

enum Stage: String, CaseIterable {
    case welcome, mic, refused, screen, reopen, direct, keys, voice, apple, agents
    case tryHold, trySay, tryStop, tryReplay
    case drawAsk, drawHeld, drawTracing, drawStop, drawReplay
    case bridge, juniperHold, juniperHeld, juniperCircle, juniperCircled, juniperStop, copied,
        pasted,
        done
    case handsHold, handsHeld, handsLocked, handsStop, handsStopped, login, ready
    static let steps: [[Self]] = [
        [.welcome], [.mic, .refused], [.screen, .reopen], [.direct], [.keys], [.voice, .apple],
        [.agents],
        [.tryHold, .trySay, .tryStop, .tryReplay],
        [.drawAsk, .drawHeld, .drawTracing, .drawStop, .drawReplay],
        [
            .bridge, .juniperHold, .juniperHeld, .juniperCircle, .juniperCircled, .juniperStop,
            .copied,
            .pasted, .done,
        ],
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
    var chat: Bool { [Self.copied, .pasted, .done].contains(self) }
    var waiting: Bool { [Self.tryHold, .drawAsk, .juniperHold, .handsHold].contains(self) }
}

struct SetupFlow {
    var stage: Stage = .welcome
    var available = Set<Int>()
    var selected = [Int]()
    var explicit = [Int]()
    var agent: Int { explicit.first ?? selected.first ?? 0 }
    var ink = [[CGPoint]]()
    var sectors = Set<Int>()
    private var previous: Int?
    private var low = 1.0, high = 0.0, samples = 0
    private var held = 0.0, spoken = 0.0
    var awaiting: Stage?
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
            .tryReplay,
            .drawReplay, .done, .handsStopped, .login:
            stage = Stage.steps[stage.index + 1][0]
        case .bridge: stage = .juniperHold
        case .copied: stage = .pasted
        case .pasted: stage = .done
        default: break
        }
    }
    mutating func tick(_ now: Double) {
        switch stage {
        case .trySay where now - held >= 1.68: stage = .tryStop
        case .juniperCircled where now - spoken >= 1.4: stage = .juniperStop
        case .drawTracing
        where samples >= 3 && (high - low >= 0.56 || (now - held >= 3 && high - low >= 0.12)):
            stage = .drawStop
        default: break
        }
    }
    mutating func point(_ p: CGPoint, at now: Double) {
        if [.drawHeld, .drawTracing, .drawStop].contains(stage) {
            guard (0...1).contains(p.x), (0...1).contains(p.y) else {
                if ink.last?.isEmpty == false { ink.append([]) }
                return
            }
            if ink.isEmpty { ink.append([]) }
            ink[ink.count - 1].append(p)
            samples += 1
            low = min(low, p.x)
            high = max(high, p.x)
            if stage != .drawStop {
                stage = .drawTracing
                tick(now)
            }
        } else if stage == .juniperHeld || stage == .juniperCircle {
            let x = (p.x - 0.5) / 0.45
            let y = (p.y - 0.5) / 0.417
            guard (0.4...2.3).contains(hypot(x, y)) else {
                previous = nil
                return
            }
            let i = Int((atan2(y, x) / (2 * .pi) + 1) * 24) % 24
            if let previous {
                let delta = (i - previous + 36) % 24 - 12
                if abs(delta) <= 4 {
                    for j in stride(from: previous, to: previous + delta, by: delta > 0 ? 1 : -1) {
                        sectors.insert((j + 24) % 24)
                    }
                }
            }
            previous = i
            sectors.insert(i)
            stage = .juniperCircle
            if sectors.count >= 21 {
                stage = .juniperCircled
                spoken = now
            }
        }
    }
    mutating func shortcut(_ event: ShortcutEvent, at now: Double) {
        guard awaiting == nil else { return }
        switch event {
        case .down where stage.waiting:
            held = now
            ink = []
            previous = nil
            sectors = []
            samples = 0
            low = 1
            high = 0
            stage = Stage.steps[stage.index][stage == .juniperHold ? 2 : 1]
        case .lock where stage == .handsHeld: stage = .handsLocked
        case .cancel: resetLesson()
        case .up:
            tick(now)
            switch stage {
            case .trySay, .tryStop:
                if now - held >= 0.45 { awaiting = .tryReplay } else { resetLesson() }
            case .drawStop: awaiting = .drawReplay
            case .juniperStop: awaiting = .copied
            case .handsLocked, .handsStop: awaiting = .handsStopped
            default: resetLesson()
            }
        default: break
        }
    }
    mutating func resetLesson() {
        awaiting = nil
        if stage.lesson {
            stage = stage.index == Stage.bridge.index ? .juniperHold : Stage.steps[stage.index][0]
        }
    }
    mutating func published() -> Stage? {
        defer { awaiting = nil }
        return awaiting
    }
}
