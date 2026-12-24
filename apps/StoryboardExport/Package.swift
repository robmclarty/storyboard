// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "StoryboardExport",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "StoryboardExport", targets: ["StoryboardExport"]),
        .executable(name: "storyboard-export", targets: ["CLI"])
    ],
    targets: [
        .target(name: "StoryboardExport"),
        .executableTarget(name: "CLI", dependencies: ["StoryboardExport"]),
        .testTarget(name: "StoryboardExportTests", dependencies: ["StoryboardExport"])
    ]
)
