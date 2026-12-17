// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PorzadekCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "PorzadekCore", targets: ["PorzadekCore"])],
    targets: [
        .target(name: "PorzadekCore"),
        .testTarget(name: "PorzadekCoreTests", dependencies: ["PorzadekCore"]),
    ]
)
