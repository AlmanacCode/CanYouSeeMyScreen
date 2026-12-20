// swift-tools-version: 6.0
// Spike: SFSpeechRecognizer on-device, streaming, word timings, delay after end of audio.
import PackageDescription

let package = Package(
    name: "SpeechSpike",
    platforms: [.macOS(.v15)],
    products: [.library(name: "TranscriptionKit", targets: ["TranscriptionKit"])],
    targets: [
        .executableTarget(name: "SpeechSpike"),
        .target(name: "TranscriptionKit"),   // the proposed engine boundary
    ],
    swiftLanguageModes: [.v6]
)
