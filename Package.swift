// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "POE2CopyProbe",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "POE2CopyProbe", targets: ["POE2CopyProbe"])
    ],
    targets: [
        .executableTarget(
            name: "POE2CopyProbe",
            path: "Sources/POE2CopyProbe",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("CoreGraphics")
            ]
        )
    ]
)
