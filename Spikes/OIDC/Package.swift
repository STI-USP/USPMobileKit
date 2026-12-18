// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "OIDCSpike",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [.library(name: "OIDCSpike", targets: ["OIDCSpike"])],
    dependencies: [
        .package(name: "USPMobileKit", path: "../.."),
        .package(url: "https://github.com/openid/AppAuth-iOS.git", exact: "3.1.0")
    ],
    targets: [
        .target(name: "OIDCSpike", dependencies: [
            .product(name: "USPAuthKit", package: "USPMobileKit"),
            .product(name: "AppAuth", package: "AppAuth-iOS", condition: .when(platforms: [.iOS]))
        ], swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "OIDCSpikeTests", dependencies: ["OIDCSpike"])
    ]
)
