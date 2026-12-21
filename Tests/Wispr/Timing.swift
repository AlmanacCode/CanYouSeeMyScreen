import AVFoundation
import Recording

/// Apple synthesis boundaries are an independent interpolation test. The
/// recognition benchmark retains full segment times for only one clip.
@MainActor func timing() async throws {
    let root = URL(fileURLWithPath: "spikes/foundations/speech/audio", isDirectory: true)
    let lines = try String(contentsOf: root.appending(path: "reference.tsv"), encoding: .utf8)
    let clips = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        .filter { $0.pathExtension == "wav" }.sorted { $0.path < $1.path }
    let voices = AVSpeechSynthesisVoice.speechVoices()
    for (index, clip) in clips.enumerated() {
        let parts = clip.deletingPathExtension().lastPathComponent.split(separator: "-")
        guard let voice = voices.first(where: { $0.name.lowercased() == parts[0] && $0.identifier.contains(".compact.") }),
              let line = lines.split(separator: "\n").first(where: { $0.hasPrefix(parts[1] + "\t") })
        else { continue }
        let utterance = AVSpeechUtterance(string: String(line.split(separator: "\t")[1]))
        utterance.voice = voice
        let synth = AVSpeechSynthesizer()
        let (stream, feed) = AsyncStream.makeStream(of: Int64.self)
        synth.write(utterance, toBufferCallback: { @Sendable buffer in
            guard let pcm = buffer as? AVAudioPCMBuffer else { return }
            if pcm.frameLength == 0 { feed.finish(); return }
            let format = pcm.format
            feed.yield(-Int64(format.sampleRate) * Int64(format.streamDescription.pointee.mBytesPerFrame))
        }, toMarkerCallback: { @Sendable markers in
            for marker in markers where marker.mark == .word { feed.yield(Int64(marker.byteSampleOffset)) }
        })
        var rate: Int64 = 0
        var offsets = [Int64]()
        for await value in stream {
            if value < 0 { rate = -value } else { offsets.append(value) }
        }
        withExtendedLifetime(synth) {}
        let audio = try AVAudioFile(forReading: clip)
        let duration = Double(audio.length) / audio.processingFormat.sampleRate
        let starts = offsets.map { Double($0) / Double(rate) }
        guard starts.count > 2, rate > 0 else { print("missing markers"); continue }
        // Hide adjacent anchors. Score the interior split, never the known boundaries.
        let source = starts.indices.map { Word(text: "w\($0)", start: starts[$0],
            end: $0+1 < starts.count ? starts[$0+1] : duration) }
        var errors = [Double]()
        for i in 1..<(source.count-2) {
            var target = source.map(\.text)
            target[i] = "unknown"
            target[i+1] = "hidden"
            let result = Dictation.align(target.joined(separator: " "), to: source, duration: duration)
            errors.append(abs(result[i+1].start - source[i+1].start))
        }
        print(index+1, source.count, duration, starts.last!, errors.count, errors.reduce(0,+), errors.max()!)
    }
}
