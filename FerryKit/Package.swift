// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "FerryKit",
    platforms: [
        .iOS(.v27),
        .macOS(.v27),
    ],
    products: [
        .library(name: "FerryKit", targets: ["FerryKit"]),
    ],
    targets: [
        .target(name: "FerryKit"),
        .testTarget(
            name: "FerryKitTests",
            dependencies: ["FerryKit"]
        ),
    ]
)
