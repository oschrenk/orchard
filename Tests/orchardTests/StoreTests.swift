import Foundation
@testable import orchard
import Testing

@Test func membershipsSkipEntriesWithoutSection() throws {
  let json = #"""
  {"minimumSupportedVersion":20230430,"memberships":[
    {"memberID":"R1","groupID":"S1","modifiedOn":810860262.1},
    {"memberID":"R2","modifiedOn":810324123.2}
  ]}
  """#
  #expect(try memberships(Data(json.utf8)) == [Membership(memberID: "R1", groupID: "S1")])
  #expect(try memberships(nil) == [])
}

@Test func contextTakesGroupAndTheSectionOfItsList() {
  let kit = KitList(id: "L1", group: "G1", sections: [.init(id: "S1", title: "Dairy")])
  let context = context(list: "L1", kit: kit, sections: ["Stale", "S1"])
  #expect(context == ReminderContext(group: Ref(id: "G1"), list: Ref(id: "L1"), section: Ref(id: "S1")))
  let unknown = orchard.context(list: "L2", kit: nil, sections: ["S1"])
  #expect(unknown == ReminderContext(group: nil, list: Ref(id: "L2"), section: nil))
}

@Test func attachmentCountsOnlyWithMatchingSHA512() throws {
  let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  let attachments = directory.appending(path: "Account-A/Attachments")
  try FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: directory) }
  // SHA-512 of "hello".
  let sha = "9b71d224bd62f3785d96d46ad3ea3d73319bfbc2890caadae2dff72519673ca7"
    + "2323c3d99ba5c11d7c7acc6e14b8c5da0c4663475c2e5c3adef46f73bcdec043"
  try Data("hello".utf8).write(to: attachments.appending(path: "\(sha).jpeg"))
  let files = try attachmentFiles(directory)
  let path = try #require(files[sha])
  #expect(verifiedAttachments([StoredFile(sha512: sha, path: path)]) == [.init(path: path)])
  #expect(verifiedAttachments([StoredFile(sha512: String(repeating: "0", count: 128), path: path)]) == [])
  #expect(verifiedAttachments([StoredFile(sha512: sha, path: nil)]) == [])
}
