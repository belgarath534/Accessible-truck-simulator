// swift-tools-version:5.9
import PackageDescription

// SimBridge: the iPhone game's SimCore, built as WebAssembly for the Windows version.
// Build: swift build --swift-sdk 6.0.3-RELEASE-wasm32-unknown-wasi -c release (see scripts/build-wasm.sh).
let package = Package(
    name: "SimBridge",
    dependencies: [.package(path: "../../Packages/SimCore")],
    targets: [
        .executableTarget(
            name: "SimBridge",
            dependencies: [.product(name: "SimCore", package: "SimCore")],
            linkerSettings: [.unsafeFlags(["-Xclang-linker", "-mexec-model=reactor",
                                           "-Xlinker", "--export=bridge_alloc", "-Xlinker", "--export=bridge_call",
                                           "-Xlinker", "--export=bridge_result_len"])]
        ),
    ]
)
