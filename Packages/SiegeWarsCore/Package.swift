// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SiegeWarsCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v13)
    ],
    products: [
        .library(name: "SiegeWarsCore", targets: ["SiegeWarsCore"])
    ],
    targets: [
        .target(
            name: "SiegeWarsCore",
            path: "Sources/SiegeWarsCore"
        ),
        .testTarget(
            name: "SiegeWarsCoreTests",
            dependencies: ["SiegeWarsCore"],
            path: "Tests/SiegeWarsCoreTests"
        )
    ]
)
