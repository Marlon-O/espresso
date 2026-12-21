// swift-tools-version: 6.0
import PackageDescription

// The app and CLI are both called "espresso" once bundled. macOS file names
// ignore case, so the build products need distinct names here.
let package = Package(
    name: "Espresso",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "EspressoCore"),
        .executableTarget(name: "EspressoApp", dependencies: ["EspressoCore"]),
        .executableTarget(name: "EspressoCLI", dependencies: ["EspressoCore"]),
        .testTarget(name: "EspressoCoreTests", dependencies: ["EspressoCore"]),
    ]
)
