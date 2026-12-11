import Foundation
@testable import orchard
import Testing

@Test func versionPrintsJSON() throws {
  let object = try JSONSerialization.jsonObject(with: versionJSON()) as? [String: String]
  #expect(object == ["version": version])
}
