// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FinderNewFileCore",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "FinderNewFileCore",
            targets: ["FinderNewFileCore"]
        ),
    ],
    targets: [
        .target(
            name: "FinderNewFileCore",
            path: "Sources/FinderNewFileCore"
        ),
        .testTarget(
            name: "FinderNewFileCoreTests",
            dependencies: ["FinderNewFileCore"],
            path: "Tests/FinderNewFileCoreTests"
        ),
    ]
)
