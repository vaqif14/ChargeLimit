// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ChargeLimit",
    platforms: [.macOS("26.0")],
    targets: [
        .target(name: "PowerUIBridge"),
        .target(name: "SMCAdapter", linkerSettings: [.linkedFramework("IOKit")]),
        .target(name: "ChargeLimitCore", dependencies: ["PowerUIBridge", "SMCAdapter"]),
        .executableTarget(name: "ChargeLimit", dependencies: ["ChargeLimitCore"]),
        .executableTarget(name: "ChargeLimitHelper", dependencies: ["ChargeLimitCore"]),
        .testTarget(name: "ChargeLimitCoreTests", dependencies: ["ChargeLimitCore"]),
    ]
)
