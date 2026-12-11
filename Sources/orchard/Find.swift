import EventKit
import Foundation

/// The filters of `orchard reminders find`, checked before any store is opened.
struct FindFilter {
  var list: String?
  var text: String?
  var limit: Int?
  var dueBefore: Date?

  init(_ invocation: Invocation, timeZone: TimeZone = .current) throws {
    let path = ["reminders", "find"]
    list = invocation.options["--list"]
    text = invocation.options["--text"]
    if let value = invocation.options["--limit"] {
      guard let limit = Int(value), limit >= 0 else {
        throw usageError("`--limit` needs a whole number of 0 or more, not `\(value)`.", help: path)
      }
      self.limit = limit
    }
    if let value = invocation.options["--due-before"] {
      guard let date = parseDate(value, in: timeZone) else {
        throw usageError("`--due-before` needs a date such as 2026-12-31, not `\(value)`.", help: path)
      }
      dueBefore = date
    }
  }

  /// Title and notes match without regard to case.
  func matches(title: String?, notes: String?) -> Bool {
    guard let text else { return true }
    return [title, notes].contains { $0?.localizedCaseInsensitiveContains(text) == true }
  }

  /// Without `--due-before` every reminder passes; with it, only one due strictly before that date.
  func isDue(_ due: DateComponents?, in timeZone: TimeZone = .current) -> Bool {
    guard let dueBefore else { return true }
    guard let instant = due.flatMap({ dueInstant($0, in: timeZone) }) else { return false }
    return instant < dueBefore
  }
}

/// `orchard reminders find`.
func findJSON(_ invocation: Invocation) throws -> Data {
  let filter = try FindFilter(invocation)
  // An item loses its calendar when its store is freed, so the store stays bound until the end.
  let store = try reminderStore()
  var calendars: [EKCalendar]?
  if let id = filter.list {
    guard let calendar = store.calendar(withIdentifier: id),
          calendar.allowedEntityTypes.contains(.reminder)
    else {
      throw OrchardError(
        code: .notFound, message: "No reminder list with ID \(id).", hint: "Run `orchard reminders lists` to see IDs."
      )
    }
    calendars = [calendar]
  }
  let items = try openReminders(store, calendars: calendars).filter { item in
    filter.matches(title: item.title, notes: item.notes) && filter.isDue(item.dueDateComponents)
  }
  let kit = try kitLists()
  let stored = try storedReminders()
  let found = ordered(items.map { reminder($0, kit: kit, stored: stored) }, kit: kit)
  return try modelEncoder().encode(Array(found.prefix(filter.limit ?? found.count))) + Data("\n".utf8)
}

private func openReminders(_ store: EKEventStore, calendars: [EKCalendar]?) throws -> [EKReminder] {
  let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: calendars)
  let done = DispatchSemaphore(value: 0)
  nonisolated(unsafe) var result: [EKReminder]?
  store.fetchReminders(matching: predicate) { reminders in
    result = reminders
    done.signal()
  }
  done.wait()
  guard let result else {
    throw OrchardError(code: .failed, message: "EventKit returned no reminders.", hint: nil)
  }
  return result
}

/// Reminders in the order Reminders.app shows them: lists in `kit` order, then sections in list order,
/// then the manual order. Reminders without a section come first. Anything `kit` does not know comes last.
func ordered(_ reminders: [Reminder], kit: [KitList]) -> [Reminder] {
  let lists = Dictionary(kit.enumerated().map { ($1.id, $0) }) { first, _ in first }
  let keyed = reminders.enumerated().map { offset, reminder in
    let listIndex = lists[reminder.context.list.id]
    let list = listIndex.map { kit[$0] }
    let section = reminder.context.section.map { section in
      list?.sections.firstIndex { $0.id == section.id } ?? Int.max
    } ?? -1
    let manual = list?.order.firstIndex(of: reminder.id) ?? Int.max
    return ([listIndex ?? kit.count, section, manual, offset], reminder)
  }
  return keyed.sorted { $0.0.lexicographicallyPrecedes($1.0) }.map(\.1)
}

/// The instant a due date stands for: an all-day date at the start of its day, a floating time in `timeZone`.
func dueInstant(_ components: DateComponents, in timeZone: TimeZone = .current) -> Date? {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = components.timeZone ?? timeZone
  var day = components
  day.timeZone = nil
  if components.hour == nil {
    day = DateComponents(year: components.year, month: components.month, day: components.day)
  }
  return calendar.date(from: day)
}

/// Every form `schedule.due` prints, plus `2026-12-12T09:00`; a form without an offset is in `timeZone`.
func parseDate(_ text: String, in timeZone: TimeZone = .current) -> Date? {
  let instant = text.split(separator: "[", maxSplits: 1).first.map(String.init) ?? text
  if let date = ISO8601DateFormatter().date(from: instant) {
    return date
  }
  let formatter = DateFormatter()
  formatter.locale = Locale(identifier: "en_US_POSIX")
  formatter.timeZone = timeZone
  for format in ["yyyy-MM-dd", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd'T'HH:mm:ss"] {
    formatter.dateFormat = format
    if let date = formatter.date(from: text) {
      return date
    }
  }
  return nil
}
