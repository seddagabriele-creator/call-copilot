// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CallCopilot",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "CallCopilot",
            path: "Sources/CallCopilot",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Speech"),
                .linkedFramework("NaturalLanguage"),
                .linkedFramework("PDFKit"),
                .linkedFramework("ScreenCaptureKit"),
            ]
        ),
    ]
)
