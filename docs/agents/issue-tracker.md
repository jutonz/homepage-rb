# Issue tracker: Linear

Linear issues and specs for this repo live in the **Homepage RB**
Linear team (key `HPRB`):
https://linear.app/jt-project42/team/HPRB

Tooling: the `linear` CLI (v2.6). Run `linear <command> --help` for flags.

## Schema

- **Title** — Linear issue title
- **State**: `Backlog` → `Ready` → `In Progress` → `In Review` → `Done`
  (`Canceled` / `Duplicate` also exist)
- **Labels**: `Bug`, `Feature`, `Improvement`, `needs-triage` —
  workspace-wide labels available to HPRB — and `ready-for-agent`, an HPRB
  team label. Confirm the current list with
  `linear label list --team HPRB`.
- **Triage**: a ticket ready for an agent carries `ready-for-agent`. Add it
  with `linear issue update HPRB-123 --add-label ready-for-agent`, and keep
  the ticket's state.

## Conventions

- **Create a Linear issue**: `linear issue create --team HPRB -t "<title>"
  --description-file <path> -s Backlog -l <label>`. Prefer
  `--description-file` over `-d` for markdown bodies. Add `--no-interactive`
  in scripts.
- **Read a Linear issue**: `linear issue view HPRB-123`.
- **List / search Linear issues**: `linear issue query --team HPRB
  --all-states`.
  Note `linear issue list` is an alias for `issue mine` and only shows
  Linear issues assigned to you — use `issue query` for the whole team.
- **Update state or labels**: `linear issue update HPRB-123 -s "In Progress"`,
  `--add-label` / `--remove-label` to change labels incrementally (`-l`
  replaces the entire set).
- **Comment**: `linear issue comment add <ID> --body-file <path>`.
  `comment` is a command group; `--body` and `--body-file` live on its
  `add` subcommand, not on the group.
- **Dependencies**: `linear issue relation add HPRB-123 blocked-by HPRB-456`.
- **Close**: set state to `Done`.

## Status transitions

- **Starting implementation**: set the state to `In Progress` before writing
  any code for the ticket. Do this as the first step of the work, not
  retroactively. `linear issue start HPRB-123` does this too.
- Move to `In Review` while the ticket's PR is open.

## When a skill says "publish to the issue tracker"

Create a Linear issue in the HPRB team via `linear issue create --team HPRB`.

## When a skill says "fetch the relevant ticket"

`linear issue view <id>`, or `linear issue query --team HPRB --all-states`
and match on title if only given a name.

## Migration note

The 35 open / in-progress Linear issues were migrated from the former
Notion database "Homepage RB Backlog" on 2026-09-07. Each carries a
`Migrated from Notion` backlink at the bottom of its description. The 60
`Done` Linear issues were deliberately left behind; the Notion database is
untouched and still readable at
https://app.notion.com/p/288299751461805a9f70d607c7beef72
