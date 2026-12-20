// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "CaptureSpike",
    platforms: [.macOS("15.0")],
    products: [.library(name: "Capture", targets: ["Capture"]),
               .executable(name: "capture-spike", targets: ["CLI"])],
    targets: [.target(name: "Capture"), .executableTarget(name: "CLI", dependencies: ["Capture"])]
)
