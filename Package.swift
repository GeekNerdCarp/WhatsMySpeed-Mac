// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "WhatsMySpeed",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        .target(name: "CNetCounters"),
        .target(name: "WhatsMySpeedCore", dependencies: ["CNetCounters"]),
        .executableTarget(name: "WhatsMySpeed", dependencies: [
            "WhatsMySpeedCore", .product(name: "Sparkle", package: "Sparkle"),
        ]),
        .testTarget(name: "WhatsMySpeedCoreTests", dependencies: ["WhatsMySpeedCore"]),
    ]
)
