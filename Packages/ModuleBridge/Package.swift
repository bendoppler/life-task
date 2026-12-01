// swift-tools-version: 6.0
import PackageDescription

// Wires feature modules together: FeatureModuleKit is the contract modules
// import, ModuleBridge is the host-side registry and bootstrap.
let package = Package(
    name: "ModuleBridge",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "FeatureModuleKit", targets: ["FeatureModuleKit"]),
        .library(name: "ModuleBridge", targets: ["ModuleBridge"]),
    ],
    targets: [
        .target(name: "FeatureModuleKit"),
        .target(name: "ModuleBridge", dependencies: ["FeatureModuleKit"]),
        .testTarget(
            name: "ModuleBridgeTests",
            dependencies: ["FeatureModuleKit", "ModuleBridge"]
        ),
    ]
)
