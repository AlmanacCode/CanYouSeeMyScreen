import AVFoundation
import Recording
import Testing
@testable import App

private func sampleRecording(_ transcript: Transcript) -> Recording {
    Recording(manifest: Manifest(date: .now, duration: 2, width: 640, height: 360),
              transcript: transcript, events: Events(pointer: [], clicks: [], strokes: []))
}

@Test func sharedVideoPreservesOriginalAndRendersOnlyDuringSpeech() async throws {
    let shelf = VideoTestShelf()
    defer { shelf.remove() }
    let folder = try await shelf.add(sampleRecording(Transcript(text: "Hello there!", words: [
        Word(text: "hello", start: 0.8, end: 1.1), Word(text: "there", start: 1.1, end: 1.5),
    ])), tone: 0.2)
    let original = folder.appending(path: RecordingFile.movie.rawValue)
    let before = try Data(contentsOf: original)
    let plain = try await SharedVideo.prepare(folder: folder, subtitles: false)
    #expect(plain == original)
    let cues = try SharedVideo.cues(folder: folder)
    let cue = try #require(cues.first)
    #expect(abs(cue.start - 0.48) < 0.001)
    #expect(cue.text == "Hello there!")
    #expect(cue.spokenLength(at: 0.7) == 0)
    #expect(cue.spokenLength(at: 0.8) == 6)
    #expect(cues.first?.spokenLength(at: 1.0) == 6)
    #expect(cues.first?.spokenLength(at: 1.1) == 12)
    let output = try await SharedVideo.prepare(folder: folder, subtitles: true)
    #expect(output != original)
    let reused = try await SharedVideo.prepare(folder: folder, subtitles: true)
    #expect(reused == output)
    #expect(try Data(contentsOf: original) == before)

    let asset = AVURLAsset(url: output)
    let audio = try await asset.loadTracks(withMediaType: .audio)
    #expect(audio.count == 1)
    let generator = AVAssetImageGenerator(asset: asset)
    generator.requestedTimeToleranceBefore = .zero
    generator.requestedTimeToleranceAfter = .zero
    // The fixture is uniform gray. Only the burned words should have bright pixels.
    func peak(_ time: Double) async throws -> UInt8 {
        let (image, _) = try await generator.image(at: CMTime(seconds: time, preferredTimescale: 600))
        let strip = try #require(image.cropping(to: CGRect(x: 0, y: 270, width: 640, height: 90)))
        var luma = [UInt8](repeating: 0, count: 640 * 90)
        return try luma.withUnsafeMutableBytes { buffer in
            let ctx = try #require(CGContext(data: buffer.baseAddress, width: 640, height: 90, bitsPerComponent: 8,
                                             bytesPerRow: 640, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
            ctx.draw(strip, in: CGRect(x: 0, y: 0, width: 640, height: 90))
            return buffer.max() ?? 0
        }
    }
    let beforeSpeech = try await peak(0.3)
    let lead = try await peak(0.6)
    #expect(lead > beforeSpeech && lead < 235)
    #expect(try await peak(1.2) > 235)
    #expect(try await peak(1.9) < 235)
}

@Test func sharedVideoHandlesMissingWordTimesAndSilence() async throws {
    let shelf = VideoTestShelf()
    defer { shelf.remove() }
    let folder = try await shelf.add(sampleRecording(Transcript(text: "One. Two.", words: [])))
    #expect(try SharedVideo.cues(folder: folder) == [
        .init(start: 0, end: 1, text: "One."), .init(start: 1, end: 2, text: "Two."),
    ])
    let silent = try await shelf.add(sampleRecording(Transcript(text: "", words: [])))
    let output = try await SharedVideo.prepare(folder: silent, subtitles: true)
    #expect(output == silent.appending(path: RecordingFile.movie.rawValue))
}
