// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VoltMetric",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "VoltMetric",
            targets: ["VoltMetric"]
        )
    ],
    targets: [
        .target(
            name: "VoltMetricCore",
            path: "Sources/VoltMetricCore"
        ),
        .executableTarget(
            name: "VoltMetric",
            dependencies: ["VoltMetricCore"],
            path: "Sources/VoltMetric"
        ),
        .testTarget(
            name: "VoltMetricTests",
            dependencies: ["VoltMetricCore"],
            path: "Tests/VoltMetricTests"
        )
    ]
)
