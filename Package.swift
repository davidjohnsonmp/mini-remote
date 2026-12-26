// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MiniRemote",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "MiniRemote", targets: ["MiniRemote"]),
        .executable(name: "MiniRemoteProbe", targets: ["MiniRemoteProbe"]),
    ],
    dependencies: [
        // Pinned to one reviewed commit (MIT licence).
        .package(url: "https://github.com/royalapplications/royalvnc.git",
                 revision: "090b96eddeee183e9fec293c5cd881d302a4349d"),
    ],
    targets: [
        .target(
            name: "MiniRemoteCore",
            dependencies: [.product(name: "RoyalVNCKit", package: "royalvnc")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "MiniRemote",
            dependencies: ["MiniRemoteCore"],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        // Command-line self-test, used by CI against a real macOS Screen Sharing server.
        .executableTarget(
            name: "MiniRemoteProbe",
            dependencies: ["MiniRemoteCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "MiniRemoteCoreTests",
            dependencies: ["MiniRemoteCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
