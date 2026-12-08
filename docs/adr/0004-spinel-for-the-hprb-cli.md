# 4. Spinel for the hprb CLI

Date: 2026-11-24

## Status

Accepted.

## Context

`hprb` must install on another Mac through Homebrew as one file, with no
Ruby on that machine (HPRB-167). The team wants to write it in Ruby and
test it with RSpec, like the rest of this repository.

## Decision

**Compile `cli/` with Spinel at a pinned Spinel release, and link
OpenSSL statically.** The pin lives in `cli/.spinel-version`. `cli/bin/build`
derives the link line from `spinel --print-build`, swaps `-lssl` and
`-lcrypto` for the static archives, and fails when `otool -L` lists any
library but `libSystem`. The binary was 7.7 MB at the first pin.

```
$ otool -L cli/build/hprb
cli/build/hprb:
	/usr/lib/libSystem.B.dylib (compatibility version 1.0.0, ...)
$ ls -la cli/build/hprb
-rwxr-xr-x@ 1 justin  staff  7708888 Nov 24 16:33 cli/build/hprb
```

The specs run under CRuby, from the repository root, in the existing
unit test job. A second workflow, `.github/workflows/cli.yml`, builds the
pinned Spinel on macOS and runs a parity suite. The suite runs each case
under CRuby and under the native binary against stub HTTP and TLS
servers, and fails on any difference in stdout, stderr, exit status, or
the config file.

## Why not tebako

tebako packs a full CRuby and a file system image into the executable,
so each release would carry a Ruby runtime. Spinel emits native code and
the binary holds no runtime. This repository has not measured the size
or the start-up time of a tebako build, so this ADR gives no numbers for
it.

## Consequences

**Spinel accepts a subset of Ruby.** The CLI cannot use `eval`,
`method_missing`, or a `send` with a name computed at run time.

**A missing method compiles and fails only at run time.** CRuby specs
cannot see this class of bug, so the parity suite is the check that the
native binary behaves like the CRuby run.

**The pin is a Spinel release.** The first pin was a master commit,
because the release `2026.10.25` had no `body_stream`, which a streamed
upload needs. On 2026-12-08, the pin moved to the Spinel release
`2026.11.29`, which has `body_stream`. A return to a master pin needs a
new ADR.

**`net/http` has no proxy and no redirects.** The client reports a
redirect as an error and ignores `HTTPS_PROXY`.

**The static build needs a CA fallback.** Without `SSL_CERT_FILE` or
`SSL_CERT_DIR`, the static build trusts only a Homebrew path compiled
into libcrypto. `Hprb::TrustStore` sets `SSL_CERT_FILE` to
`/etc/ssl/cert.pem` when it finds neither variable. The binary does not
read the macOS Keychain, so a certificate that only the Keychain trusts
is not trusted.

See [docs/spinel.md](../spinel.md) for the traps that the spike found.
