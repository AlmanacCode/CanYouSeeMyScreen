import AVFoundation
import Foundation
import Speech

// Feeds a WAV to SFSpeechRecognizer (on-device only) in 100 ms buffers, paced at
// real time like a live microphone, then calls endAudio() and measures how long
// the final result takes. Prints partials, words with times, and the delay.
//
// usage: SpeechSpike [--fast] [--context word,word] file.wav ...
//   --fast      feed as fast as possible (batch) instead of real time

struct Options {
    var realtime = true
    var context: [String] = []
    var files: [String] = []
}

func parse() -> Options {
    var o = Options()
    var it = CommandLine.arguments.dropFirst().makeIterator()
    while let a = it.next() {
        switch a {
        case "--fast": o.realtime = false
        case "--context": o.context = (it.next() ?? "").split(separator: ",").map(String.init)
        default: o.files.append(a)
        }
    }
    return o
}

func ms(_ d: ContinuousClock.Duration) -> String {
    String(format: "%.0f", Double(d.components.attoseconds) / 1e15 + Double(d.components.seconds) * 1000)
}

func authorize() async -> SFSpeechRecognizerAuthorizationStatus {
    let s = SFSpeechRecognizer.authorizationStatus()
    if s != .notDetermined { return s }
    return await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
}

/// Mutable state shared between the feeder and the recognition callback.
final class Run: @unchecked Sendable {
    let lock = NSLock()
    var partials: [(ContinuousClock.Instant, String)] = []
    var final: SFSpeechRecognitionResult?
    var error: Error?
    var finalAt: ContinuousClock.Instant?
}

func transcribe(_ path: String, _ opt: Options, _ recognizer: SFSpeechRecognizer) async throws {
    let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
    let format = file.processingFormat
    let audioSeconds = Double(file.length) / format.sampleRate
    let request = SFSpeechAudioBufferRecognitionRequest()
    request.requiresOnDeviceRecognition = true
    request.shouldReportPartialResults = true
    request.addsPunctuation = true
    request.taskHint = .dictation
    request.contextualStrings = opt.context

    let run = Run()
    let clock = ContinuousClock()
    let start = clock.now
    let done = AsyncStream<Void>.makeStream()
    let task = recognizer.recognitionTask(with: request) { result, error in
        let now = ContinuousClock.now
        run.lock.lock(); defer { run.lock.unlock() }
        if let result {
            run.partials.append((now, result.bestTranscription.formattedString))
            if result.isFinal { run.final = result; run.finalAt = now; done.continuation.finish() }
        }
        if let error { run.error = error; run.finalAt = run.finalAt ?? now; done.continuation.finish() }
    }

    let chunk = AVAudioFrameCount(format.sampleRate / 10)   // 100 ms
    var fed = 0.0
    while file.framePosition < file.length {
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { break }
        try file.read(into: buf, frameCount: chunk)
        request.append(buf)
        fed += Double(buf.frameLength) / format.sampleRate
        if opt.realtime { try await clock.sleep(until: start.advanced(by: .milliseconds(Int(fed * 1000)))) }
    }
    let endOfAudio = clock.now
    let partialAtEnd = run.lock.withLock { run.partials.last?.1 ?? "" }
    request.endAudio()
    for await _ in done.stream {}
    _ = task

    run.lock.withLock { report(path, opt, run, start, endOfAudio, partialAtEnd, audioSeconds) }
}

func report(_ path: String, _ opt: Options, _ run: Run, _ start: ContinuousClock.Instant,
            _ endOfAudio: ContinuousClock.Instant, _ partialAtEnd: String, _ audioSeconds: Double) {
    print("== \(URL(fileURLWithPath: path).lastPathComponent)  audio \(String(format: "%.2f", audioSeconds)) s  mode \(opt.realtime ? "real time" : "fast")")
    if let first = run.partials.first { print("first partial after \(ms(first.0 - start)) ms") }
    print("partials: \(run.partials.count)")
    // Detect resets: a partial much shorter than the one before it.
    var resets: [String] = []
    for i in run.partials.indices.dropFirst() where run.partials[i].1.count + 20 < run.partials[i - 1].1.count {
        resets.append(String(format: "%.1fs", Double((run.partials[i].0 - start).components.seconds)))
    }
    print("text resets: \(resets.count) \(resets.prefix(8))")
    print("partial at end of audio: \(partialAtEnd)")
    if let e = run.error, run.final == nil { print("ERROR \(e)"); return }
    guard let final = run.final, let finalAt = run.finalAt else { print("no final"); return }
    print("FINAL: \(final.bestTranscription.formattedString)")
    print("delay end-of-audio -> final: \(ms(finalAt - endOfAudio)) ms   (total wall \(ms(finalAt - start)) ms)")
    print("words (start-end s, confidence):")
    for s in final.bestTranscription.segments {
        print(String(format: "  %6.2f-%6.2f  %.2f  %@", s.timestamp, s.timestamp + s.duration, s.confidence, s.substring))
    }
}

let opt = parse()
let status = await authorize()
print("speech authorization: \(status.rawValue) (0 notDetermined, 1 denied, 2 restricted, 3 authorized)")
guard status == .authorized else { exit(2) }
guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")) else { print("no recognizer"); exit(1) }
print("supportsOnDeviceRecognition: \(recognizer.supportsOnDeviceRecognition)")
for f in opt.files {
    do { try await transcribe(f, opt, recognizer) } catch { print("ERROR \(f): \(error)") }
}
exit(0)
