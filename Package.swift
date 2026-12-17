// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Folio",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Folio", targets: ["FolioApp"])
    ],
    targets: [
        .executableTarget(
            name: "FolioApp",
            path: "Sources/FolioApp",
            linkerSettings: [
                .linkedLibrary("sqlite3"),
                .linkedFramework("WidgetKit")
            ]
        )
    ]
)
