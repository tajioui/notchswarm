// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "notchswarm",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Swarm", targets: ["SwarmApp"]),
        .executable(name: "swarm-hook", targets: ["swarm-hook"]),
    ],
    targets: [
        .target(name: "SwarmCore"),
        .executableTarget(name: "swarm-hook", dependencies: ["SwarmCore"]),
        .executableTarget(name: "SwarmApp", dependencies: ["SwarmCore"]),
        .testTarget(
            name: "SwarmCoreTests",
            dependencies: ["SwarmCore", "swarm-hook"],
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v5]
)
