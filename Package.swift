// swift-tools-version: 6.0
// 6.0, not 5.9: it builds every target in the Swift 6 language mode, so strict concurrency checking gives
// errors, not warnings. Apps built in Swift 6 call into this code from the main actor and background tasks.
// Needs Xcode 16 or later.

import PackageDescription

let package = Package(
    name: "ASimpleCameraKit",
    platforms: [
        .iOS(.v16)
    ],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "ASimpleCameraKit",
            targets: ["ASimpleCameraKit"]),
        .library(
            name: "ASimpleCameraKitUI",
            targets: ["ASimpleCameraKitUI"]),
    ],
    targets: [
        .target(
            name: "ASimpleCameraKit",
            path: "Sources/CameraKit",
            exclude: ["UI"]),

        .target(
            name: "ASimpleCameraKitUI",
            dependencies: ["ASimpleCameraKit"],
            path: "Sources/CameraKit/UI"),

        .testTarget(
            name: "ASimpleCameraKitTests",
            dependencies: ["ASimpleCameraKit", "ASimpleCameraKitUI"],
            path: "Tests/CameraKitTests"),
    ]
)
