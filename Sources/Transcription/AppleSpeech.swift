import Speech

public actor AppleSpeech: TranscriptionEngine {
    public nonisolated let id = "apple-local"
    private var recognizer: SFSpeechRecognizer?
    private var preparedLocale: Locale?
    private var vocabulary = [String]()
    public init() {}

    public func availability(locale: Locale) -> TranscriptionAvailability {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else { return .needsPermission }
        guard SFSpeechRecognizer(locale: locale)?.supportsOnDeviceRecognition == true else {
            return .unsupported(reason: "On-device dictation is unavailable for this language.")
        }
        return .ready
    }

    public func prepare(locale: Locale, vocabulary: [String]) throws {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else { throw TranscriptionError.permissionDenied }
        if preparedLocale == locale, recognizer != nil {
            self.vocabulary = vocabulary
            return
        }
        guard let engine = SFSpeechRecognizer(locale: locale), engine.supportsOnDeviceRecognition else {
            throw TranscriptionError.modelUnavailable
        }
        self.vocabulary = vocabulary
        preparedLocale = locale
        recognizer = engine
    }

    public func start() throws -> any TranscriptionSession {
        guard let recognizer else { throw TranscriptionError.modelUnavailable }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        request.contextualStrings = vocabulary
        let session = Dictation(request: request, locale: recognizer.locale.identifier)
        session.task = recognizer.recognitionTask(with: request, resultHandler: handler(session))
        return LiveSession(session: session)
    }
}

// Speech delivers callbacks in order. Convert framework results before crossing isolation.
private func handler(_ session: Dictation) -> @Sendable (SFSpeechRecognitionResult?, Error?) -> Void {
    { result, error in
        let words = result?.bestTranscription.segments.map {
            TranscriptWord(text: $0.substring, start: $0.timestamp, end: $0.timestamp + $0.duration,
                           confidence: $0.confidence)
        } ?? []
        session.receive(words, final: result?.isFinal == true || error != nil,
                        failure: error.map { String(($0 as NSError).code) })
    }
}

/// Speech owns the callbacks. The session owns append/endAudio. The lock protects
/// the timeline shared between them. No call into Speech runs under the lock.
private final class Dictation: @unchecked Sendable {
    let request: SFSpeechAudioBufferRecognitionRequest
    var task: SFSpeechRecognitionTask?
    let locale: String
    let changes = AsyncStream.makeStream(of: TranscriptUpdate.self, bufferingPolicy: .bufferingNewest(1))
    let finished = AsyncStream.makeStream(of: Void.self)
    private let lock = NSLock()
    private var finalized = false
    private var failure: String?
    private var offset: Double?
    private var words = [TranscriptWord]()
    init(request: SFSpeechAudioBufferRecognitionRequest, locale: String) {
        self.request = request
        self.locale = locale
    }

    func append(_ chunk: AudioChunk) {
        guard !chunk.samples.isEmpty,
              let format = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: UInt32(chunk.samples.count)),
              let channel = buffer.floatChannelData?.pointee else {
            lock.withLock { failure = "audioBuffer" }
            return
        }
        lock.withLock { if offset == nil { offset = chunk.startTime } }
        buffer.frameLength = buffer.frameCapacity
        channel.update(from: chunk.samples, count: chunk.samples.count)
        request.append(buffer)
    }

    func receive(_ incoming: [TranscriptWord], final: Bool, failure: String?) {
        lock.withLock {
            finalized = final && failure == nil
            self.failure = failure ?? self.failure
            if let first = incoming.first {
                let base = offset ?? 0
                // Apple revises an untimed partial with real timestamps.
                // Only timed words can precede the first incoming segment.
                let prefix = words.prefix { $0.end > $0.start && $0.end <= first.start + base }
                let adjusted = incoming.map {
                    TranscriptWord(text: $0.text, start: $0.start + base, end: $0.end + base, confidence: $0.confidence)
                }
                words = Array(prefix) + adjusted
                changes.continuation.yield(.init(settled: final ? words : Array(prefix),
                                                tentative: final ? [] : adjusted))
            }
            if final { complete() }
        }
    }

    func complete() {
        finished.continuation.finish()
        changes.continuation.finish()
    }

    func result() throws -> Transcript {
        try lock.withLock {
            if let failure, words.isEmpty { throw TranscriptionError.engineFailed(code: failure) }
            var result = Transcript(text: words.map(\.text).joined(separator: " "), words: words,
                       engine: "apple-local", locale: locale)
            if !finalized || failure != nil { result.partial = true }
            return result
        }
    }
}

private actor LiveSession: TranscriptionSession {
    let session: Dictation
    nonisolated var updates: AsyncStream<TranscriptUpdate> { session.changes.stream }

    init(session: Dictation) {
        self.session = session
    }
    func append(_ chunk: AudioChunk) { session.append(chunk) }
    func cancel() { session.task?.cancel(); session.task = nil; session.complete() }
    func finish() async throws -> Transcript {
        session.request.endAudio()
        let timeout = Task { [session] in
            do { try await Task.sleep(for: .milliseconds(400)) } catch { return }
            session.complete()
        }
        for await _ in session.finished.stream {}
        timeout.cancel()
        defer { session.task?.cancel(); session.task = nil }
        return try session.result()
    }
}
