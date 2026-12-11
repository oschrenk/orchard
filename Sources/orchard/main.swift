import Foundation

let usage = "usage: orchard version"

switch CommandLine.arguments.dropFirst().first {
case "version":
    try FileHandle.standardOutput.write(versionJSON() + Data("\n".utf8))
default:
    FileHandle.standardError.write(Data((usage + "\n").utf8))
    exit(64)
}
