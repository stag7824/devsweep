// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "DevSweep",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "DevSweep", targets: ["DevSweep"]),
        .executable(name: "devsweep-cli", targets: ["DevSweepCLI"]),
        .library(name: "DevSweepCore", targets: ["DevSweepCore"]),
    ],
    targets: [
        .target(name: "DevSweepCore"),
        .executableTarget(name: "DevSweep", dependencies: ["DevSweepCore"]),
        .executableTarget(name: "DevSweepCLI", dependencies: ["DevSweepCore"]),
        .testTarget(name: "DevSweepCoreTests", dependencies: ["DevSweepCore"]),
    ]
)
