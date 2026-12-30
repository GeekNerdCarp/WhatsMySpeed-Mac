// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "WhatsMySpeed",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CNetCounters"),
        .target(name: "WhatsMySpeedCore", dependencies: ["CNetCounters"]),
        .executableTarget(name: "WhatsMySpeed", dependencies: ["WhatsMySpeedCore"]),
        .testTarget(name: "WhatsMySpeedCoreTests", dependencies: ["WhatsMySpeedCore"]),
    ]
)
