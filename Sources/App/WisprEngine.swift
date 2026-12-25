import Foundation
import Transcription
import Wispr

/// Lets a dictation in Wispr stand where a speech engine is expected.
struct WisprEngine: TranscriptionEngine {
    let id = Dictation.Choice.wispr.rawValue
    let flow: WisprFlow

    func prepare(locale: Locale, vocabulary: [String]) {}
    func start() async throws -> any TranscriptionSession { Session(take: try await flow.start()) }

    private struct Session: TranscriptionSession {
        let updates = AsyncStream<TranscriptUpdate> { $0.finish() }
        let take: WisprTake

        /// Wispr listens to the microphone itself.
        func append(_ chunk: AudioChunk) {}
        func cancel() async { await take.cancel() }
        func finish() async throws -> Transcript {
            let heard = try await take.finish()
            var transcript = Transcript(text: heard.text, words: [], engine: Dictation.Choice.wispr.rawValue, locale: "und")
            if let end = heard.stoppedAt {
                transcript.partial = true
                transcript.partialEnd = end
            }
            return transcript
        }
    }
}
