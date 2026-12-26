// swift-tools-version: 6.0
// SPDX-License-Identifier: GPL-3.0-or-later

import PackageDescription

let package = Package(
    name: "Noon",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "NoonCore",
            targets: ["NoonCore"]
        ),
        .executable(
            name: "NoonApp",
            targets: ["NoonApp"]
        )
    ],
    targets: [
        .target(
            name: "NoonCore",
            path: "Sources/NoonCore"
        ),
        .executableTarget(
            name: "NoonApp",
            dependencies: ["NoonCore"],
            path: "Sources/NoonApp",
            resources: [
                .copy("Resources/MenuBar"),
                .process("Resources/zh-Hans.lproj")
            ]
        ),
        .testTarget(
            name: "NoonCoreTests",
            dependencies: ["NoonCore"],
            path: "Tests/NoonCoreTests"
        ),
        .testTarget(
            name: "NoonAppTests",
            dependencies: ["NoonApp", "NoonCore"]
        )
    ]
)
