// swift-tools-version: 6.0
import PackageDescription

// Proves the generator's output compiles and runs against the real ModuleBridge.
let package = Package(
    name: "GeneratedCheck",
    platforms: [.iOS(.v18), .macOS(.v15)],
    dependencies: [.package(path: "../../../ModuleBridge")],
    targets: [
        .target(name: "AlphaProtocol"),
        .target(name: "BetaProtocol"),
        .target(
            name: "Alpha",
            dependencies: ["AlphaProtocol", .product(name: "FeatureModuleKit", package: "ModuleBridge")]
        ),
        .target(
            name: "Beta",
            dependencies: ["BetaProtocol", .product(name: "FeatureModuleKit", package: "ModuleBridge")]
        ),
        .target(
            name: "FixtureApp",
            dependencies: [
                "Alpha", "AlphaProtocol", "Beta", "BetaProtocol",
                .product(name: "FeatureModuleKit", package: "ModuleBridge"),
                .product(name: "ModuleBridge", package: "ModuleBridge"),
            ],
            exclude: ["modules.yml"]
        ),
        .testTarget(
            name: "GeneratedCheckTests",
            dependencies: [
                "FixtureApp", "AlphaProtocol", "BetaProtocol",
                .product(name: "ModuleBridge", package: "ModuleBridge"),
            ]
        ),
    ]
)
