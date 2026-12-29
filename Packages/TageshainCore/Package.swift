// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TageshainCore",
    defaultLocalization: "de",
    platforms: [.iOS("26.0"), .macOS(.v14)],
    products: [.library(name: "TageshainCore", targets: ["TageshainCore"])],
    targets: [
        .target(name: "TageshainCore"),
        .testTarget(name: "TageshainCoreTests", dependencies: ["TageshainCore"], resources: [.copy("Fixtures")])
    ]
)
