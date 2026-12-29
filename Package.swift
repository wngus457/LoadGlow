// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LoadGlow",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "LoadGlow"),
        .testTarget(name: "LoadGlowTests", dependencies: ["LoadGlow"]),
    ]
)
