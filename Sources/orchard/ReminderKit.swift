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

/// A new `REMStore`, after a check that every class has every selector in `selectors`.
private func kitStore(_ selectors: [String: [String]]) throws -> NSObject {
  guard dlopen(frameworkPath, RTLD_NOW) != nil,
        selectors.allSatisfy({ name, selectors in
          selectors.allSatisfy { NSClassFromString(name)?.instancesRespond(to: NSSelectorFromString($0)) == true }
        }),
        let storeClass = NSClassFromString("REMStore") as? NSObject.Type
  else {
    throw OrchardError(code: .failed, message: "ReminderKit is not available on this macOS.", hint: nil)
  }
  return storeClass.init()
}

/// Every list without the groups, in the order Reminders.app shows them.
func kitLists() throws -> [KitList] {
  let enumerate = NSSelectorFromString("enumerateAllListsWithBlock:")
  let fetch = NSSelectorFromString("fetchListSectionsWithListObjectID:error:")
  let store = try kitStore(["REMStore": [NSStringFromSelector(enumerate), NSStringFromSelector(fetch)]])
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

/// The ReminderKit calls of a write. A change item forwards `setPriority:` and `setCompletionDate:`
/// to its `REMReminderStorage`, so those are checked there.
private let writeSelectors = [
  "REMStore": ["fetchReminderWithObjectID:error:", "fetchListWithObjectID:error:"],
  "REMSaveRequest": [
    "initWithStore:", "updateReminder:", "updateList:", "addReminderWithTitle:toListChangeItem:",
    "saveSynchronouslyWithError:",
  ],
  "REMReminderChangeItem": [
    "setTitleAsString:", "setNotesAsString:", "setDueDateComponents:", "setCompleted:", "attachmentContext",
  ],
  "REMReminderStorage": ["setPriority:", "setCompletionDate:"],
  "REMReminderAttachmentContextChangeItem": ["setURLAttachmentWithURL:", "removeURLAttachments"],
  "REMListChangeItem": ["addReminderChangeItem:", "sectionsContextChangeItem"],
  "REMListSectionContextChangeItem": ["setUnsavedMembershipsOfRemindersInSections:"],
  "REMMemberships": ["initWithMemberships:"],
  "REMMembership": ["initWithMemberIdentifier:groupIdentifier:isObsolete:modifiedOn:"],
]

private typealias Call = @convention(c) (AnyObject, Selector) -> AnyObject?
private typealias CallObject = @convention(c) (AnyObject, Selector, AnyObject?) -> AnyObject?
private typealias CallObjects = @convention(c) (AnyObject, Selector, AnyObject?, AnyObject?) -> AnyObject?
private typealias SetObject = @convention(c) (AnyObject, Selector, AnyObject?) -> Void
private typealias SetInt = @convention(c) (AnyObject, Selector, Int) -> Void
private typealias SetBool = @convention(c) (AnyObject, Selector, ObjCBool) -> Void
private typealias Perform = @convention(c) (AnyObject, Selector, UnsafeMutablePointer<NSError?>) -> ObjCBool
private typealias Fetch = @convention(c) (AnyObject, Selector, AnyObject, UnsafeMutablePointer<NSError?>) -> AnyObject?
private typealias Initialize = @convention(c) (Unmanaged<AnyObject>, Selector, AnyObject) -> Unmanaged<AnyObject>?
private typealias InitializeMembership = @convention(c) (
  Unmanaged<AnyObject>, Selector, AnyObject, AnyObject?, ObjCBool, AnyObject
) -> Unmanaged<AnyObject>?

/// The implementation of `name` on `target`; a forwarded selector gets the forwarding one.
private func imp<T>(_ target: NSObject, _ name: String, _: T.Type) -> (T, Selector) {
  let selector = NSSelectorFromString(name)
  return (unsafeBitCast(target.method(for: selector), to: T.self), selector)
}

@discardableResult
private func send(_ target: NSObject, _ name: String, _ argument: AnyObject? = nil) -> NSObject? {
  let (call, selector) = imp(target, name, CallObject.self)
  return call(target, selector, argument) as? NSObject
}

private func set(_ target: NSObject, _ name: String, _ value: AnyObject?) {
  let (call, selector) = imp(target, name, SetObject.self)
  call(target, selector, value)
}

/// Saves `edit` to the reminder with ID `id`, or to a new reminder when `id` is `nil`, and returns its ID.
/// A new reminder goes into `list`; an existing one moves there when `list` names another list.
func kitSave(_ edit: ReminderEdit, reminder id: String?, list listID: String?) throws -> String {
  let store = try kitStore(writeSelectors)
  let request = try saveRequest(store)
  let (item, listItem) = try changeItem(store: store, request: request, title: edit.title, reminder: id, list: listID)
  if id != nil, let title = edit.title {
    set(item, "setTitleAsString:", title as NSString)
  }
  apply(edit, to: item)
  if let section = edit.section, let listItem {
    try setSection(section, of: item, in: listItem)
  }
  let (save, selector) = imp(request, "saveSynchronouslyWithError:", Perform.self)
  var error: NSError?
  guard save(request, selector, &error).boolValue else {
    throw OrchardError(
      code: .failed, message: "ReminderKit did not save: \(error?.localizedDescription ?? "no reason given").",
      hint: nil
    )
  }
  return try uuid(cast(item.value(forKey: "objectID"), NSObject.self))
}

private func saveRequest(_ store: NSObject) throws -> NSObject {
  try create("REMSaveRequest", "initWithStore:", Initialize.self) { $0($1, $2, store) }
}

/// A new `className` from `initializer`, which `call` sends with the allocated object and the selector.
private func create<T>(
  _ className: String, _ initializer: String, _: T.Type,
  _ call: (T, Unmanaged<AnyObject>, Selector) -> Unmanaged<AnyObject>?
) throws -> NSObject {
  let selector = NSSelectorFromString(initializer)
  guard let type = NSClassFromString(className) as? NSObject.Type,
        let allocated = type.perform(NSSelectorFromString("alloc")),
        let implementation = class_getMethodImplementation(type, selector),
        let object = call(unsafeBitCast(implementation, to: T.self), allocated, selector)?
          .takeRetainedValue() as? NSObject
  else {
    throw OrchardError(code: .failed, message: "ReminderKit did not create a \(className).", hint: nil)
  }
  return object
}

/// Puts the reminder of `item` into `section` of the list of `listItem`, or out of its section when `section` is `nil`.
/// The save merges this one membership into the list's others; a newer `modifiedOn` wins.
private func setSection(_ section: String?, of item: NSObject, in listItem: NSObject) throws {
  let member = try cast(cast(item.value(forKey: "objectID"), NSObject.self).value(forKey: "uuid"), NSUUID.self)
  let group = section.flatMap(UUID.init(uuidString:)) as NSUUID?
  let membership = try create(
    "REMMembership", "initWithMemberIdentifier:groupIdentifier:isObsolete:modifiedOn:", InitializeMembership.self
  ) { $0($1, $2, member, group, ObjCBool(group == nil), NSDate()) }
  let memberships = try create("REMMemberships", "initWithMemberships:", Initialize.self) {
    $0($1, $2, NSSet(object: membership))
  }
  let context = try cast(send(listItem, "sectionsContextChangeItem"), NSObject.self)
  set(context, "setUnsavedMembershipsOfRemindersInSections:", memberships)
}

/// The `REMList` or `REMReminder` with this ID, or `nil` when there is none.
private func fetch(_ store: NSObject, _ entity: String, _ id: String) -> NSObject? {
  guard let uuid = UUID(uuidString: id),
        let objectID = (NSClassFromString(entity) as? NSObject.Type)?
          .perform(NSSelectorFromString("objectIDWithUUID:"), with: uuid)?.takeUnretainedValue()
  else { return nil }
  let name = entity == "REMList" ? "fetchListWithObjectID:error:" : "fetchReminderWithObjectID:error:"
  let (call, selector) = imp(store, name, Fetch.self)
  var error: NSError?
  return call(store, selector, objectID, &error) as? NSObject
}

/// The change item of the reminder `id`, moved to `listID` when that is another list,
/// or of a new reminder with `title` in `listID`; and the change item of `listID`.
private func changeItem(
  store: NSObject, request: NSObject, title: String?, reminder id: String?, list listID: String?
) throws -> (item: NSObject, list: NSObject?) {
  var listItem: NSObject?
  if let listID {
    guard let list = fetch(store, "REMList", listID) else {
      throw OrchardError(
        code: .notFound, message: "No reminder list with ID \(listID).",
        hint: "Run `orchard reminders lists` to see IDs."
      )
    }
    listItem = send(request, "updateList:", list)
  }
  guard let id else {
    let (call, selector) = imp(request, "addReminderWithTitle:toListChangeItem:", CallObjects.self)
    return try (cast(call(request, selector, title as NSString?, listItem), NSObject.self), listItem)
  }
  guard let reminder = fetch(store, "REMReminder", id) else {
    throw OrchardError(
      code: .notFound, message: "No reminder with ID \(id).", hint: "Run `orchard reminders find` to see IDs."
    )
  }
  let item = try cast(send(request, "updateReminder:", reminder), NSObject.self)
  let current = (reminder.value(forKey: "listID") as? NSObject)?.value(forKey: "uuid") as? UUID
  if let listItem, current != listID.flatMap(UUID.init(uuidString:)) {
    set(listItem, "addReminderChangeItem:", item)
  }
  return (item, listItem)
}

/// Sets every field of `edit` except the title and the list.
private func apply(_ edit: ReminderEdit, to item: NSObject) {
  if let notes = edit.notes {
    set(item, "setNotesAsString:", notes as NSString?)
  }
  if let url = edit.url, let attachments = send(item, "attachmentContext") {
    if let url {
      set(attachments, "setURLAttachmentWithURL:", url as NSURL)
    } else {
      let (call, selector) = imp(attachments, "removeURLAttachments", Call.self)
      _ = call(attachments, selector)
    }
  }
  if let priority = edit.priority {
    let (call, selector) = imp(item, "setPriority:", SetInt.self)
    call(item, selector, priority.stored)
  }
  if let due = edit.due {
    set(item, "setDueDateComponents:", due as NSDateComponents?)
  }
  if let completed = edit.completed {
    let (call, selector) = imp(item, "setCompleted:", SetBool.self)
    call(item, selector, ObjCBool(completed != nil))
    if let completed {
      set(item, "setCompletionDate:", completed as NSDate)
    }
  }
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
