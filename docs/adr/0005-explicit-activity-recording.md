# 5. Explicit Activity recording

Date: 2026-12-08

## Status

Accepted.

## Context

An Issue's Timeline shows Activity entries beside Comments. An entry
records a change to the status, the PR URL or an Issue link, or the
creation of the Issue. Each entry must show the API token name that made the
change, and must show the values as they were at the time of the change.

Four write paths change a status: the Issue form, the Status menu on
the Issue page, the Board drag and the Board drop on an empty column. One
path changes a PR URL. The web and the API each add and remove Issue
links. Each path runs in a different controller. Three paths create an
Issue: the web form, the API and the Spinel release notice.

## Decision

**Each write path records its entries explicitly.** Every controller or
form that changes a status, a PR URL or an Issue link calls
`Issues::ActivityRecorder` in the same transaction as the change. The
recorder is the only writer of Activity entries. If an entry write
fails, the change rolls back.

Each of the three create paths calls `Issues::ActivityRecorder#create`
in the same transaction as the Issue insert. It writes one `created`
entry, with the Issue's own `created_at`, and no starting values. A
backfill task writes the same entry for Issues that exist already.

The recorder reads `saved_changes` after the save, so a save that
changes only the title or the description writes nothing. An API
controller builds the recorder with `current_api_token`, which
`Api::BaseController` keeps in an instance variable for one request. The
token reaches no session, so ADR 0002 holds.

**Entries copy display values.** An entry stores the status label, the
URLs, the link reading, the other Issue's identifier and the token name
as they were. It keeps only a nullable reference to the other Issue,
with `ON DELETE SET NULL`. A Project key change, a token rename and an
Issue deletion do not rewrite history.

Rejected alternatives:

- **Model callbacks.** `CLAUDE.md` forbids callbacks in models. A
  callback also cannot see the acting API token.
- **A database trigger.** A trigger cannot see the token, and it hides
  the behaviour from Ruby.
- **References only.** A rename or a deletion would rewrite history. A
  reference to a token would block token deletion, or a nullify would
  lose the name.

## Consequences

A new write path must call the recorder. HPRB-175 (an API update),
HPRB-183 (a parent Issue) and HPRB-224 (the Status menu) must do so. A
missed call is a silent gap: no error, and no entry.

**Do not remove `requires_new` from `Issue#save_with_labels`.** It looks
redundant. The recorder wraps that save in its own transaction. Without
`requires_new`, the inner block joins the outer one, Rails swallows the
`ActiveRecord::Rollback`, and the Label rows of an invalid save stay
written. An example in `spec/models/issue_spec.rb` fails if the option
goes.

A link entry shows the identifier the other Issue had when the link
changed. After a Project key change, the old line keeps the old
identifier and still links to the same Issue.
