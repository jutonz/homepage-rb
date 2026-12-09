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

| Command  | What it does                                   |
| -------- | ---------------------------------------------- |
| `login`  | Check an API token and save it with the URL.   |
| `whoami` | Show the URL and the email of the token owner. |
| `gallery list` | List the id and name of your visible galleries. |
| `gallery upload` | Upload files to one of your galleries. |
| `issue create` | Create an issue in one of your projects. |
| `issue list` | List your open issues, newest first. |
| `issue update` | Change the title, status, PR URL or description of an issue. |
| `issue view` | Show one issue by its identifier. |
| `project list` | List the key and name of your projects. |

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

### Issue create

`issue create` creates an issue in one of your projects and prints its
identifier, such as `INFRA-13`. The new issue gets the next number in its
project and sits at the top of the project, as an issue from the web UI
does. A script can capture the identifier with `id=$(hprb issue create
...)`.

```sh
$ hprb issue create --project infra --title "Rotate the backup keys"
INFRA-13
```

| Flag | What it does |
| ---- | ------------ |
| `--project KEY` | The project of the issue. Required. You can write the key in any letter case. |
| `--title TITLE` | The title of the issue. Required. |
| `--status KEY` | The status of the issue. Use the short names, such as `in_progress`. Without this flag, the issue starts in `backlog`. |
| `--description TEXT` | The description of the issue, as Markdown. |
| `--description-file PATH` | Read the description from a file. Write `-` to read all of stdin. |

You cannot give `--description` together with `--description-file`.
Without both flags, the issue has an empty description. Text that is not
valid UTF-8 is refused.

```sh
$ hprb issue create --project INFRA --title "Fix the restore job" \
    --status ready --description-file notes.md
$ cat notes.md | hprb issue create --project INFRA --title "Notes" \
    --description-file -
```

With `--json`, it prints one line with the new issue, in the same shape
as `issue view --json`:

```json
{"issue":{"identifier":"INFRA-13","title":"Rotate the backup keys","status":"backlog","project_key":"INFRA","pr_url":null,"description":""}}
```

When the server refuses the issue, the command prints each message on
its own line and exits with status 1. When the project key is not one of
yours, it prints `Project not found (HTTP 404)`.

```sh
$ hprb issue create --project INFRA --title " " --status bogus
hprb: Title can't be blank
hprb: Status is not included in the list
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

You cannot give `--all` together with `--status`. When the project key
or a status is not known, the command prints the error from the server
and exits with status 1. When no issue matches, it prints `No issues.`.
With `--json`, it prints one line with the same fields for each issue as
`issue view --json`:

```json
{"issues":[{"identifier":"INFRA-12","title":"Rotate the backup keys","status":"in_progress","project_key":"INFRA","pr_url":null,"description":"Rotate the keys."}]}
```

### Issue update

`issue update IDENTIFIER` changes one of your issues and prints its
identifier, such as `INFRA-12`. It changes only the fields that you give
a flag for. It cannot move the issue to another project, and it does not
change labels.

```sh
$ hprb issue update infra-12 --status in_review \
    --pr-url https://github.com/jutonz/homepage-rb/pull/2
INFRA-12
```

| Flag | What it does |
| ---- | ------------ |
| `--title TITLE` | The new title. It cannot be empty. |
| `--status KEY` | The new status. Use the short names, such as `in_progress`. |
| `--pr-url URL` | The new PR URL. It must start with `http://` or `https://`. Write `""` to clear it. |
| `--description TEXT` | The new description, as Markdown. Write `""` to clear it. |
| `--description-file PATH` | Read the description from a file. Write `-` to read all of stdin. |

You must give at least one of these flags. Without one, the command
prints `nothing to update` and the usage text, and exits with status 2.
You cannot give `--description` together with `--description-file`.
The command checks these rules before it reads your login, so a usage
error needs no login and sends no request.

With `--json`, it prints one line with the changed issue, in the same
shape as `issue view --json`. When the server refuses the change, the
command prints each message on its own line and exits with status 1.
When no issue of yours has the identifier, it prints
`Issue not found (HTTP 404)`.

```sh
$ hprb issue update INFRA-12 --title ""
hprb: Title can't be blank
```

### Issue view

`issue view IDENTIFIER` shows one of your issues. The identifier is the
project key, a hyphen, and the issue number, such as `INFRA-12`. You can
write the key in any letter case. The command prints the identifier and
the title, the status, the PR URL when the issue has one, the issue
links, and then the description as Markdown.

```sh
$ hprb issue view infra-12
INFRA-12  Rotate the backup keys
Status: in_progress
PR: https://github.com/jutonz/homepage-rb/pull/1

Blocks:
  INFRA-14  backlog      Restart the backup job
Blocked by:
  INFRA-9   done         Audit the vault
Related:
  OPS-4     in_progress  Move the vault

Rotate the keys, then check the restore job.
```

The links come in groups with the labels `Blocks:`, `Blocked by:` and
`Related:`, in that order. A group with no links has no heading. Each
row has the identifier, the status and the title of the other issue.
The columns line up under every heading. When the server sends a link
type that this CLI does not know, the command prints it as a group
after the known groups, with the type as the label. When the issue has
no links, the command leaves out the whole block.

The status is the short name, such as `in_progress`. When the issue has
no PR URL or no description, the command leaves out that part. When no
issue has the identifier, it prints `Issue not found`. An identifier
that a move or a key change made stale also finds nothing. With
`--json`, it prints one line with the identifier, title, status, project
key, PR URL, the description as Markdown, and `links`. The `links` value
is an array in the order that the server sends. Each entry has the link
`type` and the identifier, title and status of the other issue:

```json
{"issue":{"identifier":"INFRA-12","title":"Rotate the backup keys","status":"in_progress","project_key":"INFRA","pr_url":null,"description":"Rotate the keys.","links":[{"type":"blocks","issue":{"identifier":"INFRA-14","title":"Restart the backup job","status":"backlog"}}]}}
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
  `gallery list`, `issue create`, `issue list`, `issue update`,
  `issue view` and `project list` print the shapes above.
  You can also give it after the command.
- `--version` prints the version.
- `-h` and `--help` print the usage text.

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

The `hprb CLI` workflow in `.github/workflows/cli.yml` builds the binary
and runs the parity suite on macOS.

## Release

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
