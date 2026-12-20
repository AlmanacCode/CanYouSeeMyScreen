// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "Notch", platforms: [.macOS(.v14)],
    products: [.library(name: "Coast", targets: ["Coast"])],
    targets: [
        .target(name: "Coast", resources: [.process("Assets")]),
        .executableTarget(name: "Notch", dependencies: ["Coast"], resources: [.process("Assets")])
    ], swiftLanguageModes: [.v5])
