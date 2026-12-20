// swift-tools-version: 6.0
// Spike: how fast does a Swift command-line tool start? See ../README.md.
import PackageDescription

let package = Package(
    name: "CLIStartupSpike",
    platforms: [.macOS(.v15)],
    dependencies: [.package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0")],
    targets: [
        .executableTarget(name: "cli-bare"),                 // Swift stdlib + Darwin only
        .executableTarget(name: "cli-foundation"),           // import Foundation, print
        .executableTarget(name: "cli-foundation-json"),      // Foundation + JSONDecoder of a manifest
        .executableTarget(name: "cli-avfoundation"),         // links AVFoundation + ImageIO, prints on the fast path
        .executableTarget(name: "cli-argparser",
                          dependencies: [.product(name: "ArgumentParser", package: "swift-argument-parser")]),
    ],
    swiftLanguageModes: [.v6]
)
