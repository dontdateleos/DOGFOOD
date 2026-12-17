// swift-tools-version:5.9
// The training engine: pure logic, no UI, no storage. Every answer it gives is checked against
// the answer files in ../../spec, which are generated from the current app.
import PackageDescription

let package = Package(
    name: "Engine",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "Engine", targets: ["Engine"])],
    targets: [
        .target(name: "Engine"),
        .testTarget(name: "EngineTests", dependencies: ["Engine"]),
    ]
)
