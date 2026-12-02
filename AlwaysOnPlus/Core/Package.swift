// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AlwaysOnCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "AlwaysOnCore", targets: ["AlwaysOnCore"])],
    targets: [
        .target(name: "AlwaysOnCore"),
        .testTarget(name: "AlwaysOnCoreTests", dependencies: ["AlwaysOnCore"])
    ]
)
