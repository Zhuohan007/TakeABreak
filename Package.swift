// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "TakeABreak",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "BreakCore"),
        .executableTarget(name: "TakeABreak", dependencies: ["BreakCore"]),
        .testTarget(name: "BreakCoreTests", dependencies: ["BreakCore"])
    ]
)
