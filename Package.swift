// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "Haru",
  platforms: [.macOS(.v14)],
  targets: [
    // the list itself: storage, rules, calendar maths. No UI, so the checks can run it.
    .target(name: "HaruCore", swiftSettings: [.swiftLanguageMode(.v5)]),
    .executableTarget(name: "Haru", dependencies: ["HaruCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
    // the tests, as a plain program: `swift run HaruCheck` (Command Line Tools alone ship no test framework)
    .executableTarget(name: "HaruCheck", dependencies: ["HaruCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
  ]
)
