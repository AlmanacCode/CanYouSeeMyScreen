import Foundation
import Testing
@testable import Recording

private func sample(_ time: Double, x: Double = 100) -> Point {
    Point(time: time, display: 1, x: x, y: 80, width: 800, height: 600)
}

@Test func busyOpeningLeavesRoomForLaterEvidence() {
    var strokes = (0..<15).map { Stroke(points: [sample(Double($0) / 2)]) }
    strokes.append(Stroke(points: [sample(72), sample(73, x: 400), sample(74)]))
    strokes.append(Stroke(points: [sample(75)]))
    let take = Recording(
        manifest: Manifest(date: Date(), duration: 120, width: 800, height: 600),
        transcript: Transcript(text: "Compare this.", words: [
            Word(text: "Compare", start: 71, end: 72), Word(text: "this.", start: 72, end: 73)
        ]),
        events: Events(pointer: [sample(0)], clicks: [], strokes: strokes))
    let frames = Brief(take).select([])
    #expect(frames.map { Int($0.time / 10) } == Array(0..<12))
    #expect(frames.contains { $0.point?.time == 74 })
}

@Test func sparseTakeKeepsTheFlashClickResultAndSpokenReference() {
    let take = Recording(
        manifest: Manifest(date: Date(), duration: 24, width: 800, height: 600),
        transcript: Transcript(text: "Look here please. Compare both.", words: [
            Word(text: "Look", start: 13, end: 14), Word(text: "here", start: 14, end: 15),
            Word(text: "please.", start: 15, end: 16), Word(text: "Compare", start: 19, end: 20),
            Word(text: "both.", start: 20, end: 21)
        ]),
        events: Events(pointer: [sample(0)], clicks: [Click(point: sample(7), button: 0, down: true)], strokes: []))
    let frames = Brief(take).select([Change(time: 2, score: 500, reverted: 2.2), Change(time: 7.4, score: 500)])
    #expect(frames.contains { (2..<2.2).contains($0.time) })
    #expect(frames.contains { $0.point?.time == 7 && $0.time >= 7.4 })
    #expect(frames.contains { (14..<15).contains($0.time) })
    #expect(frames.contains { (19..<20).contains($0.time) && $0.action != "pointed" })
}
