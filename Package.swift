// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MenuStats",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "MenuStatsCore"),
        .executableTarget(
            name: "MenuStats",
            dependencies: ["MenuStatsCore"],
            exclude: ["Info.plist"]
        ),
        .testTarget(name: "MenuStatsTests", dependencies: ["MenuStatsCore"])
    ]
)
