// swift-tools-version: 5.9
import PackageDescription

let package = Package(name: "PokeCubeProtocol", platforms: [.macOS(.v13), .iOS(.v16)],
    products: [.library(name: "PokeCubeProtocol", targets: ["PokeCubeProtocol"]),
               .library(name: "PokeCubeAuth", targets: ["PokeCubeAuth"]),
               .executable(name: "pokecube-login", targets: ["PokeCubeLogin"]),
               .executable(name: "pokecube-join", targets: ["PokeCubeJoin"])],
    targets: [.target(name: "Platform", linkerSettings: [.linkedLibrary("z")]),
              .target(name: "PokeCubeProtocol", dependencies: ["Platform"]),
              .target(name: "PokeCubeAuth"),
              .executableTarget(name: "PokeCubeLogin", dependencies: ["PokeCubeAuth"]),
              .executableTarget(name: "PokeCubeJoin", dependencies: ["PokeCubeAuth", "PokeCubeProtocol"]),
              .testTarget(name: "PokeCubeAuthTests", dependencies: ["PokeCubeAuth"]),
              .testTarget(name: "PokeCubeProtocolTests", dependencies: ["PokeCubeProtocol"])])
