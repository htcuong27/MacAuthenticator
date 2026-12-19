// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacAuthenticator",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "MacAuthenticatorCore",
            targets: ["MacAuthenticatorCore"]
        ),
        .executable(
            name: "MacAuthenticator",
            targets: ["MacAuthenticator"]
        )
    ],
    targets: [
        .target(
            name: "MacAuthenticatorCore"
        ),
        .executableTarget(
            name: "MacAuthenticator",
            dependencies: ["MacAuthenticatorCore"]
        ),
        .testTarget(
            name: "MacAuthenticatorCoreTests",
            dependencies: ["MacAuthenticatorCore"]
        )
    ]
)
