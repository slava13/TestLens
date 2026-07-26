// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "TestLensCore",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "TestLensCore", targets: ["TestLensCore"])
    ],
    targets: [
        .target(name: "TestLensCore"),
        .testTarget(
            name: "TestLensCoreTests",
            dependencies: ["TestLensCore"]
        )
    ]
)
