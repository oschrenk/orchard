import EventKit
import Foundation

/// An event store with full access to reminders, or the `permission` error.
func reminderStore() throws -> EKEventStore {
  guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
    throw OrchardError(
      code: .permission,
      message: "orchard has no full access to Reminders.",
      hint: "Allow the app that runs orchard in System Settings > Privacy & Security > Reminders."
    )
  }
  return EKEventStore()
}

/// `orchard reminders get ID`.
func reminderJSON(id: String) throws -> Data {
  // An item loses its calendar when its store is freed, so the store stays bound until the end.
  let store = try reminderStore()
  guard let item = store.calendarItem(withIdentifier: id) as? EKReminder else {
    throw OrchardError(
      code: .notFound, message: "No reminder with ID \(id).", hint: "Run `orchard reminders find` to see IDs."
    )
  }
  let kit = try kitLists()
  let stored = try storedReminders()
  return try modelEncoder().encode(reminder(item, kit: kit, stored: stored)) + Data("\n".utf8)
}

/// One reminder in the v1 model: fields from EventKit, the rest from ReminderKit and the stores.
func reminder(_ item: EKReminder, kit: [KitList], stored: [String: StoredReminder]) -> Reminder {
  let id = item.calendarItemIdentifier
  let listID = item.calendar.calendarIdentifier
  let extra = stored[id] ?? StoredReminder()
  return Reminder(
    id: id,
    context: context(list: listID, kit: kit.first { $0.id == listID }, sections: extra.sections),
    title: item.title ?? "",
    notes: item.notes,
    url: extra.url,
    priority: Priority(stored: item.priority),
    attachments: verifiedAttachments(extra.files),
    schedule: Schedule(due: item.dueDateComponents.map(Due.init)),
    status: ReminderStatus(
      created: item.creationDate,
      modified: item.lastModifiedDate,
      completed: item.isCompleted ? item.completionDate : nil
    )
  )
}

/// The section is the first one of the list that a membership names; others are stale.
func context(list: String, kit: KitList?, sections: Set<String>) -> ReminderContext {
  ReminderContext(
    group: kit?.group.map(Ref.init),
    list: Ref(id: list),
    section: kit?.sections.first { sections.contains($0.id) }.map { Ref(id: $0.id) }
  )
}
