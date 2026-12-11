import Foundation
@testable import orchard
import Testing

@Test(arguments: ["2026-12-12", "2026-12-12T09:00:00", "2026-12-12T09:00:00+01:00[Europe/Amsterdam]"])
func dueReadsBackEveryFormThatGetPrints(text: String) throws {
  let components = try #require(parseDue(text, in: amsterdam))
  #expect(try Due(components: components).string() == text)
}

@Test func dueWithoutSecondsIsTimedInTheGivenZone() throws {
  let components = try #require(parseDue("2026-12-12T09:00", in: amsterdam))
  #expect(try Due(components: components).string() == "2026-12-12T09:00:00+01:00[Europe/Amsterdam]")
}

@Test(arguments: ["2026-12-12T09:00:00+01:00", "2026-12-12T09:00:00+01:00[Nowhere/Zone]", "12.12.2026"])
func dueRejectsOtherForms(text: String) {
  #expect(parseDue(text, in: amsterdam) == nil)
}

@Test func editKeepsAbsentFlagsAndClearsEmptyOnes() throws {
  let now = Date(timeIntervalSince1970: 0)
  let edit = try ReminderEdit(
    Invocation(options: ["--notes": "", "--url": "", "--due": "", "--completed": "", "--priority": "low"]),
    path: ["reminders", "update"], timeZone: amsterdam, now: now
  )
  #expect(edit.title == nil && edit.list == nil)
  #expect(edit.notes == .some(nil) && edit.url == .some(nil) && edit.due == .some(nil))
  #expect(edit.completed == .some(nil))
  #expect(edit.priority == .low)
  let done = try ReminderEdit(Invocation(options: ["--completed": "now"]), path: [], now: now)
  #expect(done.completed == .some(now))
  #expect(done.notes == nil && done.url == nil && done.due == nil)
}

@Test(arguments: [(Priority.none, 0), (.low, 9), (.medium, 5), (.high, 1)] as [(Priority, Int)])
func priorityWritesTheNumberThatReadsBackAsTheSameWord(priority: Priority, stored: Int) {
  #expect(priority.stored == stored)
  #expect(Priority(stored: stored) == priority)
}

@Test func sectionFlagKeepsAbsentAndClearsEmpty() throws {
  #expect(try ReminderEdit(Invocation(), path: []).section == nil)
  #expect(try ReminderEdit(Invocation(options: ["--section": ""]), path: []).section == .some(nil))
  #expect(try ReminderEdit(Invocation(options: ["--section": "S1"]), path: []).section == "S1")
}

@Test func sectionMustBelongToTheTargetList() throws {
  let lists = [
    KitList(id: "L1", group: nil, sections: [.init(id: "S1", title: "One")]),
    KitList(id: "L2", group: nil, sections: [.init(id: "S3", title: "Three")]),
  ]
  try checkSection("S1", list: "L1", in: lists, path: [])
  try checkSection(.some(nil), list: "L1", in: lists, path: [])
  for (section, list) in [("S3", "L1"), ("S1", "L3"), ("DELETED", "L1")] {
    #expect { try checkSection(section, list: list, in: lists, path: []) } throws: {
      ($0 as? OrchardError)?.code == .usage
    }
  }
}
