// swift-tools-version: 5.9
import PackageDescription

// Command Line Tools only (no full Xcode): Swift Testing ships under
// Library/Developer/Frameworks, which swiftpm does not add to the search paths.
let cltFrameworks = "/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
let cltTestingModules = "\(cltFrameworks)/Testing.framework/Versions/A/Modules"
let cltInterop = "/Library/Developer/CommandLineTools/Library/Developer/usr/lib"

let testingSwiftSettings: [SwiftSetting] = [
    .unsafeFlags(["-I\(cltTestingModules)", "-F\(cltFrameworks)"])
]
let testingLinkerSettings: [LinkerSetting] = [
    .unsafeFlags([
        "-Xlinker", "-F\(cltFrameworks)",
        "-Xlinker", "-framework", "-Xlinker", "Testing",
        "-Xlinker", "-rpath", "-Xlinker", cltFrameworks,
        "-Xlinker", "-rpath", "-Xlinker", "\(cltFrameworks)/Testing.framework/Versions/A",
        "-Xlinker", "-rpath", "-Xlinker", cltInterop
    ])
]

let package = Package(
    name: "heiqiaoba-desk",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "DeskCore", targets: ["DeskCore"]),
        .library(name: "DeskLocalization", targets: ["DeskLocalization"]),
        .library(name: "DeskStorage", targets: ["DeskStorage"]),
        .executable(name: "HeiQiaoBaDesk", targets: ["DeskApp"])
    ],
    targets: [
        .target(name: "DeskCore"),
        .target(name: "DeskLocalization", dependencies: ["DeskCore"]),
        .target(name: "DeskStorage", dependencies: ["DeskCore"]),
        .executableTarget(name: "DeskApp", dependencies: ["DeskCore", "DeskLocalization", "DeskStorage"]),
        .testTarget(
            name: "DeskCoreTests",
            dependencies: ["DeskCore", "DeskLocalization"],
            swiftSettings: testingSwiftSettings,
            linkerSettings: testingLinkerSettings
        ),
        .testTarget(
            name: "DeskStorageTests",
            dependencies: ["DeskStorage", "DeskCore"],
            swiftSettings: testingSwiftSettings,
            linkerSettings: testingLinkerSettings
        )
    ]
)
