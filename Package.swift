// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "OpenMenu",
  defaultLocalization: "en",
  platforms: [.macOS(.v15)],
  targets: [
    .executableTarget(name: "OpenMenu", resources: [.process("Locales")]),
    .testTarget(name: "OpenMenuTests", dependencies: ["OpenMenu"]),
  ],
  swiftLanguageModes: [.v5]
)
