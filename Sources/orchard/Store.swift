import CryptoKit
import CSQLite
import Foundation

/// What only the Reminders SQLite stores hold about one reminder.
struct StoredReminder: Equatable {
  /// The first URL attachment, which Reminders.app shows as the URL.
  var url: String?
  var files: [StoredFile] = []
  /// Every section ID that a list records for this reminder; stale IDs are possible.
  var sections: Set<String> = []
}

/// A file attachment: its recorded SHA-512 and the file that has that name, if any.
struct StoredFile: Equatable {
  let sha512: String
  let path: String?
}

private let containerPath = "Library/Group Containers/group.com.apple.reminders/Container_v1"

private let storePermission = OrchardError(
  code: .permission,
  message: "orchard cannot read the Reminders database.",
  hint: "Allow the app that runs orchard in System Settings > Privacy & Security > Full Disk Access."
)

/// URLs, file attachments and section memberships from every `Data-*.sqlite` store, by reminder ID.
func storedReminders() throws -> [String: StoredReminder] {
  let container = FileManager.default.homeDirectoryForCurrentUser.appending(path: containerPath)
  let files = try attachmentFiles(container.appending(path: "Files"))
  let storesURL = container.appending(path: "Stores")
  guard let names = try? FileManager.default.contentsOfDirectory(atPath: storesURL.path) else {
    throw storePermission
  }
  var result: [String: StoredReminder] = [:]
  for name in names.sorted() where name.hasPrefix("Data-") && name.hasSuffix(".sqlite") {
    let database = try Database(storesURL.appending(path: name))
    // Attachments point at their reminder through one of several relationship columns.
    try database.rows("""
    SELECT r.ZCKIDENTIFIER, o.ZURL, o.ZSHA512SUM FROM ZREMCDOBJECT o
    JOIN ZREMCDREMINDER r ON r.Z_PK = coalesce(o.ZREMINDER, o.ZREMINDER1, o.ZREMINDER2,
      o.ZREMINDER3, o.ZREMINDER4, o.ZREMINDER5)
    WHERE (o.ZURL IS NOT NULL OR o.ZSHA512SUM IS NOT NULL)
      AND o.ZMARKEDFORDELETION = 0 AND r.ZMARKEDFORDELETION = 0 AND r.ZCKIDENTIFIER IS NOT NULL
    ORDER BY o.Z_PK
    """) { row in
      guard let id = row.text(0) else { return }
      if let url = row.text(1), result[id]?.url == nil {
        result[id, default: StoredReminder()].url = url
      }
      if let sha512 = row.text(2) {
        result[id, default: StoredReminder()].files.append(StoredFile(sha512: sha512, path: files[sha512]))
      }
    }
    try database.rows("""
    SELECT ZMEMBERSHIPSOFREMINDERSINSECTIONSASDATA FROM ZREMCDBASELIST
    WHERE ZMEMBERSHIPSOFREMINDERSINSECTIONSASDATA IS NOT NULL AND ZMARKEDFORDELETION = 0
    """) { row in
      for membership in try memberships(row.data(0)) {
        result[membership.memberID, default: StoredReminder()].sections.insert(membership.groupID)
      }
    }
  }
  return result
}

struct Membership: Decodable, Equatable {
  let memberID: String
  let groupID: String
}

/// Reminder-to-section pairs from a list's membership JSON; an entry without a section is left out.
func memberships(_ data: Data?) throws -> [Membership] {
  struct Entry: Decodable {
    let memberID: String
    let groupID: String?
  }
  struct Memberships: Decodable {
    let memberships: [Entry]
  }
  guard let data else { return [] }
  return try JSONDecoder().decode(Memberships.self, from: data).memberships.compactMap { entry in
    entry.groupID.map { Membership(memberID: entry.memberID, groupID: $0) }
  }
}

/// Files named `<sha512>.<ext>` in `Files/Account-*/Attachments`, by name without extension.
func attachmentFiles(_ files: URL) throws -> [String: String] {
  let manager = FileManager.default
  guard manager.fileExists(atPath: files.path) else { return [:] }
  guard let accounts = try? manager.contentsOfDirectory(atPath: files.path) else { throw storePermission }
  var result: [String: String] = [:]
  for account in accounts where account.hasPrefix("Account-") {
    let directory = files.appending(path: account).appending(path: "Attachments")
    for name in (try? manager.contentsOfDirectory(atPath: directory.path)) ?? [] {
      result[(name as NSString).deletingPathExtension] = directory.appending(path: name).path
    }
  }
  return result
}

/// The attachments whose file exists and has the recorded SHA-512.
func verifiedAttachments(_ files: [StoredFile]) -> [Reminder.Attachment] {
  files.compactMap { file in
    guard let path = file.path, let data = FileManager.default.contents(atPath: path) else { return nil }
    let digest = SHA512.hash(data: data).map { String(format: "%02x", $0) }.joined()
    return digest == file.sha512.lowercased() ? Reminder.Attachment(path: path) : nil
  }
}

/// A read-only SQLite connection.
private final class Database {
  struct Row {
    let statement: OpaquePointer

    func text(_ column: Int32) -> String? {
      sqlite3_column_text(statement, column).map { String(cString: $0) }
    }

    func data(_ column: Int32) -> Data? {
      guard let bytes = sqlite3_column_blob(statement, column) else { return nil }
      return Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, column)))
    }
  }

  private var handle: OpaquePointer?

  init(_ url: URL) throws {
    var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
    components?.queryItems = [URLQueryItem(name: "mode", value: "ro")]
    let uri = components?.url?.absoluteString ?? url.absoluteString
    guard sqlite3_open_v2(uri, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK,
          sqlite3_exec(handle, "SELECT count(*) FROM sqlite_master", nil, nil, nil) == SQLITE_OK
    else {
      sqlite3_close(handle)
      throw storePermission
    }
  }

  deinit {
    sqlite3_close(handle)
  }

  func rows(_ sql: String, _ body: (Row) throws -> Void) throws {
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
      throw failure()
    }
    defer { sqlite3_finalize(statement) }
    while true {
      switch sqlite3_step(statement) {
      case SQLITE_ROW: try body(Row(statement: statement))
      case SQLITE_DONE: return
      default: throw failure()
      }
    }
  }

  private func failure() -> OrchardError {
    OrchardError(code: .failed, message: "SQLite: \(String(cString: sqlite3_errmsg(handle))).", hint: nil)
  }
}
