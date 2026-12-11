import EventKit
import Foundation

/// `orchard reminders lists`: EventKit lists with the group and sections from ReminderKit.
func listsJSON() throws -> Data {
  guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
    throw OrchardError(
      code: .permission,
      message: "orchard has no full access to Reminders.",
      hint: "Allow the app that runs orchard in System Settings > Privacy & Security > Reminders."
    )
  }
  let store = EKEventStore()
  let defaultID = store.defaultCalendarForNewReminders()?.calendarIdentifier
  let lists = try store.calendars(for: .reminder).map { calendar in
    ReminderList(
      id: calendar.calendarIdentifier,
      title: calendar.title,
      group: nil,
      source: ReminderList.Source(
        id: calendar.source.sourceIdentifier,
        title: calendar.source.title,
        type: sourceType(calendar.source.sourceType)
      ),
      writable: calendar.allowsContentModifications,
      isDefault: calendar.calendarIdentifier == defaultID,
      sections: []
    )
  }
  return try modelEncoder().encode(merge(lists, kitLists())) + Data("\n".utf8)
}

/// Adds group and sections, in the order of `kit`; a list that ReminderKit does not know comes last, as is.
func merge(_ lists: [ReminderList], _ kit: [KitList]) -> [ReminderList] {
  let rank = Dictionary(kit.enumerated().map { ($1.id, $0) }) { first, _ in first }
  return lists.enumerated().map { offset, list in
    let index = rank[list.id]
    let extra = index.map { kit[$0] }
    return (index ?? kit.count + offset, ReminderList(
      id: list.id, title: list.title, group: extra?.group, source: list.source,
      writable: list.writable, isDefault: list.isDefault, sections: extra?.sections ?? []
    ))
  }
  .sorted { $0.0 < $1.0 }
  .map(\.1)
}

func sourceType(_ type: EKSourceType) -> String {
  switch type {
  case .local: "local"
  case .exchange: "exchange"
  case .calDAV: "calDAV"
  case .mobileMe: "mobileMe"
  case .subscribed: "subscribed"
  case .birthdays: "birthdays"
  @unknown default: "unknown"
  }
}
