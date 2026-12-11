import Foundation

/// What only private ReminderKit knows about a list: its group and its sections.
struct KitList: Equatable {
  let id: String
  /// The group's ID, or `nil` when the list is in no group.
  let group: String?
  /// In the order Reminders.app shows them.
  let sections: [ReminderList.Section]
  /// Reminder IDs in the list's manual order, `REMList.reminderIDsOrdering`.
  var order: [String] = []
}

private let frameworkPath = "/System/Library/PrivateFrameworks/ReminderKit.framework/ReminderKit"

private typealias EnumerateLists = @convention(c) (
  AnyObject, Selector, @convention(block) (AnyObject, UnsafeMutablePointer<ObjCBool>) -> Void
) -> Void
private typealias FetchSections = @convention(c) (
  AnyObject, Selector, AnyObject, UnsafeMutablePointer<NSError?>
) -> AnyObject?

/// Every list without the groups, in the order Reminders.app shows them.
func kitLists() throws -> [KitList] {
  let enumerate = NSSelectorFromString("enumerateAllListsWithBlock:")
  let fetch = NSSelectorFromString("fetchListSectionsWithListObjectID:error:")
  guard dlopen(frameworkPath, RTLD_NOW) != nil,
        let storeClass = NSClassFromString("REMStore") as? NSObject.Type,
        storeClass.instancesRespond(to: enumerate), storeClass.instancesRespond(to: fetch)
  else {
    throw OrchardError(code: .failed, message: "ReminderKit is not available on this macOS.", hint: nil)
  }
  let store = storeClass.init()
  let fetchSections = unsafeBitCast(store.method(for: fetch), to: FetchSections.self)
  var lists: [KitList] = []
  var failure: Error?
  // The block runs synchronously, before the call returns.
  unsafeBitCast(store.method(for: enumerate), to: EnumerateLists.self)(store, enumerate) { list, stop in
    do {
      let list = try cast(list, NSObject.self)
      let objectID = try cast(list.value(forKey: "remObjectID"), NSObject.self)
      var error: NSError?
      guard let sections = fetchSections(store, fetch, objectID, &error) as? [NSObject] else {
        throw error ?? OrchardError(code: .failed, message: "ReminderKit returned no sections.", hint: nil)
      }
      try lists.append(KitList(
        id: uuid(objectID),
        group: (list.value(forKey: "parentListID") as? NSObject).map(uuid),
        sections: sections.map { section in
          try ReminderList.Section(
            id: uuid(cast(section.value(forKey: "remObjectID"), NSObject.self)),
            title: cast(section.value(forKey: "displayName"), String.self)
          )
        },
        order: cast(list.value(forKey: "reminderIDsOrdering"), NSOrderedSet.self).array.map { id in
          try uuid(cast(id, NSObject.self))
        }
      ))
    } catch {
      failure = error
      stop.pointee = true
    }
  }
  if let failure {
    throw failure
  }
  return lists
}

/// The UUID string of a `REMObjectID`; it equals the EventKit identifier.
private func uuid(_ objectID: NSObject) throws -> String {
  try cast(objectID.value(forKey: "uuid"), UUID.self).uuidString
}

private func cast<T>(_ value: Any?, _: T.Type) throws -> T {
  guard let value = value as? T else {
    throw OrchardError(code: .failed, message: "ReminderKit returned an unexpected \(T.self).", hint: nil)
  }
  return value
}
