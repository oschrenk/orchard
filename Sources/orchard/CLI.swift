import Foundation

/// A flag; `value` names its argument, or is `nil` for a flag without one.
struct Option {
  let name: String
  let value: String?
  let help: String
}

struct Invocation {
  var arguments: [String] = []
  var options: [String: String] = [:]
  var flags: Set<String> = []
}

struct Command {
  let path: [String]
  let summary: String
  var arguments: [String] = []
  var options: [Option] = []
  let examples: [String]
  let run: @Sendable (Invocation) throws -> Data
}

let groups: [[String]: String] = [
  []: "CLI for Apple personal data apps on macOS. Output is JSON.",
  ["reminders"]: "Read and write reminders in Reminders.app.",
]

let commands: [Command] = [
  Command(
    path: ["version"],
    summary: "Print the orchard version as JSON.",
    examples: ["orchard version"],
    run: { _ in try versionJSON() + Data("\n".utf8) }
  ),
  Command(
    path: ["reminders", "lists"],
    summary: "Print all reminder lists as a JSON array.",
    examples: ["orchard reminders lists"],
    run: { _ in try listsJSON() }
  ),
  Command(
    path: ["reminders", "find"],
    summary: "Print open reminders as a JSON array. Without filters it prints all open reminders.",
    options: [
      Option(name: "--list", value: "ID", help: "Only reminders in the list with this ID."),
      Option(name: "--text", value: "TEXT", help: "Only reminders whose title or notes contain TEXT."),
      Option(name: "--limit", value: "N", help: "Print at most N reminders."),
      Option(name: "--due-before", value: "DATE", help: "Only reminders due before DATE, such as 2026-12-31."),
    ],
    examples: [
      "orchard reminders find --list 9E8F0A1B-2C3D-4E5F-6071-8293A4B5C6D7",
      "orchard reminders find --text invoice --due-before 2026-12-31 --limit 10",
    ],
    run: findJSON
  ),
  Command(
    path: ["reminders", "get"],
    summary: "Print one reminder as a JSON object.",
    arguments: ["ID"],
    options: [Option(name: "--rich", value: nil, help: "Add the keys that only ReminderKit can read.")],
    examples: ["orchard reminders get F0EAC5BD-E70D-4617-904A-2E60784894A5"],
    run: { try reminderJSON(id: $0.arguments[0]) }
  ),
  Command(
    path: ["reminders", "add"],
    summary: "Create a reminder and print it as it reads back, as a JSON object.",
    options: [Option(name: "--title", value: "TEXT", help: "The title. Required.")] + editOptions,
    examples: [
      "orchard reminders add --title 'Pay invoice'",
      "orchard reminders add --title 'Call Anna' --list 9E8F0A1B-2C3D-4E5F-6071-8293A4B5C6D7 --due 2026-12-12T09:00",
    ],
    run: addJSON
  ),
  Command(
    path: ["reminders", "update"],
    summary: "Change the given fields of a reminder and print it as it reads back. \"\" removes a field.",
    arguments: ["ID"],
    options: [Option(name: "--title", value: "TEXT", help: "The new title.")] + editOptions + [
      Option(name: "--completed", value: "WHEN", help: "now or a date to complete it, \"\" to reopen it."),
    ],
    examples: [
      "orchard reminders update F0EAC5BD-E70D-4617-904A-2E60784894A5 --priority high --notes ''",
      "orchard reminders update F0EAC5BD-E70D-4617-904A-2E60784894A5 --completed now",
    ],
    run: updateJSON
  ),
]

/// The flags that `add` and `update` share.
let editOptions = [
  Option(name: "--list", value: "ID", help: "The list; without it `add` uses the default list, `update` moves."),
  Option(name: "--notes", value: "TEXT", help: "The notes."),
  Option(name: "--url", value: "URL", help: "The URL that Reminders.app shows."),
  Option(name: "--priority", value: "WORD", help: "none, low, medium or high."),
  Option(name: "--due", value: "DATE", help: "2026-12-12 (all day), 2026-12-12T09:00, or a form that `get` prints."),
  Option(name: "--section", value: "ID", help: "A section of the list, from `lists`; \"\" removes the section."),
]

func commandLine(_ path: [String]) -> String {
  (["orchard"] + path).joined(separator: " ")
}

func usageError(_ message: String, help path: [String]) -> OrchardError {
  OrchardError(code: .usage, message: message, hint: "Run `\(commandLine(path)) --help`.")
}

let helpFlags: Set = ["--help", "-h"]

/// Runs `orchard` with `arguments` and returns its stdout, or throws an `OrchardError`.
func run(_ arguments: [String]) throws -> Data {
  if let match = commands.first(where: { arguments.starts(with: $0.path) }) {
    let rest = Array(arguments.dropFirst(match.path.count))
    if rest.contains(where: helpFlags.contains) {
      return Data(help(match).utf8)
    }
    return try match.run(parse(rest, for: match))
  }
  let group = groups.keys.filter { arguments.starts(with: $0) }.max { $0.count < $1.count } ?? []
  let rest = arguments.dropFirst(group.count)
  if rest.count == 1, let flag = rest.first, helpFlags.contains(flag) {
    return Data(help(group: group).utf8)
  }
  guard let next = rest.first else { throw usageError("`\(commandLine(group))` needs a command.", help: group) }
  throw usageError("Unknown command `\(next)`.", help: group)
}

func parse(_ arguments: [String], for command: Command) throws -> Invocation {
  var invocation = Invocation()
  var remaining = arguments[...]
  while let argument = remaining.popFirst() {
    if argument.hasPrefix("-") {
      guard let option = command.options.first(where: { $0.name == argument }) else {
        throw usageError("Unknown flag `\(argument)`.", help: command.path)
      }
      guard let placeholder = option.value else {
        invocation.flags.insert(option.name)
        continue
      }
      guard let value = remaining.popFirst() else {
        throw usageError("`\(option.name)` needs a value \(placeholder).", help: command.path)
      }
      invocation.options[option.name] = value
    } else {
      guard invocation.arguments.count < command.arguments.count else {
        throw usageError("Unexpected argument `\(argument)`.", help: command.path)
      }
      invocation.arguments.append(argument)
    }
  }
  if invocation.arguments.count < command.arguments.count {
    throw usageError("Missing argument \(command.arguments[invocation.arguments.count]).", help: command.path)
  }
  return invocation
}

func help(_ command: Command) -> String {
  let options = command.options + [Option(name: "-h, --help", value: nil, help: "Show this help.")]
  let usage = ([commandLine(command.path)] + command.arguments
    + command.options.map { "[\($0.name)\($0.value.map { " " + $0 } ?? "")]" })
    .joined(separator: " ")
  let rows = options.map { ($0.name + ($0.value.map { " " + $0 } ?? ""), $0.help) }
  return """
  \(command.summary)

  Usage: \(usage)

  Options:
  \(table(rows))
  Examples:
  \(command.examples.map { "  " + $0 }.joined(separator: "\n"))

  """
}

func help(group: [String]) -> String {
  var children: [String] = []
  for command in commands where command.path.starts(with: group) {
    let name = command.path[group.count]
    if !children.contains(name) {
      children.append(name)
    }
  }
  let rows = children.map { name in
    let path = group + [name]
    return (name, commands.first { $0.path == path }?.summary ?? groups[path] ?? "")
  }
  return """
  \(groups[group] ?? "")

  Usage: \(commandLine(group)) <command>

  Commands:
  \(table(rows))
  Examples:
    \(commandLine(group)) <command> --help

  """
}

func table(_ rows: [(String, String)]) -> String {
  let width = rows.map(\.0.count).max() ?? 0
  return rows.map { "  " + $0.0.padding(toLength: width + 2, withPad: " ", startingAt: 0) + $0.1 + "\n" }.joined()
}
