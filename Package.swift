// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PakeGUI",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "PakeGUI",
            targets: ["PakeGUI"]
        )
    ],
    dependencies: [],
    targets: [
        .executableTarget(
            name: "PakeGUI",
            dependencies: [],
            path: "Sources/PakeGUI"
        ),
        .testTarget(
            name: "PakeGUITests",
            dependencies: ["PakeGUI"],
            path: "Tests/PakeGUITests"
        )
    ]
)
