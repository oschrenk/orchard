import Foundation
@testable import orchard
import Testing

func item(_ id: String, list: String, section: String? = nil) -> Reminder {
  Reminder(
    id: id, context: .init(group: nil, list: Ref(id: list), section: section.map(Ref.init)),
    title: id, notes: nil, url: nil, priority: .none, attachments: [], schedule: Schedule(due: nil), status: open
  )
}

@Test func orderFollowsListsThenSectionsThenManualOrder() {
  let kit = [
    KitList(id: "L2", group: nil, sections: [.init(id: "S1", title: "A"), .init(id: "S2", title: "B")],
            order: ["R5", "R2", "R4", "R3"]),
    KitList(id: "L1", group: nil, sections: [], order: ["R1"]),
  ]
  let reminders = [
    item("R1", list: "L1"), item("R2", list: "L2", section: "S2"), item("R3", list: "L2"),
    item("R4", list: "L2", section: "S1"), item("R5", list: "L2", section: "S2"),
    item("R6", list: "Unknown"), item("R7", list: "L2"),
  ]
  #expect(ordered(reminders, kit: kit).map(\.id) == ["R3", "R7", "R4", "R5", "R2", "R1", "R6"])
}

@Test func dueBeforeCountsAllDayAtStartOfDayAndFloatingAsLocal() throws {
  let filter = try FindFilter(Invocation(options: ["--due-before": "2026-12-12T09:00"]), timeZone: amsterdam)
  let allDay = DateComponents(year: 2026, month: 12, day: 12)
  let floating = DateComponents(year: 2026, month: 12, day: 12, hour: 9, minute: 0)
  let earlier = DateComponents(timeZone: TimeZone(identifier: "UTC"), year: 2026, month: 12, day: 12, hour: 7)
  #expect(filter.isDue(allDay, in: amsterdam))
  #expect(!filter.isDue(floating, in: amsterdam))
  #expect(filter.isDue(earlier, in: amsterdam))
  #expect(!filter.isDue(nil, in: amsterdam))
}

@Test(arguments: [
  ("2026-12-12", "2026-12-11T23:00:00Z"),
  ("2026-12-12T09:00", "2026-12-12T08:00:00Z"),
  ("2026-12-12T09:00:00", "2026-12-12T08:00:00Z"),
  ("2026-12-12T09:00:00-06:00", "2026-12-12T15:00:00Z"),
  ("2026-12-12T09:00:00+01:00[Europe/Amsterdam]", "2026-12-12T08:00:00Z"),
])
func parseDateTakesEveryDueForm(text: String, expected: String) {
  #expect(parseDate(text, in: amsterdam) == ISO8601DateFormatter().date(from: expected))
}

@Test(arguments: ["", "12/12/2026", "2026-12-12T09", "2026-12-12 junk"])
func parseDateRejects(text: String) {
  #expect(parseDate(text, in: amsterdam) == nil)
}

@Test func textMatchesTitleOrNotesWithoutCase() throws {
  let filter = try FindFilter(Invocation(options: ["--text": "Bauer"]))
  #expect(filter.matches(title: "bauer.codes", notes: nil))
  #expect(filter.matches(title: "x", notes: "see BAUER"))
  #expect(!filter.matches(title: "x", notes: nil))
}
