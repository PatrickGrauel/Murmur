// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "Murmur",
    platforms: [.macOS("26.1")],
    targets: [
        // Everything that can be tested without a microphone, a key press or the menu bar.
        .target(name: "MurmurCore", path: "Sources/MurmurCore"),
        .executableTarget(name: "Murmur", dependencies: ["MurmurCore"], path: "Sources/Murmur"),
        .testTarget(name: "MurmurCoreTests", dependencies: ["MurmurCore"], path: "Tests/MurmurCoreTests"),
    ]
)
