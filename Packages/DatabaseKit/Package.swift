// swift-tools-version: 6.0
import PackageDescription

// Shared infrastructure package: SwiftData persistence for every feature.
// Depends on nothing else in the monorepo (shared packages never import each other).
let package = Package(
    name: "DatabaseKit",
    // iOS 18 / macOS 15: `Mutex` (Synchronization) guards the change feed.
    platforms: [.iOS(.v18), .macOS(.v15), .watchOS(.v11), .tvOS(.v18), .visionOS(.v2)],
    products: [
        .library(name: "DatabaseKit", targets: ["DatabaseKit"]),
    ],
    targets: [
        .target(name: "DatabaseKit"),
        .testTarget(
            name: "DatabaseKitTests",
            dependencies: ["DatabaseKit"]
        ),
    ]
)
