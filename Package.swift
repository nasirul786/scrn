// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "SCRN",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "SCRN", targets: ["SCRN"]),
    ],
    targets: [
        .target(name: "SCRNCore"),
        .executableTarget(
            name: "SCRN",
            dependencies: ["SCRNCore"],
            linkerSettings: [.linkedFramework("Carbon"), .linkedFramework("ScreenCaptureKit")]
        ),
        .testTarget(name: "SCRNCoreTests", dependencies: ["SCRNCore"]),
        .testTarget(name: "SCRNTests", dependencies: ["SCRN", "SCRNCore"]),
    ],
    swiftLanguageModes: [.v5]
)
