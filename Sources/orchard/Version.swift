import Foundation

/// `flake.nix` reads the version from this line.
let version = "0.1.0"

struct VersionOutput: Encodable {
  let version: String
}

func versionJSON() throws -> Data {
  try JSONEncoder().encode(VersionOutput(version: version))
}
