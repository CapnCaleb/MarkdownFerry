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
        .target(
            name: "FerryKit",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
        .testTarget(
            name: "FerryKitTests",
            dependencies: ["FerryKit"],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        ),
    ]
)
