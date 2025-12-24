// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SpotlightExtender",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "SpotlightExtender",
            targets: ["SpotlightExtender"]
        ),
        .executable(
            name: "spotlight-sync",
            targets: ["SpotlightSync"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.3.0"),
        .package(url: "https://github.com/apple/swift-log.git", from: "1.5.0")
    ],
    targets: [
        .target(
            name: "SpotlightExtender",
            dependencies: [
                .product(name: "Logging", package: "swift-log")
            ]
        ),
        .executableTarget(
            name: "SpotlightSync",
            dependencies: [
                "SpotlightExtender",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "Logging", package: "swift-log")
            ]
        ),
        .testTarget(
            name: "SpotlightExtenderTests",
            dependencies: ["SpotlightExtender"]
        )
    ]
)

