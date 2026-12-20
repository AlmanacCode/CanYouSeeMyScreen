# Transcription on this Mac: Apple's engines and the alternatives

Researched and tested on 2026-12-20. The test Mac is an Apple M3 Pro with
macOS 27.2.1. The SDK is 15.1, from the Command Line Tools. Spike:
[`spikes/foundations/speech`](../../spikes/foundations/speech/). Raw results
are in [`speech/results/`](../../spikes/foundations/speech/results/). Marks:
**tested** (run here), **read** (linked), **guess**.

The product's needs:

- Let go of the keys, and the text is on the clipboard at once.
- The audio stays on the Mac.
- Each word has a time, so a word can be matched to the frames on screen.
- Developer words come out right: "div", "useEffect", "package.json".

## Recommendation

1. **Default engine: Apple `SpeechTranscriber` (`SpeechAnalyzer`, macOS 26+),
   streaming while the keys are held.**
   - Its accuracy is published as about four times better than the older
     `SFSpeechRecognizer` (read).
   - Word times come as `audioTimeRange` on each run (read).
   - It needs no Speech Recognition prompt (read).
   - The app downloads nothing; the system manages the model (read).
   - **Not tested here:** the 15.1 SDK does not have it. This is the first
     thing to measure once Xcode 27 or CLT 27.3 is installed.
2. **Measure it against the alternatives on developer speech before V1.**
   - `SpeechTranscriber` cannot take a vocabulary list (read).
   - On our clips, Apple's older engine got 4 of 24 developer terms right.
     whisper.cpp `small.en` got 21 of 24 with no hints (tested).
   - If `SpeechTranscriber` also misses most of them, offer a downloadable
     local model as the "best for code" engine. Parakeet through FluidAudio
     is the strongest candidate (read). whisper.cpp is the one we measured.
3. **Do not build on `SFSpeechRecognizer`.**
   - Its delay is excellent (tested): **40–115 ms** after the end of a
     3–5 s clip.
   - Its recognition of developer speech is poor (tested). Its general
     accuracy is published as the worst of all the options (read).
   - It needs a second permission prompt (read and tested).
   - A single ad hoc build broke its permission on this Mac (tested;
     [quirk](../quirks/adhoc-signature-loses-permissions.md)).

**Measured delay, from the end of the audio to the final text:**

| Engine | Clips of 2.6–5.4 s | Clips of 16–18 s | 68 s clip |
| --- | --- | --- | --- |
| `SFSpeechRecognizer` on-device, streaming | 40–115 ms | 406–1,662 ms | 334 ms |
| whisper.cpp `base.en`, batch on release, model warm | about 134 ms | about 321 ms | not run |
| whisper.cpp `small.en`, batch on release, model warm | about 325 ms | about 664 ms | not run |

## What was tested

### The test audio

There are ten clips, made with `say` (voices Samantha and Daniel) at 16 kHz.
Five sentences, each said by both voices:

- "Make the padding on this div sixteen pixels."
- "The useEffect hook re-renders every time the state changes."
- An npm sentence.
- "Can you see my screen…"
- A 16–18 s bug report.

The reference text is
[`audio/reference.tsv`](../../spikes/foundations/speech/audio/reference.tsv).

**Synthetic voices are not real dictation.** Real speakers have accents,
"um"s, a room and a laptop microphone. Treat these numbers as a first sorting
of the options. Before V1, record 20 real clips from the owner and repeat.

### `SFSpeechRecognizer` (on-device), streaming

`SpeechSpike` is a signed `.app` launched with `open`, so the app itself is
the one asking for permission. It feeds the WAV in 100 ms buffers at real-time
pace. This copies a person holding the keys. It then calls `endAudio()` and
times how long the final result takes.

| Measure | Result (tested) |
| --- | --- |
| End of audio to final text, short clips (3 runs) | 40–115 ms; median about 65 ms |
| End of audio to final text, 16–18 s clips (3 runs) | 406–796 ms, with one run at 1,662 ms |
| First partial text after the audio starts | 526–843 ms |
| 68 s clip in real time | 334 ms. **There was no one-minute cut-off** on-device. Read: the limit applies to the server only ([WWDC19 256](https://developer.apple.com/videos/play/wwdc2019/256/)). |
| 68 s clip fed all at once | The final result held **only the last sentence**. The app must keep the text of each final segment as it arrives, not trust the last callback ([quirk](../quirks/sfspeech-final-drops-earlier-text.md)). |
| Word times | Yes. Each segment has `timestamp`, `duration` and `confidence` ([word-times.txt](../../spikes/foundations/speech/results/word-times.txt)). |
| Permission | Shows a "Speech Recognition" prompt as well as the Microphone one. After one ad hoc rebuild it asked again, and stayed stuck. |

Errors on developer speech:

- "div" became "dip" or was dropped.
- "useEffect" became "use effect".
- "re-renders" became "renders" or "rear ends".
- "npm" became "and p.m.".
- "package.json" became "package.Jason".
- "async" became "ass" or "symbol".
- "404" became "4:04".
- "modal" became "mobile" or "model".

**4 of 24 technical terms were correct**
([technical-terms.txt](../../spikes/foundations/speech/results/technical-terms.txt)).

`contextualStrings` (the vocabulary hint) fixed only words that sound like
their spoken form: `onSubmit`, `useEffect`, `re-renders`. It did not fix
"div", "npm", "package.json", "async" or "404"
([context-strings.txt](../../spikes/foundations/speech/results/context-strings.txt)).

### whisper.cpp (open source, Metal), batch on release

This used Homebrew `whisper-cpp` 1.9.1 with the `ggml-base.en` (148 MB) and
`ggml-small.en` (488 MB) models. Each clip runs in a new process
(`scripts/whisper.sh`). The delay in the table above is whisper.cpp's own
"total minus load". It is the time a model already in memory would add after
release.

| Measure | `base.en` | `small.en` |
| --- | --- | --- |
| Delay after release, 2.65 s clip | about 134 ms | about 325 ms |
| Delay after release, 17.7 s clip | about 321 ms | about 664 ms |
| Model load (needed once per launch) | 69–85 ms | 159–191 ms |
| Technical terms, no hints | 18/24 | 21/24 |
| Technical terms, with `--prompt` | 22/24 | 24/24 |
| First run after install | 10.3 s, while Metal compiles its shaders | — |
| Word times | Token times with `-ml 1`. "div" came back as "D" + "IV", so tokens must be merged into words. | — |

The prompt changed the style as well as the words. `small.en` with a prompt
wrote in lower case with less punctuation. The hint lists named exactly the
words being tested, so the "with hints" rows are an upper bound.

### `SpeechAnalyzer` / `SpeechTranscriber` / `DictationTranscriber`

**Not tested.** These need the macOS 26 SDK. What is known (read):

- **Shape:** an analyzer with modules. Audio goes in as an async sequence of
  `AnalyzerInput`; results come out as an async sequence. Everything is timed
  on the audio's own timeline. Call `prepareToAnalyze(in:)` so that the first
  audio costs nothing. Use `modelRetention` to keep the model loaded
  ([SpeechAnalyzer](https://developer.apple.com/documentation/speech/speechanalyzer),
  [WWDC25 277](https://developer.apple.com/videos/play/wwdc2025/277/)).
- **Streaming:** the `timeIndexedProgressiveTranscription` preset gives
  volatile (rough, fast) results plus `audioTimeRange` on each run. On
  release, end the input and call `finalizeAndFinishThroughEndOfInput()`.
  If the input ends without that call, the final results never arrive
  ([Lyonesse](https://lyonesse.app/blog/apple-speech-api-benchmark.html)).
- **Audio format:** the analyzer does not convert audio. Use
  `bestAvailableAudioFormat(compatibleWith:)` and convert first
  ([doc](https://developer.apple.com/documentation/speech/speechanalyzer/bestavailableaudioformat(compatiblewith:))).
  macOS 27 adds `AnalyzerInputConverter` and `CaptureInputSequenceProvider`.
- **Model:** downloaded by the system on first use and shared between apps.
  The app shows progress from `AssetInventory`. The model does not count
  towards the app's memory.
- **Permission:** Apple's page says the speech-permission process "only
  applies to speech recognition using SFSpeechRecognizer"
  ([doc](https://developer.apple.com/documentation/speech/asking-permission-to-use-speech-recognition)).
  So only Microphone is needed. This must be confirmed on a clean account.
- **Accuracy:** LibriSpeech word error rate (clean / other, M2 Pro):

  | Engine | Clean | Other |
  | --- | --- | --- |
  | `SpeechTranscriber` | 2.12% | 4.56% |
  | Whisper Small | 3.74% | 7.95% |
  | `SFSpeechRecognizer` on-device | 9.02% | 16.25% |
  | Parakeet TDT v2 | 2.01% | 3.40% |

  On macOS 27, `DictationTranscriber` was 4.3 times worse than
  `SpeechTranscriber` (7.13% against 1.64%)
  ([Lyonesse round 1](https://lyonesse.app/blog/apple-speech-api-benchmark.html),
  [round 2](https://lyonesse.app/blog/parakeet-moss-apple-speech-benchmark.html),
  [macOS 27](https://lyonesse.app/blog/macos-27-speech-api-accuracy.html)).
- **Vocabulary:** `AnalysisContext.contextualStrings` (up to 100 phrases of
  1–2 words) and custom language models work with `DictationTranscriber`, not
  with `SpeechTranscriber`
  ([AnalysisContext](https://developer.apple.com/documentation/speech/analysiscontext),
  [Argmax](https://www.argmaxinc.com/blog/apple-and-argmax)). Nobody has
  published how either one handles spoken code.

### Other engines (read, not run)

- **Parakeet TDT through FluidAudio.** The SDK is Apache-2.0; the weights are
  CC-BY-4.0. It runs on the Neural Engine and has token times and
  vocabulary boosting. The model is about 440–600 MB. Superwhisper measured a
  median **0.06 s** from end of speech to text on an M4
  ([FluidAudio](https://github.com/FluidInference/FluidAudio),
  [Superwhisper](https://superwhisper.com/benchmarks/parakeet-v2)). Several
  shipping hold-to-talk apps use it.
- **WhisperKit / argmax-oss-swift.** MIT licence, Core ML, word timestamps
  and prompt tokens. Custom vocabulary is only in the paid SDK
  ([repo](https://github.com/argmaxinc/argmax-oss-swift)).
- **Wispr Flow** (cloud). Its stated aim is under 700 ms from end of speech,
  including formatting ([Wispr](https://wisprflow.ai/post/technical-challenges)).
  Whether we can drive it is a separate open question
  ([conclusions §7](../record/conclusions.md)).

## The engine interface

The design is in
[`speech/Sources/TranscriptionKit/Transcription.swift`](../../spikes/foundations/speech/Sources/TranscriptionKit/Transcription.swift).
It compiles in Swift 6 strict mode (tested).

```swift
protocol TranscriptionEngine: Sendable {
    var id: String { get }
    func availability(locale: Locale) async -> TranscriptionAvailability   // ready / needsPermission / needsDownload / unsupported
    func prepare(locale: Locale, vocabulary: [String]) async throws         // warm before key-down
    func start() async throws -> any TranscriptionSession                   // one per hold
}
protocol TranscriptionSession: Sendable {
    var updates: AsyncStream<TranscriptUpdate> { get }   // settled words + tentative words
    func append(_ chunk: AudioChunk) async               // 16 kHz mono Float32, recording-relative time
    func finish() async throws -> Transcript             // called on release; its delay is the product's number
    func cancel() async
}
```

Why it has this shape:

- **Every word carries `start` and `end` on the recording's own clock**, in
  seconds from the first audio sample, not wall-clock time. The CLI can then
  join words to frames without converting. Apple's engines report time on
  their own audio timeline. whisper.cpp reports offsets inside the clip. Both
  map to the recording clock directly.
- **`settled` and `tentative` words.** Streaming engines (Apple) revise their
  recent words. Batch engines (whisper, Parakeet) report nothing until
  `finish`. The notch can show `settled + tentative` live. The clipboard uses
  only `finish()`.
- **`prepare` is separate from `start`.** Every engine has a load cost: 70–190
  ms for whisper (tested), and assets for Apple (read). That cost must be paid
  before key-down, never after.
- **One audio format at the boundary.** The capture layer converts once. No
  engine converts on its own.
- **`availability` reports the setup state.** A download or a permission is a
  setup step with progress, not an error found during recording.
- **Engines are `Sendable` values with internal isolation.** The interface
  does not force an actor. Apple's analyzer is already async. A whisper
  engine would put its C context on its own serial queue (guess).

Wispr Flow fits only partly. It works through its own app, so it would
implement `start` and `finish` and return text with no word times (guess).
`TranscriptWord` times are needed by the CLI, so for Wispr the CLI must fall
back to timing at the sentence level.

## Next steps (need Xcode 27 or CLT 27.3)

1. Build a `SpeechTranscriber` engine behind the interface. Measure the same
   three numbers on the same clips: delay after release, technical terms, and
   word times. Add `DictationTranscriber` with `contextualStrings` as a fourth
   row.
2. Record 20 real clips from the owner, then repeat the measurements.
3. If Apple misses most of the developer words, prototype Parakeet through
   FluidAudio as a downloadable "best for code" engine.
4. Confirm on a clean user account that `SpeechAnalyzer` asks only for the
   microphone.
