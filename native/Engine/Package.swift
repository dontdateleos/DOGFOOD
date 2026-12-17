// swift-tools-version:5.9
// The training engine: pure logic, no UI, no storage. Every answer it gives is checked against
// the answer files in ../../spec, which are generated from the current app.
// The data layer: StoreCore (the old app's export format, key catalog and typed views; pure
// Swift, tested on Linux), WebKitStorage (reads the old app's localStorage file with SQLite) and
// Store (SwiftData; Apple platforms only, empty elsewhere).
// AppCore: what each screen shows, worked out from the records and the Engine (pure Swift, tested
// on Linux against spec/backup-sample.json); the SwiftUI app in ../App draws it.
import PackageDescription

let package = Package(
    name: "Engine",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "Engine", targets: ["Engine"]),
        .library(name: "Store", targets: ["Store", "StoreCore", "WebKitStorage"]),
        .library(name: "AppCore", targets: ["AppCore"]),
    ],
    targets: [
        .target(name: "Engine"),
        .testTarget(name: "EngineTests", dependencies: ["Engine"]),

        .target(name: "StoreCore"),
        // SQLite's C header for Linux; Apple platforms import the SDK's SQLite3 module.
        .systemLibrary(name: "CSQLite", path: "Sources/CSQLite"),
        .target(name: "WebKitStorage", dependencies: [
            "StoreCore",
            .target(name: "CSQLite", condition: .when(platforms: [.linux])),
        ]),
        .target(name: "Store", dependencies: ["StoreCore", "WebKitStorage"]),
        .testTarget(name: "StoreCoreTests", dependencies: ["StoreCore", "WebKitStorage"]),
        .testTarget(name: "StoreTests", dependencies: ["Store", "StoreCore", "WebKitStorage"]),

        .target(name: "AppCore", dependencies: ["Engine", "StoreCore"]),
        .testTarget(name: "AppCoreTests", dependencies: ["AppCore", "Engine", "StoreCore"]),
    ]
)
