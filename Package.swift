// swift-tools-version: 6.0

import PackageDescription

let package = Package(
  name: "orchard",
  platforms: [
    .macOS(.v15),
  ],
  targets: [
    .systemLibrary(name: "CSQLite", pkgConfig: "sqlite3"),
    .executableTarget(name: "orchard", dependencies: ["CSQLite"]),
    .testTarget(name: "orchardTests", dependencies: ["orchard"], exclude: ["Fixtures"]),
  ]
)
