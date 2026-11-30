// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacInspectKit",
    platforms: [.macOS(.v12)],
    products: [
        .library(name: "MacInspectKit", targets: ["MacInspectKit"])
    ],
    targets: [
        .target(
            name: "MacInspectKit",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreWLAN"),
                .linkedFramework("Metal"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("PDFKit")
            ]
        ),
        .testTarget(
            name: "MacInspectKitTests",
            dependencies: ["MacInspectKit"],
            resources: [.copy("Fixtures")]
        )
    ],
    swiftLanguageModes: [.v6]
)
