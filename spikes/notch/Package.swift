// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "Notch", platforms: [.macOS(.v14)],
  products: [
    .library(name: "Coast", targets: ["Coast"]), .library(name: "Motion", targets: ["Motion"]),
  ],
  targets: [
    .target(name: "Coast", resources: [.process("Assets")]),
    .target(name: "Motion", dependencies: ["Coast"]),
    .executableTarget(
      name: "Notch", dependencies: ["Coast", "Motion"], resources: [.process("Assets")]),
  ], swiftLanguageModes: [.v5])
