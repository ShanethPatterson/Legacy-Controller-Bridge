// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DCommand",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "DCommandKit", targets: ["DCommandKit"]),
        .executable(name: "dcommand", targets: ["dcommand"]),
    ],
    targets: [
        .target(name: "DCommandKit"),
        .executableTarget(name: "dcommand", dependencies: ["DCommandKit"]),
        .testTarget(name: "DCommandKitTests", dependencies: ["DCommandKit"]),
    ]
)
