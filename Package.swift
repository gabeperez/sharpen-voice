// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SharpenVoice",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "SharpenVoice", targets: ["SharpenVoice"])
    ],
    targets: [
        .executableTarget(
            name: "SharpenVoice",
            path: "Sources/SharpenVoice",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Security")
            ]
        ),
        .testTarget(
            name: "SharpenVoiceTests",
            dependencies: ["SharpenVoice"],
            path: "Tests/SharpenVoiceTests"
        )
    ]
)
