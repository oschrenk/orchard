import Foundation

/// The JSON error protocol: one JSON line on stderr, and an exit code per `code`.
struct OrchardError: Error, Equatable, Encodable {
  enum Code: String, Encodable {
    case usage, notFound, permission, failed

    var exitCode: Int32 {
      switch self {
      case .failed: 1
      case .usage: 2
      case .notFound: 3
      case .permission: 4
      }
    }
  }

  let code: Code
  let message: String
  /// The next action, or `nil`; it encodes as `null`, never as a missing key.
  let hint: String?

  private enum CodingKeys: String, CodingKey { case code, message, hint }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(code, forKey: .code)
    try container.encode(message, forKey: .message)
    try container.encode(hint, forKey: .hint)
  }

  func jsonLine() -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    // A struct of three strings always encodes.
    return ((try? encoder.encode(self)) ?? Data()) + Data("\n".utf8)
  }
}
