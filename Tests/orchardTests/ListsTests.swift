@testable import orchard
import Testing

func list(_ id: String) -> ReminderList {
  ReminderList(
    id: id, title: id, group: nil, source: .init(id: "SRC", title: "iCloud", type: "calDAV"),
    writable: true, isDefault: false, sections: []
  )
}

@Test func mergeTakesKitOrderGroupAndSections() {
  let section = ReminderList.Section(id: "S1", title: "Dairy")
  let kit = [
    KitList(id: "L2", group: "G1", sections: [section]),
    KitList(id: "L1", group: nil, sections: []),
  ]
  let merged = merge([list("L1"), list("Unknown"), list("L2")], kit)
  #expect(merged.map(\.id) == ["L2", "L1", "Unknown"])
  #expect(merged[0].group == "G1")
  #expect(merged[0].sections == [section])
  #expect(merged[2] == list("Unknown"))
}
