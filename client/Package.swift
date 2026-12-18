// swift-tools-version: 5.9
import PackageDescription

let package = Package(name: "PokeCubeProtocol", platforms: [.macOS(.v13), .iOS(.v16)],
    products: [.library(name: "PokeCubeProtocol", targets: ["PokeCubeProtocol"])],
    targets: [.target(name: "Platform", linkerSettings: [.linkedLibrary("z")]),
              .target(name: "PokeCubeProtocol", dependencies: ["Platform"]),
              .testTarget(name: "PokeCubeProtocolTests", dependencies: ["PokeCubeProtocol"])])
