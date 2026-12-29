// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LoadGlow",
    platforms: [.macOS(.v13)],
    dependencies: [.package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.1")],
    targets: [
        .executableTarget(name: "LoadGlow", dependencies: ["Sparkle"],
                          // Where build-app.sh puts Sparkle.framework.
                          linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]),
        .testTarget(name: "LoadGlowTests", dependencies: ["LoadGlow"]),
    ]
)
