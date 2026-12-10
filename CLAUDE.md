# `orchard`

Swift CLI and MCP server for Reminders, Calendar, Contacts and Notes.
`README.md` states the purpose.

## Requirements

Oliver set these on 2026-12-10.

- Go slow: one small, reviewed step at a time.
- AI first: agents are the main users of the CLI and the MCP server.
- JSON first: every command prints JSON by default.
- Agents learn the tool from its help text. Every command has `--help` with examples. No skill and no MCP server until the help text proves not enough.
- Model the data with care: types and JSON shapes are designed and reviewed before commands are built on them.
- Swift, built without Xcode. Nix provides all tooling.
- CI on GitHub Actions. CI pushes the build to the `oschrenk` Cachix cache.

## Facts

- EventKit returns `nil` for the URL that the Reminders app shows. The app stores it in its database, in `ZREMCDOBJECT.ZURL`, under `~/Library/Group Containers/group.com.apple.reminders/Container_v1/Stores/`. Reading it needs Full Disk Access.
- Writing that URL needs the private ReminderKit framework (`REMReminderAttachmentContextChangeItem setURLAttachmentWithURL:`), as `viticci/remctl` does.
- Notes has no public API. Contacts needs an Apple-granted entitlement for the note field.
- macOS gives a permission to the responsible app. A CLI started in Rex uses the grants of Rex.
- `orchard` is a plain CLI, with no app bundle and no signing (Oliver, 2026-12-10). It runs with the grants of the app that starts it.

## Tickets

Tickets for this repo live in lific project `ORCH`, through the `mcp__lific__*` tools.
