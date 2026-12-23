# Issue tracker: hprb

Issues and specs for this repo live in the `HPRB` project of this app,
at https://app.jutonz.com. Do not use Linear for this repo.

Tooling: the `hprb` CLI. Run `hprb <command> --help` for flags, and read
`cli/README.md` for the full behavior of each command. Run `hprb whoami`
to check your login.

## Schema

- **Identifier** — `HPRB-123`. Write it in any letter case.
- **Title** — the issue title.
- **Status**: `backlog` → `ready` → `in_progress` → `in_review` → `done`.
  `cancelled` also exists. Give a status to a command by its short name,
  such as `in_progress`.
- **Labels**: `Bug`, `Feature`, `Improvement`, `needs-triage`,
  `perf-audit`, `ready-for-agent`, and `ready-for-human`. Confirm the
  current list with `hprb label list`.
- **Triage**: a ticket ready for an agent carries `ready-for-agent`. Add it
  with `hprb issue update HPRB-123 --add-label ready-for-agent`, and keep
  the ticket's status.
- **PR URL** — the link to the pull request of the issue.

## Conventions

- **Create an issue**: `hprb issue create --project HPRB --title "<title>"
  --description-file <path> --status backlog --label <label>`. The command
  prints the new identifier on its first line. Prefer `--description-file`
  over `--description` for Markdown bodies. Repeat `--label` for more
  labels. A label must exist before you use it; create one with
  `hprb label create <name>`.
- **Read an issue**: `hprb issue view HPRB-123`, and
  `hprb issue comment list HPRB-123` for its comments. Add `--json` for
  machine-readable output; it nests the fields under an `issue` key, as
  in `{"issue": {"identifier": ..., "description": ...}}`.
- **List / search issues**: `hprb issue list --project HPRB --all`.
  Add `--search <text>` to match the title, description, or identifier.
  Without `--all` or `--status`, the list leaves out `done` and
  `cancelled` issues.
- **Update status or labels**: `hprb issue update HPRB-123 --status
  in_progress`. Use `--add-label` / `--remove-label` to change labels; each
  flag keeps the other labels.
- **Replace the description**: `hprb issue update HPRB-123
  --description-file <path>`. The command replaces the whole description,
  so read it first and edit a copy.
- **Comment**: `hprb issue comment add HPRB-123 --body-file <path>`. Write
  `-` as the path to read the body from stdin.
- **Edit a comment**: `hprb issue comment edit HPRB-123 42 --body-file
  <path>`. The `#42` at the start of each `comment list` header is the
  comment id. The command replaces the whole body.
- **Delete a comment**: `hprb issue comment delete HPRB-123 42`. The
  command asks for no confirmation and the deletion cannot be undone.
- **Delete an issue**: `hprb issue delete HPRB-123`. The command asks for
  no confirmation and the deletion cannot be undone. Each sub-issue of the
  deleted issue stays, with no parent issue.
- **Parent Issue**: give a new issue its parent with `hprb issue create
  --project HPRB --title "<title>" --parent HPRB-100`, or set it on an
  existing issue with `hprb issue update HPRB-123 --parent HPRB-100`.
  Write `--parent ""` to clear it. The parent must be in the same
  project and must not make a loop.
- **Dependencies**: `hprb issue link add HPRB-123 blocked_by HPRB-456`. The
  link types are `blocks`, `blocked_by`, `related`, `duplicate_of`, and
  `duplicated_by`.
- **Duplicate**: `hprb issue link add HPRB-123 duplicate_of HPRB-456`. The
  server moves an open duplicate to `cancelled`.
- **Close**: set the status to `done`.

## Status transitions

- **Starting implementation**: set the status to `in_progress` before you
  write any code for the ticket, with
  `hprb issue update HPRB-123 --status in_progress`. Do this as the first
  step of the work, not retroactively.
- **Opening a PR**: set the status and the PR URL in one command:
  `hprb issue update HPRB-123 --status in_review --pr-url <url>`.

## When a skill says "publish to the issue tracker"

Create an issue in the HPRB project with
`hprb issue create --project HPRB`.

## When a skill says "fetch the relevant ticket"

`hprb issue view <id>`, or
`hprb issue list --project HPRB --all --search <text>` and match on title
if you have only a name.

## History

The issues moved from Notion to Linear on 2026-09-07, and from Linear to
`hprb` on 2026-12-13. Each issue kept its Linear identifier. The 60 `Done`
issues in Notion did not move; they are still readable at
https://app.notion.com/p/288299751461805a9f70d607c7beef72

Linear still serves stale copies of the issues up to HPRB-259, so
`linear issue view HPRB-258` succeeds and shows old data. Read and write
HPRB issues only with `hprb`.
