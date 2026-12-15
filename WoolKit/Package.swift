// swift-tools-version: 6.2

import PackageDescription

/// Wool's lock logic, with no AppKit in it: the deep links, the key event
/// policy of the event tap, the lock state, and the choice of the screen that
/// a lock covers. The app applies its decisions.
///
/// The tools version is 6.2 so that the release's Xcode 26.1 can build the
/// app with it. Only `swift test` needs Swift 6.3, for hegel-swift. Xcode does
/// not fetch hegel-swift for the app, because only the test target uses it.
let swiftSettings: [SwiftSetting] = [.enableUpcomingFeature("NonisolatedNonsendingByDefault")]

let package = Package(
    name: "WoolKit",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "WoolKit", targets: ["WoolKit"])
    ],
    dependencies: [
        .package(url: "https://github.com/velocityzen/hegel-swift.git", from: "0.53.0")
    ],
    targets: [
        .target(
            name: "WoolKit",
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "WoolKitTests",
            dependencies: [
                "WoolKit",
                .product(name: "HegelTesting", package: "hegel-swift"),
            ],
            swiftSettings: swiftSettings
        ),
    ],
    swiftLanguageModes: [.v6]
)
