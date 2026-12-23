// swift-tools-version: 6.0
import Foundation
import PackageDescription

// scripts/swift.sh sets this for tests, so they do not wait for the app to compile.
let coreOnly = ProcessInfo.processInfo.environment["ALMANAK_CORE_ONLY"] != nil

var targets: [Target] = [
    .target(name: "AlmanakCore"),
    .testTarget(name: "AlmanakCoreTests", dependencies: ["AlmanakCore"]),
]
if !coreOnly {
    targets.append(.executableTarget(
        name: "Almanak",
        dependencies: ["AlmanakCore"],
        path: "Sources",
        // The iPhone app and the widgets are built by Almanak.xcodeproj.
        exclude: ["AlmanakCore", "iPhone", "Widgets"],
        sources: ["Almanak", "Shared", "AppShared"],
        swiftSettings: [.swiftLanguageMode(.v5)]
    ))
}

let package = Package(
    name: "Almanak",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [.library(name: "AlmanakCore", targets: ["AlmanakCore"])],
    targets: targets
)
