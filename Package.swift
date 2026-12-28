// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DialBar",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "DialBar", targets: ["DialBar"])],
    targets: [
        .target(name: "DialCore", resources: [.process("Resources")]),
        .executableTarget(name: "DialBar", dependencies: ["DialCore"]),
        .testTarget(name: "DialCoreTests", dependencies: ["DialCore"]),
    ]
)
