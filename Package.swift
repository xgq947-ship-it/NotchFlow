// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "NotchFlow",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "NotchFlow", targets: ["NotchFlow"]),
        .executable(name: "NotchFlowTestRunner", targets: ["NotchFlowTestRunner"])
    ],
    targets: [
        .target(
            name: "NotchFlowCore",
            path: "NotchFlowCore",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        .executableTarget(
            name: "NotchFlow",
            dependencies: ["NotchFlowCore"],
            path: "NotchFlow"
        ),
        .executableTarget(
            name: "NotchFlowTestRunner",
            dependencies: ["NotchFlowCore"],
            path: "Tests/NotchFlowTestRunner"
        )
    ]
)
