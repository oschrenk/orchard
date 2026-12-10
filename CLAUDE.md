# `orchard`

Swift CLI and MCP server for Reminders, Calendar, Contacts and Notes.
`README.md` states the purpose.

## Facts

- EventKit returns `nil` for the URL that the Reminders app shows. The app stores it in its database, in `ZREMCDOBJECT.ZURL`, under `~/Library/Group Containers/group.com.apple.reminders/Container_v1/Stores/`. Reading it needs Full Disk Access.
- Writing that URL needs the private ReminderKit framework (`REMReminderAttachmentContextChangeItem setURLAttachmentWithURL:`), as `viticci/remctl` does.
- Notes has no public API. Contacts needs an Apple-granted entitlement for the note field.
- macOS gives a permission to the responsible app. A CLI started in Rex uses the grants of Rex.
- `orchard` is a plain CLI, with no app bundle and no signing (Oliver, 2026-12-10). It runs with the grants of the app that starts it.

## Tickets

Tickets for this repo live in lific project `ORCH`, through the `mcp__lific__*` tools.
