# hprb

`hprb` is the command line client for the homepage-rb API. Spinel
compiles it from the Ruby in this folder to a native macOS binary. The
binary links only `libSystem`, so it runs on a Mac without Ruby or
Homebrew.

## Install

```sh
brew install jutonz/tap/hprb
```

To upgrade: `brew update && brew upgrade jutonz/tap/hprb`.

## Build

You need Homebrew `openssl@3`. The build links it statically.

```sh
cd cli
bin/install-spinel ~/.local/spinel
SPINEL_PREFIX=~/.local/spinel bin/build
```

`bin/install-spinel` builds the Spinel release that `.spinel-version` names.
`bin/build` writes the binary to `build/hprb`. Copy that file to a
folder on your `PATH`.

To run the CLI without a build, use CRuby:

```sh
ruby cli/exe/hprb.rb whoami
```

## Log in

Create an API token in the app at Settings → API → Tokens
(`/settings/api/tokens`). Then run:

```sh
hprb login
hprb login --url http://localhost:3000
```

In a terminal, `login` asks for the token and hides your input. Without
a terminal, it reads one line from stdin:

```sh
echo "$TOKEN" | hprb login
```

`login` sends the token to `GET /api/current_user`. It saves the URL and
the token only when that request succeeds. The config file is
`$XDG_CONFIG_HOME/hprb/config.json`, or `~/.config/hprb/config.json` when
`XDG_CONFIG_HOME` is not set. The file has mode 0600.

## Commands

| Command                | What it does                                    |
| ---------------------- | ----------------------------------------------- |
| `login`                | Check an API token and save it with the URL.    |
| `whoami`               | Show the URL and the email of the token owner.  |
| `gallery list`         | List the id and name of your visible galleries. |
| `gallery upload`       | Upload files to one of your galleries.          |
| `issue list`           | List your issues, newest first.                 |
| `issue view`           | Show one issue by its identifier.               |
| `issue create`         | Create an issue in one of your projects.        |
| `issue update`         | Update an issue.                                |
| `issue delete`         | Delete an issue.                                |
| `issue comment list`   | List the comments of an issue.                  |
| `issue comment add`    | Add a comment to an issue.                      |
| `issue comment edit`   | Replace the body of a comment.                  |
| `issue comment delete` | Delete a comment.                               |
| `issue link add`       | Link an issue to another issue.                 |
| `label list`           | List the names of your labels.                  |
| `label create`         | Create a label.                                 |
| `project list`         | List the key and name of your projects.         |

```sh
$ hprb whoami
Logged in to https://app.jutonz.com as you@example.com
```

### Gallery list

`gallery list` prints one line per gallery, in name order. Each line has
the id, right-aligned to the widest id, two spaces, and the name. It
lists the same galleries as the galleries page, so it leaves out the
galleries that you hid.

```sh
$ hprb gallery list
   7  Holiday
1234  Pets
```

When you have no galleries, it prints `No galleries.`. With `--json`, it
prints one line with the `id` and `name` of each gallery:

```json
{"galleries":[{"id":7,"name":"Holiday"},{"id":1234,"name":"Pets"}]}
```

### Gallery upload

`gallery upload --gallery ID FILE...` uploads each file to the gallery
with that id. It uploads the files one at a time, in the order that you
give them, and it reads each file from disk as it sends it. For each file
that it uploads, it prints the base name and the id of the new image:

```sh
$ hprb gallery upload --gallery 7 sunset.jpg harbor.jpg
Uploaded sunset.jpg as image 42
Uploaded harbor.jpg as image 43
```

While a file uploads, it shows progress on stderr, in steps of 10%:

```
Uploading sunset.jpg: 40% (1.6 / 4.0 MB)
```

The size is the size of the whole request, a little more than the file.
It shows progress also with `--json`.

| Flag | What it does |
| ---- | ------------ |
| `--gallery ID` | The gallery to upload to. Required. |
| `--json` | Print one line at the end, with the `file` and `id` of each upload, and no `Uploaded` lines. |

```json
{"images":[{"file":"sunset.jpg","id":42},{"file":"harbor.jpg","id":43}]}
```

The command stops at the first file that fails and exits with status 1.
It does not try the files after it. With `--json`, it still prints the
files that uploaded before the failure, and the error goes to stderr as
plain text. A bad usage prints nothing on stdout.

When the connection drops or times out after the request started, the
server may already have the file. The error then ends with
`the server may have saved NAME. Check gallery ID before you upload it
again.` Check the gallery before you upload the file again, or you can
create a duplicate. A failure before the connection opens, such as a
refused connection or an untrusted certificate, does not add this note.

### Issue comment add

`issue comment add IDENTIFIER --body-file PATH` adds a comment to one of
your issues. The body is the text of the file. Write `-` to read all of
stdin. The command prints nothing and exits with status 0.

```sh
$ hprb issue comment add INFRA-12 --body-file note.md
$ echo "Fixed in the next deploy." | hprb issue comment add INFRA-12 \
    --body-file -
```

With `--json`, it prints one line with the new comment:

```json
{"comment":{"id":3,"body":"Fixed in the next deploy.","created_at":"2026-12-02T10:00:00.000Z","updated_at":"2026-12-02T10:00:00.000Z","via":"agent"}}
```

The `via` value is the name of the API token that made the comment, or
`null`. The command checks the identifier and the flag before it reads
your login, so a usage error sends no request. A body that is not valid
UTF-8 is refused. When the body is empty, the command prints
`Body can't be blank` and exits with status 1. When no issue of yours has
the identifier, it prints `Issue not found (HTTP 404)`.

### Issue comment delete

`issue comment delete IDENTIFIER COMMENT_ID` deletes one comment on one of
your issues. `COMMENT_ID` is the number after `#` in the header that
`issue comment list` prints. The command asks for no confirmation and
reads no stdin. It prints nothing and exits with status 0.

```sh
$ hprb issue comment delete INFRA-12 3
```

With `--json`, it prints one line with the deleted comment, in the same
shape as `issue comment edit`. The deletion cannot be undone. When the
comment does not exist, or belongs to another issue, the command prints
`Comment not found (HTTP 404)`. A second delete of the same comment prints
the same message. When no issue of yours has the identifier, it prints
`Issue not found (HTTP 404)`.

### Issue comment edit

`issue comment edit IDENTIFIER COMMENT_ID --body-file PATH` replaces the
body of one comment on one of your issues. `COMMENT_ID` is the number
after `#` in the header that `issue comment list` prints. The body is the
text of the file. Write `-` to read all of stdin. The command prints
nothing and exits with status 0.

```sh
$ hprb issue comment edit INFRA-12 3 --body-file note.md
$ echo "Fixed in v2." | hprb issue comment edit INFRA-12 3 --body-file -
```

With `--json`, it prints one line with the edited comment, in the same
shape as `issue comment add`. The `via` value stays the name of the token
that made the comment. When the comment does not exist, or belongs to
another issue, the command prints `Comment not found (HTTP 404)`. When no
issue of yours has the identifier, it prints `Issue not found (HTTP 404)`.
An empty body prints `Body can't be blank` and exits with status 1.

### Issue comment list

`issue comment list IDENTIFIER` prints the comments of one of your
issues, oldest first. Each comment has a header line with its id after
`#`, its creation time exactly as the server sends it, and then the body.
A comment that you made with an API token adds `via` and the name of the
token to the header. A comment that you edited ends the header with
`(edited)`. A blank line separates two comments.

```sh
$ hprb issue comment list INFRA-12
#1 2026-12-01T10:00:00.000Z (edited)
Start with the staging keys.

#2 2026-12-02T10:00:00.000Z via agent
Fixed in the next deploy.
```

When the issue has no comments, it prints `No comments.`. With `--json`,
it prints one line with the `id`, `body`, `created_at`, `updated_at` and
`via` of each comment:

```json
{"comments":[{"id":1,"body":"Start with the staging keys.","created_at":"2026-12-01T10:00:00.000Z","updated_at":"2026-12-01T10:00:00.000Z","via":null}]}
```

### Issue create

`issue create` creates an issue in one of your projects and prints its
identifier, such as `INFRA-13`, and its web address. The new issue gets
the next number in its project and sits at the top of the project, as an
issue from the web UI does. A script can capture the identifier with
`id=$(hprb issue create ... | head -1)`.

```sh
$ hprb issue create --project infra --title "Rotate the backup keys"
INFRA-13
URL: https://app.jutonz.com/issues/INFRA-13
```

| Flag | What it does |
| ---- | ------------ |
| `--project KEY` | The project of the issue. Required. You can write the key in any letter case. |
| `--title TITLE` | The title of the issue. Required. |
| `--status KEY` | The status of the issue. Use the short names, such as `in_progress`. Without this flag, the issue starts in `backlog`. |
| `--description TEXT` | The description of the issue, as Markdown. |
| `--description-file PATH` | Read the description from a file. Write `-` to read all of stdin. |
| `--label NAME` | Give the issue this label. Repeat the flag for more labels. The label must exist. |
| `--parent IDENTIFIER` | The parent issue, such as `INFRA-9`. It must be in the same project. |

You cannot give `--description` together with `--description-file`.
Without both flags, the issue has an empty description. Text that is not
valid UTF-8 is refused. Each `--label` is one whole name, so a name with a
comma stays one label. When a label does not exist, the command prints
`Unknown Label: NAME`, creates no issue, and exits with status 1. Use
`label create` to make a label first.

```sh
$ hprb issue create --project INFRA --title "Fix the restore job" \
    --status ready --description-file notes.md
$ cat notes.md | hprb issue create --project INFRA --title "Notes" \
    --description-file -
```

The command prints the identifier on the first line and
`URL: ADDRESS` on the second line. The address is the web page of the
new issue. When the issue has a parent, it prints `Parent: IDENTIFIER`
on the next line. When the issue
has labels, it prints `Labels: A, B, C` after that. A script that reads
the whole output as an identifier must take the first line, or use
`--json`.

With `--json`, it prints one line with the new issue, in the same shape
as `issue view --json`, without `sub_issues` and `links`:

```json
{"issue":{"identifier":"INFRA-13","title":"Rotate the backup keys","status":"backlog","project_key":"INFRA","pr_url":null,"description":"","parent":null,"labels":[],"url":"https://app.jutonz.com/issues/INFRA-13"}}
```

When the server refuses the issue, the command prints each message on
its own line and exits with status 1. When the project key is not one of
yours, it prints `Project not found (HTTP 404)`.

```sh
$ hprb issue create --project INFRA --title " " --status bogus
hprb: Title can't be blank
hprb: Status is not included in the list
```

### Issue delete

`issue delete IDENTIFIER` deletes one of your issues. The command asks for
no confirmation and reads no stdin. It prints nothing and exits with
status 0.

```sh
$ hprb issue delete INFRA-12
```

With `--json`, it prints one line with the deleted issue, in the same shape
as `issue update`. The deletion cannot be undone. It also deletes the
comments, labels on the issue, links and activity of the issue. Each
sub-issue stays, with no parent issue. When no issue of yours has the
identifier, the command prints `Issue not found (HTTP 404)`. A second
delete of the same issue prints the same message.

### Issue link add

`issue link add IDENTIFIER TYPE OTHER` links one of your issues to
another issue. TYPE is `blocks`, `blocked_by`, `related`, `duplicate_of`
or `duplicated_by`. The command prints the link as a sentence, with the
identifiers as you typed them.

```sh
$ hprb issue link add INFRA-12 blocks INFRA-14
INFRA-12 blocks INFRA-14
$ hprb issue link add INFRA-12 blocked_by INFRA-9
INFRA-12 is blocked by INFRA-9
$ hprb issue link add INFRA-12 related OPS-4
INFRA-12 is related to OPS-4
$ hprb issue link add INFRA-12 duplicate_of INFRA-9
INFRA-12 is a duplicate of INFRA-9
$ hprb issue link add INFRA-9 duplicated_by INFRA-12
INFRA-9 is duplicated by INFRA-12
```

A `duplicate_of` link marks the first issue as the duplicate. When that
issue is open, the server moves it to Cancelled.

Any other TYPE, such as `blocked-by`, prints the usage text and exits
with status 2. The command sends no request in that case. When the
server refuses the link, for example for a link to the same issue or a
link that exists, the command prints the message and exits with status 1.
With `--json`, it prints one line with the link:

```json
{"link":{"type":"related","issue":{"identifier":"OPS-4","title":"Move the vault","status":"in_progress"}}}
```

### Issue list

`issue list` prints one line per issue, newest first. Each line has the
identifier padded to the longest identifier, two spaces, the status
padded to the longest status, two spaces, and the title. By default, the
command leaves out the issues that are Done or Cancelled.

```sh
$ hprb issue list
INFRA-12  in_progress  Rotate the backup keys
HP-3      backlog      Add a footer
```

| Flag | What it does |
| ---- | ------------ |
| `--project KEY` | Show only the issues of one project. You can write the key in any letter case. |
| `--status LIST` | Show only the issues in these statuses, such as `ready` or `ready,in_review`. Use the short names, such as `in_progress`. Done and Cancelled are allowed. |
| `--all` | Show the issues in every status. |
| `--search TEXT` | Show only the issues whose title, description or identifier contains the text, in any letter case. It combines with the other flags, so it leaves out closed issues unless you add `--all` or `--status`. |
| `--label NAME` | Show only the issues that have this label. You can write the name in any letter case. Repeat the flag to show only the issues that have every one of the labels. It combines with the other flags, so it leaves out closed issues unless you add `--all` or `--status`. |

You cannot give `--all` together with `--status`. When the project key,
a status or a label name is not known, or a label name is blank, the
command prints the error from the server
and exits with status 1. When no issue matches, it prints `No issues.`.
The text has no web address. With `--json`, it prints one line with the
same fields for each issue as `issue view --json`, except `parent`,
`labels`, `sub_issues` and `links`. Each issue has a `url`, the web
address of the issue, after `description`:

```json
{"issues":[{"identifier":"INFRA-12","title":"Rotate the backup keys","status":"in_progress","project_key":"INFRA","pr_url":null,"description":"Rotate the keys.","url":"https://app.jutonz.com/issues/INFRA-12"}]}
```

### Issue update

`issue update IDENTIFIER` changes one of your issues and prints its
identifier, such as `INFRA-12`, and its web address. It changes only the
fields that you give a flag for. It cannot move the issue to another project.

```sh
$ hprb issue update infra-12 --status in_review \
    --pr-url https://github.com/jutonz/homepage-rb/pull/2
INFRA-12
URL: https://app.jutonz.com/issues/INFRA-12
```

| Flag | What it does |
| ---- | ------------ |
| `--title TITLE` | The new title. It cannot be empty. |
| `--status KEY` | The new status. Use the short names, such as `in_progress`. |
| `--pr-url URL` | The new PR URL. It must start with `http://` or `https://`. Write `""` to clear it. |
| `--description TEXT` | The new description, as Markdown. Write `""` to clear it. |
| `--description-file PATH` | Read the description from a file. Write `-` to read all of stdin. |
| `--add-label NAME` | Add a label and keep the other labels. Repeat the flag for more labels. |
| `--remove-label NAME` | Remove a label and keep the other labels. Repeat the flag for more labels. |
| `--parent IDENTIFIER` | Set the parent issue. Write `""` to clear it. |

With `--add-label` or `--remove-label`, the command first reads the
issue, and then sends the full set of labels. Label names match without
regard to letter case, so `--add-label bug` keeps a label `Bug` as it is,
and `--remove-label bug` removes it. A name that the issue does not have
changes nothing, and the command still exits with status 0. A label that
does not exist prints `Unknown Label: NAME`, keeps the labels as they
are, and exits with status 1. You cannot add and remove the same name in
one command: the command prints
`--add-label and --remove-label both name NAME` and exits with status 2.
The `--parent` value must be in the same project and must not make a loop,
or the command prints the message from the server and exits with status 1.

The command prints the identifier on the first line, then
`URL: ADDRESS`, then `Parent:` and `Labels:` lines as `issue create`
does.

You must give at least one of these flags. Without one, the command
prints `nothing to update` and the usage text, and exits with status 2.
You cannot give `--description` together with `--description-file`.
The command checks these rules before it reads your login, so a usage
error needs no login and sends no request.

With `--json`, it prints one line with the changed issue, in the same
shape as `issue view --json`, without `sub_issues` and `links`. When the
server refuses the change, the command prints each message on its own
line and exits with status 1. When no issue of yours has the identifier,
it prints `Issue not found (HTTP 404)`.

```sh
$ hprb issue update INFRA-12 --title ""
hprb: Title can't be blank
```

### Issue view

`issue view IDENTIFIER` shows one of your issues. The identifier is the
project key, a hyphen, and the issue number, such as `INFRA-12`. You can
write the key in any letter case. The command prints the identifier and
the title, the web address, the status, the PR URL when the issue has
one, the parent issue and the labels when it has them, the Sub-issues,
the issue links, and then the description as Markdown.

```sh
$ hprb issue view infra-12
INFRA-12  Rotate the backup keys
URL: https://app.jutonz.com/issues/INFRA-12
Status: in_progress
PR: https://github.com/jutonz/homepage-rb/pull/1
Parent: INFRA-9
Labels: Backup, Security

Sub-issues (1 of 2 closed):
  INFRA-15  done         Rotate the staging keys
  INFRA-16  in_progress  Rotate the vault keys
Blocks:
  INFRA-14  backlog      Restart the backup job
Blocked by:
  INFRA-9   done         Audit the vault
Related:
  OPS-4     in_progress  Move the vault
Duplicate of:
  INFRA-20  backlog      Same bug
Duplicated by:
  INFRA-21  ready        Copy of this bug

Rotate the keys, then check the restore job.
```

The Sub-issues block lists the direct Sub-issues of the issue, in the
order of their numbers. Its heading counts the Sub-issues that are Done
or Cancelled, as in `Sub-issues (1 of 2 closed):`. Each row has the
identifier, the status and the title of one Sub-issue. The columns line
up within the block, not with the link rows. The block comes after the
`Parent:` and `Labels:` lines and before the links, in the same section.
When the issue has no Sub-issues, the command leaves out the whole block.

The links come in groups with the labels `Blocks:`, `Blocked by:`,
`Related:`, `Duplicate of:` and `Duplicated by:`, in that order. A
group with no links has no heading. Each
row has the identifier, the status and the title of the other issue.
The columns line up under every heading. When the server sends a link
type that this CLI does not know, the command prints it as a group
after the known groups, with the type as the label. When the issue has
no links, the command leaves out the whole block.

The status is the short name, such as `in_progress`. The labels join with
a comma and a space, so a label with a comma in its name reads like two
labels; `--json` keeps them apart. When the issue has no PR URL, no
parent, no labels or no description, the command leaves out that part. When no
issue has the identifier, it prints `Issue not found`. An identifier
that a move or a key change made stale also finds nothing. With
`--json`, it prints one line with the identifier, title, status, project
key, PR URL, the description as Markdown, `parent` (an identifier or
`null`), `labels` (an array of names), `url` (the web address of the issue),
`sub_issues` and `links`. The `sub_issues` value is an array in the order
that the server sends. Each entry has the identifier, title and status of
one Sub-issue. The `links` value
is an array in the order that the server sends. Each entry has the link
`type` and the identifier, title and status of the other issue:

```json
{"issue":{"identifier":"INFRA-12","title":"Rotate the backup keys","status":"in_progress","project_key":"INFRA","pr_url":null,"description":"Rotate the keys.","parent":"INFRA-9","labels":["Backup","Security"],"url":"https://app.jutonz.com/issues/INFRA-12","sub_issues":[{"identifier":"INFRA-15","title":"Rotate the staging keys","status":"done"},{"identifier":"INFRA-16","title":"Rotate the vault keys","status":"in_progress"}],"links":[{"type":"blocks","issue":{"identifier":"INFRA-14","title":"Restart the backup job","status":"backlog"}}]}}
```

### Label list

`label list` prints the name of each of your labels, one per line, in
name order. When you have no labels, it prints `No labels.`. With
`--json`, it prints one line with the name of each label:

```json
{"labels":[{"name":"Backup"},{"name":"Security"}]}
```

### Label create

`label create NAME` creates a label and prints its name. With `--json`,
it prints `{"label":{"name":"Backup"}}`. Label names are unique without
regard to letter case, so a name that exists in another case prints
`Name has already been taken` and exits with status 1. A name that is too
long is refused in the same way.

```sh
$ hprb label create Backup
Backup
```

### Project list

`project list` prints one line per project, in name order. Each line has
the key, padded to the longest key, two spaces, and the name. Use it to
find the keys that issue identifiers start with.

```sh
$ hprb project list
HP     Homepage
INFRA  Infrastructure
```

When you have no projects, it prints `No projects.`. With `--json`, it
prints one line with the `key` and `name` of each project:

```json
{"projects":[{"key":"HP","name":"Homepage"},{"key":"INFRA","name":"Infrastructure"}]}
```

### Global options

- `--json` prints JSON. `whoami` and `login` print
  `{"url": "...", "user": {"id": 1, "email": "..."}}`, and
  `gallery list`, `issue comment add`, `issue comment delete`,
  `issue comment edit`, `issue comment list`,
  `issue create`, `issue delete`, `issue link add`, `issue list`,
  `issue update`,
  `issue view`, `label create`, `label list` and `project list` print the
  shapes above.
  You can also give it after the command.
- `--version` prints the version.
- `-h` and `--help` print the top-level help. After a group or a
  command, they print the help of that group or command.

## Import from Linear

`cli/bin/import-linear` copies every issue of one Linear team into one Project
in the app. It is a Ruby script. It uses only the Ruby standard library,
and it runs the `linear` and `hprb` commands, so both must be on your
`PATH`. Run it from a checkout of this repository:

```sh
cli/bin/import-linear --team HPRB --project HPRB --dry-run
cli/bin/import-linear --team HPRB --project HPRB
```

| Flag | What it does |
| ---- | ------------ |
| `--team KEY` | The Linear team key. Required. |
| `--project KEY` | The key of the Project in the app, in any letter case. Required. |
| `--dry-run` | Read everything and write nothing. |
| `-h`, `--help` | Print the help and exit with status 0. |

Each issue becomes an Issue with the same number, so `HPRB-57` in Linear
becomes `P-57` in Project `P`. A number that Linear does not have becomes
a Cancelled Issue titled `Missing from Linear`. Each Issue gets the title,
the description, the status, the Labels, the Parent Issue, the Issue
links, the pull request URL and the Comments of the Linear issue. The last
line of each description is `Migrated from Linear: <url>`. The script
creates the Issues first, then the Parent Issues and the Issue links, then
the Comments.

A run that stops partway is safe to start again. The second run changes
only what differs from Linear. It never deletes a Comment or an Issue
link.

### Dry run

`--dry-run` runs every read and every check, and it makes no write. It
prints one line for each planned `label`, `create`, `placeholder` and
`update`, then `Dry run: nothing was written.`, then the summary. It
prints each skipped item as a warning on stderr. It reports the same
conflicts and over-limit fields as a real run, and it exits with status 1
when it finds any.

The summary has one line for each count:

```
Issues created: 3
Issues updated: 0
Placeholders created: 1
Labels created: 1
Comments added: 2
Issue links added: 1
Warnings: 0
```

### Set up a dedicated API token

Every write goes through `hprb`, so the Issues, Comments and Labels belong
to the owner of the token that `hprb` uses. Use a token that is only for
the import:

1. Create a token named `linear-import` in the app at Settings → API →
   Tokens (`/settings/api/tokens`).
2. Run the script with `HPRB_API_TOKEN=<token>`, or run `hprb login` with
   that token first.

Each imported Comment then shows `via linear-import`. You can tell the
imported Comments from your own.

### What stops a run

The script writes nothing, prints each problem on stderr, and exits with
status 1 when it finds one of these:

- `hprb` is older than 0.11.1.
- The Project has an Issue at an imported number that this script did not
  make. The script knows its own Issues by the backlink on the last line
  of the description, or by the text of a placeholder.
- The Project has no Issue at a number below its highest Issue. The app
  never reuses a number, so the script cannot fill it.
- A title is longer than 255 characters, a Comment is longer than 25,000
  characters, or a Label name is longer than 50 characters. The script
  never shortens text.
- The team or the Project does not exist, or `linear` or `hprb` fails.
- An Issue gets another number than the one that the script expects.

A usage error exits with status 2 and calls neither command.

## Settings

`hprb` uses the first value that it finds, in this order:

| Setting | Sources                                                   |
| ------- | --------------------------------------------------------- |
| URL     | `--url`, `HPRB_URL`, config file, `https://app.jutonz.com` |
| Token   | `HPRB_API_TOKEN`, config file                             |

`hprb` uses the macOS bundle `/etc/ssl/cert.pem` to verify TLS
certificates. Set `SSL_CERT_FILE` or `SSL_CERT_DIR` to use a different
bundle.

## Exit status

| Status | Meaning                                         |
| ------ | ----------------------------------------------- |
| 0      | Success.                                        |
| 1      | An error, such as a bad token or no connection. |
| 2      | A usage error, such as an unknown command.      |

Errors go to stderr with the prefix `hprb:`.

## Tests

The specs run under CRuby with the app's specs:

```sh
mise exec -- bin/rspec cli/spec
```

`bin/mutate` mutates the lines of `cli/lib/` that a branch changed. It runs
every spec under `cli/spec/hprb/`, without Rails. Name a spec under
`cli/spec/hprb/` to run only that spec. Each CLI example has a time limit of
3 seconds, so a mutation that makes the CLI loop counts as caught.

The parity suite runs each case under CRuby and under the native
binary, and compares stdout, stderr, and the exit status. Build the
binary first:

```sh
ruby cli/parity/run.rb
```

The `hprb CLI` workflow in `.github/workflows/cli.yml` runs the parity
suite on Linux. It builds and checks the release binary on macOS only when
a release is due.

## Release

An hprb change bumps only the patch version, for example 0.13.0 to
0.13.1.

A release needs only the new version in `lib/hprb/version.rb` and in the
version specs, merged to `main`.

1. Set the new version in `lib/hprb/version.rb` and in the version
   specs, and merge that change.
2. Wait for the `hprb CLI` workflow. After the build and the parity
   suite pass, it asks the binary for its version. When `origin` has no
   `cli-v<version>` tag, it creates that tag on the merge commit and a
   GitHub release with the binary, its checksum, and `hprb.rb`.
3. The workflow then compares the version in `Formula/hprb.rb` in
   `jutonz/homebrew-tap` with the new version. When they differ, it
   commits the release's `hprb.rb` to the tap's `main`. Users get the
   release when that push lands.

The workflow pushes to the tap with a deploy key. The key has write
access to `jutonz/homebrew-tap` only, and its private half is the
repository secret `HOMEBREW_TAP_DEPLOY_KEY`. Only the `tap` job reads it.

A failed release or tap update retries with a re-run of the failed run.
A push that does not touch `cli/**` starts no run.

To release by hand, tag the merge and push the tag:
`git tag cli-vX.Y.Z origin/main && git push origin cli-vX.Y.Z`. The
workflow builds, creates the release for that tag, and updates the tap.
It fails when the tag does not match the version in `lib/hprb/version.rb`.

## Further reading

- `docs/spinel.md`: the Spinel pin, the static OpenSSL link, and traps.
- `docs/adr/0004-spinel-for-the-hprb-cli.md`: why the CLI uses Spinel.
