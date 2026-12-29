// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "djilink",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "djilink", targets: ["djilink"]),
        .executable(name: "DjilinkApp", targets: ["DjilinkApp"]),
    ],
    targets: [
        .target(name: "DjilinkCore"),
        .executableTarget(name: "djilink", dependencies: ["DjilinkCore"]),
        .executableTarget(name: "DjilinkApp", dependencies: ["DjilinkCore"]),
        .testTarget(name: "DjilinkCoreTests", dependencies: ["DjilinkCore"]),
    ]
)
