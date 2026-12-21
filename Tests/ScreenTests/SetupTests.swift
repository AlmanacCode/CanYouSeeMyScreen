import Coast
import Foundation
import Testing

@testable import App

@Test func everyStageHasOneStep() {
  #expect(Stage.steps.flatMap { $0 } == Stage.allCases)
}
@Test func recordingMustPublishBeforeReview() {
  var flow = SetupFlow()
  flow.stage = .tryHold
  flow.shortcut(.down, at: 1)
  flow.shortcut(.up, at: 1.2)
  #expect(flow.stage == .tryHold)
  flow.shortcut(.down, at: 2)
  flow.tick(4)
  #expect(flow.stage == .tryStop)
  flow.shortcut(.up, at: 5)
  #expect(flow.stage == .tryStop)
  flow.stage = flow.published() ?? flow.stage
  #expect(flow.stage == .tryReplay)
}
@Test func drawingNeedsMovementAndRelease() {
  var flow = SetupFlow()
  flow.stage = .drawAsk
  flow.shortcut(.down, at: 0)
  flow.tick(15)
  #expect(flow.stage == .drawHeld)
  for x in [0.6, 0.55, 0.45] { flow.point(.init(x: x, y: 0.4), at: 16) }
  #expect(flow.stage == .drawStop)
  flow.shortcut(.up, at: 17)
  flow.stage = flow.published() ?? flow.stage
  #expect(flow.stage == .drawReplay)
}
@Test func circleInEitherDirectionThenSpeak() {
  for sign in [-1.0, 1.0] {
    var flow = SetupFlow()
    flow.stage = .juniperHold
    flow.shortcut(.down, at: 1)
    for i in 0..<24 {
      let a = sign * Double(i) * Double.pi / 12
      flow.point(.init(x: 0.5 + cos(a) * 0.45, y: 0.5 + sin(a) * 0.417), at: 2)
    }
    #expect(flow.stage == .juniperCircled)
    flow.tick(3.5)
    #expect(flow.stage == .juniperStop)
    flow.shortcut(.up, at: 4)
    flow.stage = flow.published() ?? flow.stage
    #expect(flow.stage == .copied)
    flow.next()
    #expect(flow.stage == .pasted)
    flow.next()
    #expect(flow.stage == .done)
  }
}
@Test func lockBeforeRelease() {
  var flow = SetupFlow()
  flow.stage = .handsHold
  flow.shortcut(.down, at: 0)
  flow.shortcut(.up, at: 1)
  #expect(flow.stage == .handsHold)
  flow.shortcut(.down, at: 2)
  flow.shortcut(.lock, at: 3)
  #expect(flow.stage == .handsLocked)
  flow.shortcut(.up, at: 4)
  flow.stage = flow.published() ?? flow.stage
  #expect(flow.stage == .handsStopped)
}

@Test func explicitAgentWinsUntilUnchecked() {
  var flow = SetupFlow()
  flow.available = [0, 1, 2]
  flow.selected = [0, 1, 2]
  flow.choose(2)
  flow.choose(2)
  flow.choose(1)
  flow.choose(1)
  #expect(flow.agent == 2)
  flow.choose(2)
  #expect(flow.agent == 1)
  flow.choose(1)
  #expect(flow.agent == 0)
}

@Test func earlyReleaseCannotEnterPracticeChat() {
  var flow = SetupFlow()
  flow.stage = .juniperHold
  flow.shortcut(.down, at: 0)
  flow.point(CGPoint(x: 0.95, y: 0.5), at: 1)
  flow.shortcut(.up, at: 2)
  #expect(flow.published() == nil)
  #expect(flow.stage == .juniperHold)
}

@Test func staticSkyIgnoresClockTicks() {
    #expect(SkyFrame("handsHold", clock: 1) == SkyFrame("handsHold", clock: 2))
    #expect(SkyFrame("welcome", clock: 1) != SkyFrame("welcome", clock: 2))
    #expect(SkyFrame("ready", clock: 1) != SkyFrame("ready", clock: 2))
}
