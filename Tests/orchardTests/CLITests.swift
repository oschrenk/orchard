import Foundation
@testable import orchard
import Testing

func error(_ arguments: [String]) -> OrchardError? {
  do {
    _ = try run(arguments)
    return nil
  } catch {
    return error as? OrchardError
  }
}

func output(_ arguments: [String]) throws -> String {
  try #require(String(data: run(arguments), encoding: .utf8))
}

@Test(arguments: [
  (OrchardError.Code.failed, 1),
  (.usage, 2),
  (.notFound, 3),
  (.permission, 4),
] as [(OrchardError.Code, Int32)])
func exitCodes(code: OrchardError.Code, exitCode: Int32) {
  #expect(code.exitCode == exitCode)
}

@Test func errorIsOneJSONLineWithNullHint() {
  let line = OrchardError(code: .notFound, message: "No reminder.", hint: nil).jsonLine()
  let expected = #"{"code":"notFound","hint":null,"message":"No reminder."}"# + "\n"
  #expect(String(data: line, encoding: .utf8) == expected)
}

@Test(arguments: [
  ["reminders", "find", "--no-such-flag"],
  ["reminders", "find", "--limit"],
  ["reminders", "find", "--limit", "-1"],
  ["reminders", "find", "--limit", "x"],
  ["reminders", "find", "--due-before", "31.12.2026"],
  ["reminders", "get"],
  ["reminders", "get", "A", "B"],
  ["reminders", "lists", "extra"],
  ["reminders", "add"],
  ["reminders", "add", "--title", ""],
  ["reminders", "add", "--title", "T", "--completed", "now"],
  ["reminders", "update", "ID", "--priority", "urgent"],
  ["reminders", "update", "ID", "--due", "12.12.2026"],
  ["reminders", "update", "ID", "--url", "example"],
  ["reminders", "update", "ID", "--completed", "yesterday"],
  ["reminders", "update", "ID", "--list", ""],
  ["reminders", "nope"],
  ["reminders"],
  [],
])
func parseErrorsAreUsage(arguments: [String]) throws {
  let error = try #require(error(arguments))
  #expect(error.code == .usage)
  #expect(error.hint?.contains("--help") == true)
}

@Test(arguments: [
  ["reminders", "lists", "--help"],
  ["reminders", "find", "-h"],
  ["reminders", "get", "--help"],
  ["reminders", "add", "--help"],
  ["reminders", "update", "--help"],
  ["version", "--help"],
])
func commandHelpHasExamples(arguments: [String]) throws {
  let help = try output(arguments)
  #expect(help.contains("Examples:\n  orchard "))
}

@Test func groupHelpListsCommands() throws {
  let help = try output(["reminders", "--help"])
  for name in ["lists", "find", "get", "add", "update"] {
    #expect(help.contains("  \(name) "))
  }
  #expect(try output(["--help"]).contains("  reminders "))
}
