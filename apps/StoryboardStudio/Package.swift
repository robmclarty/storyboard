// swift-tools-version: 6.2
import PackageDescription

// Storyboard Studio, the native Mac client for the planner in this repository.
//
// The targets run from pure to visible, and each depends only on the ones it names:
// StudioCore decides, StudioEngine runs the planner's CLI, StudioVoice listens and speaks,
// StudioArt draws, StudioUI puts them on screen, and StoryboardStudio only starts it.
let package = Package(
    name: "StoryboardStudio",
    platforms: [.macOS(.v26)],
    products: [.executable(name: "StoryboardStudio", targets: ["StoryboardStudio"])],
    // The two files Runciter reads, made and checked by the same code as its command line.
    dependencies: [.package(path: "../StoryboardExport")],
    targets: [
        .target(name: "StudioCore"),
        .target(name: "StudioEngine", dependencies: ["StudioCore"]),
        .target(name: "StudioVoice", dependencies: ["StudioCore"]),
        // Drawn up to 120 times a second, so it's optimized in a debug build too, and its tests measure what ships.
        .target(name: "StudioArt", dependencies: ["StudioCore"], swiftSettings: [.unsafeFlags(["-O"], .when(configuration: .debug))]),
        .target(name: "StudioUI", dependencies: ["StudioCore", "StudioEngine", "StudioVoice", "StudioArt", "StoryboardExport"]),
        .executableTarget(name: "StoryboardStudio", dependencies: ["StudioUI"]),
        .target(name: "StudioFixtures", dependencies: ["StudioEngine"], path: "Tests/Support", exclude: ["fake-planner", "fake-ollama"]),
        .testTarget(name: "StudioCoreTests", dependencies: ["StudioCore"]),
        .testTarget(name: "StudioEngineTests", dependencies: ["StudioEngine", "StudioFixtures"]),
        .testTarget(name: "StudioVoiceTests", dependencies: ["StudioVoice"]),
        .testTarget(name: "StudioArtTests", dependencies: ["StudioArt"]),
        .testTarget(name: "StudioUITests", dependencies: ["StudioUI", "StudioFixtures"]),
    ]
)

// The tests don't build with a warning. One was all that said the speed test's recording went to the wrong parameter, so
// that it listened to the microphone. The app itself still builds if a newer Xcode has more to say.
for target in package.targets { target.swiftSettings = (target.swiftSettings ?? []) + [.treatAllWarnings(as: .error, .when(configuration: .debug))] }
