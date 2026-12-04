// swift-tools-version:5.9
// Swift 5 language mode on purpose: the Accessibility and CoreGraphics C APIs use global CFString
// constants that Swift 6 strict concurrency flags. No third-party dependencies.
//
// MacWindowHopperCore holds pure logic (filtering, ordering, selection, coordinates) so it can be unit
// tested with `swift test` (Swift Testing, which ships with the Command Line Tools). The app links it.
import PackageDescription

let package = Package(
    name: "MacWindowHopper",
    platforms: [.macOS(.v13)],
    targets: [
        .target(
            name: "MacWindowHopperCore",
            path: "Sources/MacWindowHopperCore"
        ),
        .executableTarget(
            name: "MacWindowHopper",
            dependencies: ["MacWindowHopperCore"],
            path: "Sources/MacWindowHopper"
        ),
        .testTarget(
            name: "MacWindowHopperCoreTests",
            dependencies: ["MacWindowHopperCore"],
            path: "Tests/MacWindowHopperCoreTests"
        )
    ]
)
