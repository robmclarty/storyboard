// swift-tools-version: 6.2
import PackageDescription

// Storyboard Studio, the native Mac client for the planner in this repository.
//
// The targets run from pure to visible, and each depends only on the ones it names:
// StudioCore decides, StudioEngine runs the planner's CLI, and StudioVoice listens and speaks.
let package = Package(
    name: "StoryboardStudio",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "StudioCore"),
        .target(name: "StudioEngine", dependencies: ["StudioCore"]),
        .target(name: "StudioVoice", dependencies: ["StudioCore"]),
        .target(name: "StudioFixtures", dependencies: ["StudioEngine"], path: "Tests/Support", exclude: ["fake-planner", "fake-ollama"]),
        .testTarget(name: "StudioCoreTests", dependencies: ["StudioCore"]),
        .testTarget(name: "StudioEngineTests", dependencies: ["StudioEngine", "StudioFixtures"]),
        .testTarget(name: "StudioVoiceTests", dependencies: ["StudioVoice"]),
    ]
)
