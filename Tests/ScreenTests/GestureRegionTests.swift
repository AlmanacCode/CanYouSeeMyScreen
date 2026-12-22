import Foundation
import Testing
@testable import Recording

struct GestureRegionTests {
    private let size = CGSize(width: 1280, height: 720)

    private func sample(_ i: Int, _ x: Double, _ y: Double) -> Point {
        Point(time: Double(i) / 30, display: 1, x: x, y: y, width: 1000, height: 1000)
    }

    @Test func loopExcludesTravelAndMapsLetterboxing() throws {
        var points = [sample(0, 10, 10)]
        for i in 0...36 {
            let angle = Double(i) * .pi / 18
            points.append(sample(i + 1, 500 + 200 * cos(angle), 500 + 100 * sin(angle)))
        }
        points.append(sample(38, 990, 990))
        let loop = try #require(Stroke(points: points).region(in: size))
        #expect(loop.box == CGRect(x: 496, y: 288, width: 288, height: 144))
        #expect(loop.start == points[1].time)
        #expect(loop.end == points[37].time)
        // The same loop with a small gap still points at the same place.
        let open = try #require(Stroke(points: Array(points[1...34])).region(in: size))
        #expect(abs(open.box.midX - 640) < 12)
    }

    @Test func pointerLoopsRequireContinuousMovementAndDoNotDuplicateInk() {
        var events = Events(pointer: [], clicks: [], strokes: [])
        for i in 0...36 {
            let angle = Double(i) * .pi / 18
            events.pointer.append(sample(i, 500 + 200 * cos(angle), 500 + 100 * sin(angle)))
        }
        #expect(events.regions(in: size, duration: 3).count == 1)
        events.strokes = [Stroke(points: events.pointer)]
        #expect(events.regions(in: size, duration: 3).count == 1)
        events.strokes = []
        for i in 18...36 { events.pointer[i].display = 2 }
        #expect(events.regions(in: size, duration: 3).isEmpty)
        for i in 18...36 {
            events.pointer[i].display = 1
            events.pointer[i].time += 0.5
        }
        #expect(events.regions(in: size, duration: 3).isEmpty)
    }

    @Test func retracingAnUnderlineDoesNotEncloseARegion() {
        let points = (0...40).map { i in
            sample(i, Double(abs(i - 20)) * 40, 600 + Double(abs(i - 20)) * 3)
        }
        #expect(Stroke(points: points).region(in: size) == nil)
    }
}
