// swift-tools-version: 6.2
import PackageDescription

// Modellvågen: jämför hur AI-modeller i molnet och på datorn analyserar samma
// dokument. VagKarna är logiken utan gränssnitt, och den som testerna prövar.
// Appen byggs med scripts/bygg-app.sh.
let package = Package(
    name: "Modellvagen",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Modellvagen", targets: ["Modellvagen"]),
    ],
    targets: [
        .target(
            name: "VagKarna",
            path: "Sources/VagKarna",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "Modellvagen",
            dependencies: ["VagKarna"],
            path: "Sources/Modellvagen",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "VagKarnaTests",
            dependencies: ["VagKarna"],
            path: "Tests/VagKarnaTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
