// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Screen",
    platforms: [.macOS(.v15)], // Raise the minimum here when the new SDK arrives.
    products: [.executable(name: "CanYouSeeMyScreen", targets: ["App"])],
    dependencies: [.package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.1")],
    targets: [
        .target(name: "Recording", exclude: ["README.md"]),
        .target(name: "Capture"),
        .target(name: "Shortcut"),
        .target(name: "Transcription"),
        .target(name: "Wispr"),
        .target(name: "Coast", resources: [.process("Assets")]),
        .target(name: "Motion", dependencies: ["Coast"]),
        .target(name: "AgentSetup"),
        .executableTarget(name: "App", dependencies: [
            "Recording", "Shortcut", "Capture", "Transcription", "Wispr", "Coast", "Motion", "AgentSetup",
            .product(name: "Sparkle", package: "Sparkle")
        ]),
        .executableTarget(name: "see", dependencies: ["Recording"]),
        .testTarget(name: "ScreenTests", dependencies: [
            "Recording", "Shortcut", "Capture", "Transcription", "Wispr", "Coast", "Motion", "AgentSetup", "App"
        ])
    ],
    swiftLanguageModes: [.v6]
)
