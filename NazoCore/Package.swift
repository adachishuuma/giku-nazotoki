// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NazoCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "NazoCore", targets: ["NazoCore"]),
    ],
    targets: [
        .target(
            name: "NazoCore",
            resources: [.copy("Resources/sample-course.json"), .copy("Resources/sample-camera.json")]
        ),
        .testTarget(
            name: "NazoCoreTests",
            dependencies: ["NazoCore"]
        ),
    ]
)
