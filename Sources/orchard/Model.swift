import Foundation

/// A reference to a list, group or section by its plain string ID.
struct Ref: Encodable, Equatable {
  let id: String
}

/// Where a reminder lives; `group` and `section` are `nil` when absent.
struct ReminderContext: Encodable, Equatable {
  let group: Ref?
  let list: Ref
  let section: Ref?

  private enum CodingKeys: String, CodingKey { case group, list, section }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(group, forKey: .group)
    try container.encode(list, forKey: .list)
    try container.encode(section, forKey: .section)
  }
}

struct Schedule: Encodable, Equatable {
  let due: Due?

  private enum CodingKeys: String, CodingKey { case due }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(due, forKey: .due)
  }
}

struct ReminderStatus: Encodable, Equatable {
  let created: Date?
  let modified: Date?
  /// `nil` while the reminder is open.
  let completed: Date?

  private enum CodingKeys: String, CodingKey { case created, modified, completed }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(created, forKey: .created)
    try container.encode(modified, forKey: .modified)
    try container.encode(completed, forKey: .completed)
  }
}

/// A reminder in the v1 model. Every key is always present; an empty value encodes as `null`.
struct Reminder: Encodable, Equatable {
  struct Attachment: Encodable, Equatable {
    let path: String
  }

  let id: String
  let context: ReminderContext
  let title: String
  let notes: String?
  let url: String?
  let priority: Priority
  let attachments: [Attachment]
  let schedule: Schedule
  let status: ReminderStatus

  private enum CodingKeys: String, CodingKey {
    case id, context, title, notes, url, priority, attachments, schedule, status
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(id, forKey: .id)
    try container.encode(context, forKey: .context)
    try container.encode(title, forKey: .title)
    try container.encode(notes.nilIfEmpty, forKey: .notes)
    try container.encode(url.nilIfEmpty, forKey: .url)
    try container.encode(priority, forKey: .priority)
    try container.encode(attachments, forKey: .attachments)
    try container.encode(schedule, forKey: .schedule)
    try container.encode(status, forKey: .status)
  }
}

/// A priority word, read from the stored number by RFC 5545 ranges.
enum Priority: String, Encodable {
  case none, low, medium, high

  /// The number that Reminders.app writes for this word.
  var stored: Int {
    switch self {
    case .none: 0
    case .low: 9
    case .medium: 5
    case .high: 1
    }
  }

  /// 0 none, 1-4 high, 5 medium, 6-9 low. A number outside 0-9 reads as none.
  init(stored: Int) {
    switch stored {
    case 1 ... 4: self = .high
    case 5: self = .medium
    case 6 ... 9: self = .low
    default: self = .none
    }
  }
}

/// A due date as EventKit stores it: no hour is all-day, no time zone is floating.
struct Due: Encodable, Equatable {
  let components: DateComponents

  /// `2026-12-12`, `2026-12-12T09:00:00+01:00[Europe/Amsterdam]` or `2026-12-12T09:00:00`.
  func string() throws -> String {
    let day = String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    guard let hour = components.hour else { return day }
    let time = String(format: "%02d:%02d:%02d", hour, components.minute ?? 0, components.second ?? 0)
    guard let timeZone = components.timeZone else { return "\(day)T\(time)" }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    guard let date = calendar.date(from: components) else {
      throw EncodingError.invalidValue(components, .init(codingPath: [], debugDescription: "Invalid due date."))
    }
    return timestamp(date, in: timeZone) + "[\(timeZone.identifier)]"
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(string())
  }
}

/// A reminder list in the v1 model, as `orchard reminders lists` prints it.
struct ReminderList: Encodable, Equatable {
  struct Source: Encodable, Equatable {
    let id: String
    let title: String
    let type: String
  }

  struct Section: Encodable, Equatable {
    let id: String
    let title: String
  }

  let id: String
  let title: String
  /// The group's ID, or `nil` when the list is in no group.
  let group: String?
  let source: Source
  let writable: Bool
  let isDefault: Bool
  /// In the order Reminders.app shows them.
  let sections: [Section]

  private enum CodingKeys: String, CodingKey {
    case id, title, group, source, writable, isDefault = "default", sections
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(id, forKey: .id)
    try container.encode(title, forKey: .title)
    try container.encode(group, forKey: .group)
    try container.encode(source, forKey: .source)
    try container.encode(writable, forKey: .writable)
    try container.encode(isDefault, forKey: .isDefault)
    try container.encode(sections, forKey: .sections)
  }
}

/// RFC 3339 with the offset of `timeZone`, such as `2026-12-10T10:15:00+01:00`.
func timestamp(_ date: Date, in timeZone: TimeZone) -> String {
  let formatter = ISO8601DateFormatter()
  formatter.timeZone = timeZone
  return formatter.string(from: date)
}

/// The encoder for model output; dates print in `timeZone`.
func modelEncoder(timeZone: TimeZone = .current) -> JSONEncoder {
  let encoder = JSONEncoder()
  encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
  encoder.dateEncodingStrategy = .custom { date, encoder in
    var container = encoder.singleValueContainer()
    try container.encode(timestamp(date, in: timeZone))
  }
  return encoder
}

private extension String? {
  var nilIfEmpty: String? {
    self?.isEmpty == true ? nil : self
  }
}
