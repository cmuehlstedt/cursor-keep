// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "CursorKeepNative", platforms: [.macOS(.v13)], products: [.executable(name: "CursorKeep", targets: ["CursorKeep"])], targets: [
    .target(name: "KeepCore"),
    .executableTarget(name: "KeepSystemFixture"),
    .executableTarget(name: "CursorKeep", dependencies: ["KeepCore"], resources: [.copy("BridgeTrust.json")]),
    .testTarget(name: "KeepCoreTests", dependencies: ["KeepCore"])
])
