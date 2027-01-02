# Context

Shared vocabulary for this codebase. Use these terms in code, specs,
Linear issues, and commit messages; prefer them over the synonyms each entry
lists as avoided.

## Authentication

**API token** — the credential that authenticates one API request,
stored as an `Api::Token` and sent in the `Authorization` header. It
authenticates the request that carries it and nothing further: the API
never exchanges it for a cookie, so a client authenticating by token
sends it on every request, and revoking the token ends the access it
granted. See
[ADR 0002](docs/adr/0002-stateless-api-token-authentication.md).

*Avoid*: "bearer token" and "API key". *Bearer* names the header scheme
that carries the credential, not the credential itself.

**Browser session** — the authenticated state a browser client carries
in its session cookie, established at the OAuth callback and resolved
back to a user on each request. It authenticates API requests as readily
as HTML ones, and several API specs rely on that. What an API token
cannot do is create one.

*Avoid*: "session" unqualified. It has three senses here: the Rails
session hash, this, and the `/session` sign-in resource that
`SessionsController` serves.

**CLI login** — what `hprb login` does: it checks an API token against
the API and saves it, with the base URL, in the user's config file. Later
commands send that token on each request. It creates no Browser session.

*Avoid*: "sign in" and "session" for this.

**SSO provider** — the external service that signs a user in and
returns them to the app with a signed token. The request host chooses
which SSO provider the app uses.

**Known host** — a host that the app answers for. The app refuses a
request for any other host. The **SSO provider** choice happens only
among known hosts.

## Authorization

**Policy** — the authorization rules governing one model. One class per
model under `app/policies/`, named for the model it governs
(`GalleryPolicy` governs `Gallery`). Its predicates — `show?`, `update?`,
`destroy?` — answer whether a user may act on a single record.

**Policy scope** — the subset of a model's records a given user may see,
obtained from `Policy.scope_for(user)`. Where a policy's predicates answer
a question about one record, its policy scope answers the same question
about all of them at once.

*Avoid*: "scope" unqualified, and "Scope class". Both are load-bearing
elsewhere. An unqualified "scope" is an ActiveRecord relation or Warden's
authentication scope, `:user` (`config/initializers/warden.rb`).
`Policy::Scope` was the Pundit construct `scope_for` replaced; HPRB-48
deleted it, and its `scope` attribute confusingly held a model class
rather than a scope of any kind. See
[ADR 0001](docs/adr/0001-typed-policy-scopes.md).

**Invitee** — the person whose email address a `UserGroupInvitation`
names, and the only person who can accept it. The app compares the
signed-in user's email with the invitation's email, ignoring letter case.

**User group** — a set of users that share access to one record. It has
one **owner** and any number of **members**. The owner is the one user
who created the group. Only the owner may change or delete the group, or
manage its invitations. A **member** is any user in the group, the owner
included. A member may view the group.

*Avoid*: "admin" for the owner, and "participant" for a member.

**Model** — the ActiveRecord class a policy governs, available as
`Policy.model`. Inferred from the policy's own name, so a policy whose
name does not name its model overrides it.

## CLI

**CLI release** — a published version of `hprb`: the GitHub release
named by its release tag, and the formula in the Homebrew tap that
points at it. Its version is the version the CLI reports.

**Homebrew tap** — the `jutonz/homebrew-tap` repository, from which
`brew install` gets `hprb`.

*Avoid*: "tag" alone for the git tag. A Tag here labels images and
galleries; say "release tag" or "`cli-v` tag".

**Upload** — sending one local file to the app so that it becomes a new
Image in a Gallery. An Upload that loses its connection may still have
created the Image.

*Avoid*: "import", "bulk upload", which names the web page that adds many
files at once.

**Parity suite** — the checks that run each `hprb` case under Ruby and as
the native binary, and require both to give the same output, exit status
and requests.

*Avoid*: "smoke tests", "e2e tests".

**Top-level help** — what `hprb --help` prints: one line per command
group, with the group's verbs.

**Group help** — what `hprb <group> --help` prints: the top-level help
lines of one command group, such as `issue comment`.

*Avoid*: "group" alone, which elsewhere names the Issues of a Project
or a Label.

**Command help** — what `hprb <command> --help` prints: the usage,
summary, options, examples and JSON sample of one command.

## Databases

**Primary database** — the database holding every model this codebase
defines: users, galleries, images, tags, books, todos. When something here
says "the database" without qualifying it, this is the one.

**Queue database** — the database Solid Queue owns, holding queued jobs,
their executions, and the recurring task schedule. It is authoritative
for background work: a job the application enqueues lands here, never in
the primary database.

**Cable database** — the database Action Cable owns, holding the pubsub
messages it relays between processes.

## Development environments

**Sandbox** — the microVM `sbx` creates, holding its own kernel, file
system, PostgreSQL, gems, and port 3000. Two sandboxes share nothing, so
two agents can run the suite at once without corrupting each other's
data. `.sbx/sandbox` creates one.

*Avoid*: "container". A sandbox runs its own kernel, and the difference
decides what it does and does not isolate.

**Attach** — opening an additional shell in a sandbox that already
exists. `.sbx/sandbox` attaches when the named sandbox is present, and
creates when it is not. A stopped sandbox starts first, then accepts the
shell. One sandbox serves any number of attached shells at once.

**Worktree** — the git-linked checkout under `.claude/worktrees/`, made
by `git worktree` and prepared by `bin/worktree-setup`. It isolates the
files an agent edits and nothing more: the databases, port 3000, and the
installed gems stay shared. A sandbox isolates what a worktree cannot.

*Avoid*: "workspace" for a worktree, and for a provisioned machine.
`sbx` uses *workspace* for the host directory it mounts, and
`WORKSPACE_DIR` inside a sandbox names that directory, so the word is
reserved for that sense. The deleted `bin/workspace_setup.sh` used it
for a machine, which is part of what made it ambiguous.

**Kit** — the checked-in `.sbx/` directory, the source of truth for what
a sandbox of this repository contains: packages, toolchain, databases,
and the network allowlist. Every sandbox also stacks the **shared kit**
(`~/.config/skillshare/skills/_sbx-kit/`) under it, which carries the
agent CLIs and the host's credentials, skills, and logins, and the host
scripts that create a sandbox.

**Template** — the local image holding an already provisioned toolchain,
so that a new sandbox starts in seconds rather than minutes. It is a
cache and never a shipped artifact: `.sbx/build-template` rebuilds it
from the kit, and it holds no repository state, so a branch change never
makes it stale. A template belongs to one agent and is refused for
another.

*Avoid*: "snapshot". It names the same object, and `sbx`, the script,
and `TEMPLATE_TAG` all say *template*.

## Galleries

**Gallery** — a user's named collection of Images.

*Avoid*: "album", "folder".

**Image** — one photo or video in a Gallery, with its tags. It belongs to
exactly one Gallery.

*Avoid*: "photo", "picture", "media" for the record.

**Remote video download** — a user's request to fetch a video from an
http(s) URL into a gallery as an Image. The request records that URL as the
Image's source URL.

**Tag filter** — the tag set that narrows which of a gallery's images
are shown. The sidebar on a gallery page edits it. Filtering changes
what the viewer sees; it never changes what an image is tagged with.

**Tag search** — the lookup that finds a tag to attach to something. The
bulk tag dialog, the bulk-upload tag dialog, the per-image tag form, and
the auto-add tag picker each run one. Searching changes what something is
tagged with; it never changes which images the gallery shows.

*Avoid*: "tag search" for the sidebar. Both controls submit the same
`tag_search[query]` parameter to the same `Galleries::TagSearch`, so
the code gives them one name, but they answer different questions.
HPRB-59 arose from that conflation. Since those implementations were
unified they also share `Galleries::TagSearches::ResultsComponent`, so a
`:gallery` branch inside a component named for tag searches is expected.

**Automatic search** — the tag search a query field starts by itself
once the viewer stops typing. It is the same search the Search button
runs, started by the field rather than by the viewer. A search the
viewer starts supersedes a pending automatic one, so an automatic
search never runs after it.

*Avoid*: "debounce". That names the timer that delays an automatic
search, not the search itself.

**Tag search mode** — the surface a tag search serves. The mode names
one caller: the per-image tag form, the gallery sidebar, the bulk-upload
dialog, the bulk tag dialog, or the auto-add picker. It decides which
action the viewer gets beside each result. A new surface adds a mode; it
does not change what the other modes offer.

**Auto-add source** — the tag that triggers an auto-add. Adding it to an
image also adds the auto-add tag.

**Auto-add tag** — the tag that an auto-add applies.

*Avoid*: "auto tag". `BackfillAutoTagsJob` still carries that older name;
HPRB-65 renames it.

**Auto-add rule** — the pairing of one auto-add source with one auto-add
tag. `Galleries::AutoAddTag` is the rule. The auto-add source and the
auto-add tag belong to one gallery.

*Avoid*: "auto-add tag" for the rule. The class and the `auto_add_tag`
association it holds share one word, and that is what causes the
confusion.

**Classification** — the kind of thing a tag names: `artist`, `subject`,
`system`, or `none`. Each tag has exactly one, and a new tag starts as
`none`.

*Avoid*: "type" and "category". Both name the same concept, and "type"
collides with Ruby and Sorbet types.

**Book** — an ordered selection of a gallery's images. A book belongs
to one gallery and holds each image at most once. An image can be in
many books. A book's name is unique within its gallery.

## Interface

**Flash** — a short note at the bottom of the screen that dismisses
itself. The server or the browser sends it.

*Avoid*: "toast", "notification", and "message". A message is a relayed
process message; see Development environments.

**Flash stack** — the one container on every page that holds all
Flashes. Flashes stack in it, so none covers another.

*Avoid*: "flash container" and "toast region".

**Keyboard shortcut** — a key or key combination that acts on an Issues
page without the mouse. An action shortcut, such as `C` or `⌘.`, acts
once for each press, however long the user holds the key. A movement
shortcut, such as `J` on the Board, moves focus again for as long as the
user holds the key.

*Avoid*: "hotkey", "keybinding".

**Shortcut help** — the dialog that `?` opens. It lists the Keyboard
shortcuts that work on the current Issues page.

*Avoid*: "help modal", "cheat sheet".

**Global shortcut** — a Keyboard shortcut that works on every Issues
page.

**Page shortcut** — a Keyboard shortcut that works only on some Issues
pages.

## Issues

**Issue** — a unit of work a user tracks in this app: a title, an
optional description, written in Markdown, and an Issue status, owned by
one user and visible only to that user. An Issue belongs to exactly one
Project of the same user: the Project it was created in. It never moves
to another Project.

*Avoid*: "issue" for a Linear issue; "ticket", which names a Linear
issue.

**Properties panel** — the column of an Issue page that shows the
Issue's Issue status, Project, Parent Issue, Labels, pull request and
Branch name.

*Avoid*: "sidebar", which names the gallery page's tag control.

**Branch name** — the Git branch name for an Issue's work: the prefix
`jutonz/` plus the Issue identifier, such as `jutonz/INFRA-3`.

*Avoid*: "branch" alone in prose about an Issue.

**Issue status** — the stage of an Issue's work: Backlog, Ready, In
Progress, In Review, Done or Cancelled. Each Issue has exactly one, and
a new Issue starts in Backlog.

*Avoid*: "state", which names a Linear issue's stage; "Todo" and
"Canceled", which are Linear's names.

**Closed Issue** — an Issue whose Issue status is Done or Cancelled.
Every other Issue is open. Issue lists hide closed Issues unless the
user asks for them. A Board shows them. Closing an Issue anywhere but the
Board puts it first in its Board column.

*Avoid*: "archived", "completed" for this.

**Status menu** — the list of the six Issue statuses that opens from
the Issue status in the Properties panel of an Issue page. A pick in
it moves the Issue to that Issue status.

*Avoid*: "popup", "popover", "dropdown", "status picker".

**Label menu** — the list of the user's Labels that opens from the
pencil beside the Labels heading of an Issue's Properties panel. A
check in it attaches that Label to the Issue, and an uncheck detaches
it.

*Avoid*: "label picker", "popover", "dropdown".

**Status icon** — the small shape and colour that marks one Issue
status. The Status menu, the Issue status pill and the Board column
heading show it.

*Avoid*: "status glyph", "status badge".

**Issue search** — text that narrows an Issue list to the Issues whose
title, description or Issue identifier contains it, ignoring case. It
keeps the list's other rules, so it hides closed Issues unless the user
asks for them.

*Avoid*: "filter" alone; "palette search", which names the Cmd+K
lookup; "Tag search", which finds tags.

**Recent Issues** — the user's Issues, open and closed, most recently
changed first. A new, edited or deleted Comment does not count as a
change.

*Avoid*: "touched", "recently viewed".

**Board** — the view of one Project's Issues, with one column for each
Issue status, in Issue status order. The Board shows every Issue of the
Project. A closed Board column loads its Cards a page at a time as you
scroll. Cards sit in the order the user sets for the Project. It is not
an Issue list, so it does not hide closed Issues. Each Project has one
Board.

*Avoid*: "kanban"; "swimlane"; "column" as a name for an Issue status.

**Command palette** — the dialog that lists actions and Issues and
narrows them by typed text. It has modes, such as Add parent and Add
link, in which a pick sets the Parent Issue or makes an Issue link.

*Avoid*: "picker", "popup", "selector modal".

**Open an Issue** — the dialog that `O` then `I` opens. It narrows the
user's open and closed Issues to the ones that match the typed text, and
takes the user to the chosen Issue. It is not an Issue list, so it does
not hide closed Issues.

*Avoid*: "issue picker", "issue search" (Issue search is the Issue list
filter).

**Open a Project** — the dialog that `O` then `P` opens. It lists the
user's Projects in Project key order, narrows them to the ones whose
key or name holds the typed text, and takes the user to the chosen
Project's Board.

*Avoid*: "project picker", "project switcher".

**Card** — one Issue as the Board shows it: its Issue identifier, title
and Labels, the Blocked indicator when the Issue is a Blocked Issue, and
Sub-issue progress when the Issue has Sub-issues. A Card is a link to the
Issue, and the user drags it between Issue statuses.

*Avoid*: "tile", "row".

**Focused Card** — the one Card on the Board that has keyboard focus.
J/K/H/L move it, and Enter opens its Issue.

*Avoid*: "selected card", "active card".

**Live update** — a change to an Issue, to an Issue link between
Issues, or to the Timeline of an Issue, that appears without a reload,
whichever write path made the change.
A change to an Issue appears on every open Board, on every open page
of that Issue, on every open page of its Parent Issue, and on every open
page of each Issue it has an Issue link with. A change to an Issue link,
and the Cancel it causes, appears on every open Board and on every open
page of both Issues. A new Comment, and each Activity entry a change
records, appears at the end of the Timeline on every open page of its Issue.
An edited Comment appears in place, with its Edited mark, on every open page
of its Issue.
A deleted Comment leaves the Timeline on every open page of its Issue.

*Avoid*: "push", "sync" (the `hprb` CLI's offline sync in HPRB-248 is a
different thing), "real-time".

**Blocked indicator** — the mark on a Card that shows its Issue is a
Blocked Issue. It opens the Blockers panel of its Issue.

*Avoid*: "blocked badge", "blocked icon"; "Status icon", which marks an
Issue status.

**Blockers panel** — the list that a Blocked indicator opens of the open
Issues that Block its Issue.

*Avoid*: "popover", "blocker list", "Blocker panel".

**Sub-issue progress** — the ring on a Card whose Issue has Sub-issues.
Its green arc shows the share of those Sub-issues that are Closed
Issues, and it opens a list of them. Only direct Sub-issues count.

*Avoid*: "child", "progress icon", "resolved".

**Issue identifier** — an Issue's Project key plus its number in that
Project, such as `INFRA-3`. It changes only when the Project key
changes. The app never reuses a number.

*Avoid*: "issue id" for this, because that names the database id.

**Issue link** — a recorded connection between two Issues of the same
user, of one Link type. The two Issues may be in different Projects. A
pair of Issues has at most one Issue link of each Link type, in either
order.

*Avoid*: "relation", which names a link between Linear issues;
"dependency".

**Issue URL** — the absolute address of an Issue's web page, such as
`https://app.jutonz.com/issues/INFRA-3`. The path carries the Issue
identifier, so the URL changes when the Project key changes. The server
that answers names the host, so each environment gives its own address.

*Avoid*: "Issue link", which connects two Issues; "PR URL", which
addresses a pull request; "issue path".

**Link type** — the kind of an Issue link: Blocks, Related or Duplicate.

**Blocks** — the Link type with a direction: one Issue must finish before
the other can start. Seen from the Issue that waits, the same Issue link
reads Blocked by.

**Blocked by** — how a Blocks link reads from the Issue that waits. It is
a reading of Blocks, not a Link type of its own.

**Blocked Issue** — an open Issue that at least one open Issue in the
same Project Blocks. A closed Issue is never a Blocked Issue.

*Avoid*: "dependency", "waiting Issue".

**Related** — the Link type with no direction: two Issues touch the same
subject.

**Duplicate** — the Link type with a direction: the source Issue repeats the
work of the target Issue. Adding one moves an open source Issue to Cancelled.

**Duplicate of** and **Duplicated by** — the two readings of a Duplicate link.
The source Issue reads Duplicate of, and the target Issue reads Duplicated
by. They are readings of Duplicate, not Link types of their own.

**Parent Issue** — the Issue that another Issue sits under. The two
Issues are in the same Project. An Issue has at most one Parent Issue,
and a chain of Parent Issues never loops.

*Avoid*: "epic"; "Issue link", because a Parent Issue is not a Link
type.

**Sub-issue** — an Issue that has a Parent Issue. A Sub-issue can be the
Parent Issue of other Sub-issues, to any depth. When the user deletes a
Parent Issue, its Sub-issues stay and have no Parent Issue.

*Avoid*: "child", "subtask".

**Linear issue** — a ticket in the HPRB team in Linear, where work on
this codebase is tracked.

*Avoid*: "issue" unqualified, which names the Issue model.

**Project** — a named group of a user's Issues, such as "Homepage" or
"Infra". It belongs to one user and is visible only to that user. Its
name and its key are each unique for that user, ignoring case. A user
cannot delete a Project that holds Issues.

*Avoid*: "project" for a project in Linear.

**Project key** — the short label a user gives a Project, such as
"INFRA". The app keeps it as the user typed it. It starts each Issue
identifier in that Project. The address of the Project's page carries
the key, such as `https://app.jutonz.com/projects/INFRA`.

*Avoid*: "prefix", "code".

**Label** — a name a user attaches to Issues to group them, such as
"Bug", across all of that user's Projects. It belongs to one user and is
visible only to that user. Its name is unique for that user, ignoring
case, and the app keeps it as the user typed it.

*Avoid*: "tag", which labels gallery images; "category".

**Label color** — the color of a Label's pill, chosen from eighteen: gray,
red, orange, amber, yellow, lime, green, emerald, teal, cyan, sky, blue,
indigo, violet, purple, fuchsia, pink and rose. Gray is the default.

*Avoid*: "tag color", "label colour".

**Comment** — a note in Markdown that the user writes on one Issue. The
user can edit or delete it. A Comment cannot reply to another Comment.

*Avoid*: "note", "reply".

**Activity entry** — a record of one change to an Issue's status, Parent
Issue, Issue links or PR URL, or the Issue's creation. Nobody can edit it.
It keeps the values as they were at the time of the change.

*Avoid*: "event", "history item", "audit log".

**Timeline** — an Issue's Comments and Activity entries in one list,
oldest first.

*Avoid*: "feed", "history".

**Comment draft** — text that the user has typed in the comment form of an
Issue page and has not posted. No Live update and no page refresh changes it.

*Avoid*: "unsent comment", "pending comment".

**Edited mark** — the label on a Comment that someone changed after posting
it.

*Avoid*: "edited flag", "edited badge".

**PR URL** — the address of the pull request that does an Issue's work.

*Avoid*: "PR link", which is easy to confuse with Issue link.

## Settings

**Theme** — a user's chosen colour scheme: Light, Dark, or System
default. System default follows the operating system's colour setting.

*Avoid*: "display mode" and "appearance".

## Shared bills

**Shared bill** — a recurring expense that a user splits among Payors,
such as rent or internet.

*Avoid*: "expense", and "bill" for the parent.

**Payor** — a person named on a Shared bill who pays a share of each of
its Bills.

*Avoid*: "payee", which names someone who receives money.

**Bill** — one period's charge on a Shared bill, split into an amount for
each Payor.
