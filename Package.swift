// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "OpenMenu",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "OpenMenu"),
        .testTarget(name: "OpenMenuTests", dependencies: ["OpenMenu"])
    ],
    swiftLanguageModes: [.v5]
)
