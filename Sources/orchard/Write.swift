import EventKit
import Foundation

/// The flags of `add` and `update`, checked before any store is opened.
/// For the double optionals, `nil` keeps the field and `.some(nil)` clears it.
struct ReminderEdit: Equatable {
  var title: String?
  var list: String?
  var notes: String??
  var url: URL??
  var priority: Priority?
  var due: DateComponents??
  var completed: Date??
  var section: String??

  init(_ invocation: Invocation, path: [String], timeZone: TimeZone = .current, now: Date = Date()) throws {
    /// `nil` when the flag is absent; a usage error when `parse` rejects its value.
    func value<T>(_ name: String, _ hint: String, _ parse: (String) -> T?) throws -> T? {
      guard let text = invocation.options[name] else { return nil }
      guard let parsed = parse(text) else {
        throw usageError("`\(name)` needs \(hint), not `\(text)`.", help: path)
      }
      return parsed
    }
    title = try value("--title", "a title that is not empty") { $0.isEmpty ? nil : $0 }
    list = try value("--list", "a list ID") { $0.isEmpty ? nil : $0 }
    notes = invocation.options["--notes"].map { $0.isEmpty ? nil : $0 }
    section = invocation.options["--section"].map { $0.isEmpty ? nil : $0 }
    url = try value("--url", "a URL such as https://example.com, or \"\" to remove it") { text -> URL?? in
      text.isEmpty ? .some(nil) : URL(string: text).flatMap { $0.scheme == nil ? nil : $0 }.map(Optional.some)
    }
    priority = try value("--priority", "none, low, medium or high", Priority.init(rawValue:))
    let dueHint = "a date such as 2026-12-12 or 2026-12-12T09:00, or \"\" to remove it"
    due = try value("--due", dueHint) { text -> DateComponents?? in
      text.isEmpty ? .some(nil) : parseDue(text, in: timeZone).map(Optional.some)
    }
    completed = try value("--completed", "now, a date such as 2026-12-10, or \"\" to reopen") { text -> Date?? in
      text.isEmpty ? .some(nil) : text == "now" ? now : parseDate(text, in: timeZone).map(Optional.some)
    }
  }
}

/// A `--due` value as EventKit stores it: a date is all-day, `T09:00` is in `timeZone`,
/// `T09:00:00` is floating, and an offset with a zone in brackets keeps that zone.
func parseDue(_ text: String, in timeZone: TimeZone = .current) -> DateComponents? {
  guard let date = parseDate(text, in: timeZone) else { return nil }
  let parts = text.split(separator: "[", maxSplits: 1)
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = timeZone
  var fields: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
  var zone: TimeZone?
  if parts.count == 2 {
    guard parts[1].hasSuffix("]"), let named = TimeZone(identifier: String(parts[1].dropLast())) else { return nil }
    calendar.timeZone = named
    zone = named
  } else {
    switch text.count {
    case 10: fields = [.year, .month, .day]
    case 16: fields = [.year, .month, .day, .hour, .minute]
      zone = timeZone
    case 19: break
    default: return nil // An offset without a zone name is not a form that `schedule.due` prints.
    }
  }
  var components = calendar.dateComponents(fields, from: date)
  components.timeZone = zone
  return components
}

/// A usage error unless `section` is `nil`, `.some(nil)` or a section of the list `list` in `lists`.
func checkSection(_ section: String??, list: String?, in lists: [KitList], path: [String]) throws {
  guard case let .some(id?) = section else { return }
  guard lists.first(where: { $0.id == list })?.sections.contains(where: { $0.id == id }) == true else {
    throw usageError(
      "`--section` needs a section of the reminder's list, not `\(id)`. Run `orchard reminders lists` to see IDs.",
      help: path
    )
  }
}

/// `orchard reminders add`.
func addJSON(_ invocation: Invocation) throws -> Data {
  let path = ["reminders", "add"]
  let edit = try ReminderEdit(invocation, path: path)
  guard edit.title != nil else { throw usageError("`\(commandLine(path))` needs `--title`.", help: path) }
  let store = try reminderStore()
  guard let list = edit.list ?? store.defaultCalendarForNewReminders()?.calendarIdentifier else {
    throw usageError("There is no default list. Pass `--list`.", help: path)
  }
  if edit.section != nil {
    try checkSection(edit.section, list: list, in: kitLists(), path: path)
  }
  return try reminderJSON(id: kitSave(edit, reminder: nil, list: list))
}

/// `orchard reminders update ID`.
func updateJSON(_ invocation: Invocation) throws -> Data {
  let path = ["reminders", "update"]
  let edit = try ReminderEdit(invocation, path: path)
  let id = invocation.arguments[0]
  let store = try reminderStore()
  var list = edit.list
  if edit.section != nil {
    list = list ?? (store.calendarItem(withIdentifier: id) as? EKReminder)?.calendar?.calendarIdentifier
    if list != nil {
      try checkSection(edit.section, list: list, in: kitLists(), path: path)
    }
  }
  return try reminderJSON(id: kitSave(edit, reminder: id, list: list))
}
