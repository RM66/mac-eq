// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MacEQCore",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .library(name: "MacEQCore", targets: ["MacEQCore"])
    ],
    targets: [
        .target(name: "MacEQCore"),
        .testTarget(name: "MacEQCoreTests", dependencies: ["MacEQCore"])
    ]
)
