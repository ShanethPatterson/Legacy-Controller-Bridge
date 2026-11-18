// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DCommand",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "DCommandKit", targets: ["DCommandKit"]),
        .executable(name: "dcommand", targets: ["dcommand"]),
        .executable(name: "DCommandApp", targets: ["DCommandApp"]),
    ],
    targets: [
        .target(name: "DCommandKit"),
        .executableTarget(name: "dcommand", dependencies: ["DCommandKit"]),
        .executableTarget(name: "DCommandApp", dependencies: ["DCommandKit"]),
        .testTarget(name: "DCommandKitTests", dependencies: ["DCommandKit"]),
    ]
)
