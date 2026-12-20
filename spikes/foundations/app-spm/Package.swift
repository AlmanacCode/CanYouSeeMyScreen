// swift-tools-version: 6.0
// Spike: can the whole app (agent app + CLI + shared core + design system)
// be built with SwiftPM alone and bundled by a script? See ../README.md.
import PackageDescription

let package = Package(
    name: "CYSMSFoundationsSpike",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "CanYouSeeMyScreen", targets: ["CanYouSeeMyScreen"]),
        .executable(name: "cysms", targets: ["cysms"]),
    ],
    targets: [
        // Shared by the app and the CLI: the on-disk recording format. Foundation only.
        .target(name: "CYSMSCore"),
        // Tokens and shared components. AppKit/SwiftUI; never linked by the CLI.
        .target(name: "DesignSystem"),
        // Real-time capture path: the Swift 6 isolation pattern (see CapturePipeline.swift).
        .target(name: "CaptureCore"),
        .executableTarget(name: "CanYouSeeMyScreen", dependencies: ["CYSMSCore", "DesignSystem", "CaptureCore"]),
        .executableTarget(name: "cysms", dependencies: ["CYSMSCore"]),
    ],
    swiftLanguageModes: [.v6]
)
