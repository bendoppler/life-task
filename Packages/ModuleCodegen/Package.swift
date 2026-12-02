// swift-tools-version: 6.0
import PackageDescription

// Build-time tool: reads modules.yml and generates the app's module wiring.
// Independent of ModuleBridge; it only emits source text.
let package = Package(
    name: "ModuleCodegen",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .executable(name: "generate-modules", targets: ["generate-modules"]),
    ],
    targets: [
        .target(name: "ModuleCodegenCore"),
        .executableTarget(name: "generate-modules", dependencies: ["ModuleCodegenCore"]),
        .testTarget(
            name: "ModuleCodegenCoreTests",
            dependencies: ["ModuleCodegenCore", "generate-modules"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
