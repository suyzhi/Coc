// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Coc",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Coc", targets: ["Coc"]),
        .library(name: "CocCore", targets: ["CocCore"]),
        .library(name: "CocServices", targets: ["CocServices"]),
        .library(name: "CocSystem", targets: ["CocSystem"]),
        .library(name: "CocUI", targets: ["CocUI"]),
    ],
    targets: [
        .target(
            name: "CocCore",
            path: "Sources/CocCore",
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("NaturalLanguage"),
            ]
        ),
        .target(
            name: "CocServices",
            dependencies: ["CocCore"],
            path: "Sources/CocServices"
        ),
        .target(
            name: "CocSystem",
            dependencies: ["CocCore"],
            path: "Sources/CocSystem",
            linkerSettings: [
                .linkedFramework("Carbon"),
                .linkedFramework("Vision"),
                .linkedFramework("AVFoundation"),
            ]
        ),
        .target(
            name: "CocUI",
            dependencies: ["CocCore", "CocServices", "CocSystem"],
            path: "Sources/CocUI",
            linkerSettings: [
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .executableTarget(
            name: "Coc",
            dependencies: ["CocCore", "CocServices", "CocSystem", "CocUI"],
            path: "Sources/Coc"
        ),
        .testTarget(
            name: "CocTests",
            dependencies: ["CocCore", "CocServices", "CocSystem"],
            path: "Tests/CocTests"
        ),
    ]
)
