// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "MacWinShell",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "MacWinShell", targets: ["MacWinShell"])
    ],
    targets: [
        .executableTarget(
            name: "MacWinShell",
            path: "Sources/MacWinShell",
            linkerSettings: [
                .linkedFramework("GameController"),
                .linkedFramework("CoreHaptics"),
                .linkedFramework("AppKit")
            ]
        )
    ]
)
