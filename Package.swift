// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AgentWorkspace",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "AgentCore",
            targets: ["AgentCore"]
        ),
        .executable(
            name: "AgentApp",
            targets: ["AgentApp"]
        )
    ],
    dependencies: [],
    targets: [
        .target(
            name: "AgentCore",
            dependencies: [],
            path: "Sources/AgentCore",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .executableTarget(
            name: "AgentApp",
            dependencies: ["AgentCore"],
            path: "Sources/AgentApp",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "AgentCoreTests",
            dependencies: ["AgentCore"],
            path: "Tests/AgentCoreTests",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
