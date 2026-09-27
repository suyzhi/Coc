// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Coc",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Coc",
            path: "Sources/Coc",
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("Vision"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("NaturalLanguage"),
                .linkedFramework("ServiceManagement"),
            ]
        )
    ]
)
