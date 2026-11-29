// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "OneLock",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "OneLock", path: "Sources/OneLock")
    ]
)
