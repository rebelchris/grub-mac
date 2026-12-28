// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Grub",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "GrubCore"),
        .target(name: "GrubUI", dependencies: ["GrubCore"]),
        .executableTarget(name: "Grub", dependencies: ["GrubUI"]),
        // Development only, never put in the shipped app.
        .executableTarget(name: "GrubSnapshots", dependencies: ["GrubUI"]),
        .executableTarget(name: "GrubProbe", dependencies: ["GrubCore"]),
        .testTarget(name: "GrubCoreTests", dependencies: ["GrubCore"]),
    ]
)
