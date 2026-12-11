// swift-tools-version: 6.0

import PackageDescription

let package = Package(
  name: "orchard",
  platforms: [
    .macOS(.v15),
  ],
  targets: [
    .executableTarget(name: "orchard"),
    .testTarget(name: "orchardTests", dependencies: ["orchard"], exclude: ["Fixtures"]),
  ]
)
