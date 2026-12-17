// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Sym", platforms: [.macOS(.v13)],
  dependencies: [.package(path: "../Core")],
  targets: [.executableTarget(name: "Sym", dependencies: [.product(name: "PorzadekCore", package: "Core")])])
