import Foundation
@testable import orchard
import Testing

// Fixed so the fixtures hold the same offsets on every machine.
let amsterdam = TimeZone(identifier: "Europe/Amsterdam")!
let created = Date(timeIntervalSince1970: 1_796_894_100) // 2026-12-10T10:15:00+01:00
let modified = Date(timeIntervalSince1970: 1_796_972_520) // 2026-12-11T08:02:00+01:00

let open = ReminderStatus(created: created, modified: modified, completed: nil)

func due(_ day: Int, hour: Int? = nil, zone: TimeZone? = nil) -> Schedule {
  Schedule(due: Due(components: DateComponents(
    timeZone: zone, year: 2026, month: 12, day: day, hour: hour, minute: hour.map { _ in 0 }
  )))
}

let fixtures: [(String, any Encodable & Sendable)] = [
  ("reminder-all-day", Reminder(
    id: "R1", context: .init(group: Ref(id: "G1"), list: Ref(id: "L1"), section: Ref(id: "S1")),
    title: "Buy milk", notes: "2% if possible", url: "https://example.com/milk", priority: Priority(stored: 0),
    attachments: [.init(path: "/Users/me/a.png")], schedule: due(12), status: open
  )),
  ("reminder-zoned", Reminder(
    id: "R2", context: .init(group: Ref(id: "G1"), list: Ref(id: "L1"), section: nil),
    title: "Dentist", notes: "Bring the form", url: nil, priority: Priority(stored: 1),
    attachments: [], schedule: due(12, hour: 9, zone: amsterdam), status: open
  )),
  ("reminder-floating", Reminder(
    id: "R3", context: .init(group: nil, list: Ref(id: "L2"), section: Ref(id: "S2")),
    title: "Call home", notes: "", url: "https://example.com/call", priority: Priority(stored: 5),
    attachments: [], schedule: due(12, hour: 9), status: open
  )),
  ("reminder-no-due", Reminder(
    id: "R4", context: .init(group: nil, list: Ref(id: "L2"), section: nil),
    title: "Read post", notes: nil, url: "", priority: Priority(stored: 9),
    attachments: [], schedule: Schedule(due: nil),
    status: ReminderStatus(created: created, modified: modified, completed: modified)
  )),
  ("list-grouped", ReminderList(
    id: "L1", title: "Groceries", group: "G1", source: .init(id: "SRC1", title: "iCloud", type: "calDAV"),
    writable: true, isDefault: true, sections: [.init(id: "S1", title: "Dairy"), .init(id: "S3", title: "Bakery")]
  )),
  ("list-plain", ReminderList(
    id: "L2", title: "Inbox", group: nil, source: .init(id: "SRC2", title: "Default", type: "local"),
    writable: false, isDefault: false, sections: []
  )),
]

@Test(arguments: fixtures.map(\.0))
func encodesFixture(name: String) throws {
  let value = try #require(fixtures.first { $0.0 == name }?.1)
  // A resource bundle fails to codesign under the Nix toolchain, so read the file next to this source.
  let url = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures/\(name).json")
  let encoded = try modelEncoder(timeZone: amsterdam).encode(value) + Data("\n".utf8)
  let fixture = try Data(contentsOf: url)
  #expect(String(data: encoded, encoding: .utf8) == String(data: fixture, encoding: .utf8))
}

@Test(arguments: [
  (-1, Priority.none), (0, .none), (1, .high), (4, .high), (5, .medium), (6, .low), (9, .low), (10, .none),
] as [(Int, Priority)])
func priorityRanges(stored: Int, word: Priority) {
  #expect(Priority(stored: stored) == word)
}
