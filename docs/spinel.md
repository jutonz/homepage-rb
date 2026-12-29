# Spinel

[Spinel](https://github.com/matz/spinel) is the ahead-of-time compiler
that builds the `hprb` CLI
([HPRB-167](https://linear.app/jt-project42/issue/HPRB-167)). It
compiles a subset of Ruby to C, and then the system `cc` compiles the C
to a native executable. The executable holds no Ruby runtime.

This file records what a spike on 2026-11-24 proved, and the traps it
found. Read it before you change the Spinel pin or add a `require` to the
CLI.

## Which Spinel

Pin Spinel to a Spinel release. The pin file `cli/.spinel-version` holds
the Spinel release name. `cli/bin/install-spinel`, the CI workflow, and
the Rails app read that file, so read it for the current value.

Each week, the app compares the pin with the latest Spinel release of
matz/spinel. When that release is later, the app opens one HPRB issue,
a Spinel release notice, titled `Upgrade Spinel to <name>`. The app
never changes the pin. If you move or rename the pin file, update
`Spinel::ReleaseNotice::PIN_PATH` and the `.dockerignore` exception.

On 2026-11-24, the pin was the master commit `d64ba6a`. The newest
Spinel release then, `2026.10.25`, lacked what the CLI needed:

- That release's `net/http` had no `body_stream`, no
  `Net::WriteTimeout`, and no `write_timeout:`. A streamed upload
  compiled without error and then raised `NoMethodError: body_stream=`
  at run time.
- That release also emitted invalid C for the bundled `JSON.dump` when a
  program required `json`, `net/http`, `openssl`, and `optparse`
  together.

On 2026-12-08, the pin moved to the Spinel release `2026.11.29`, which
includes both fixes. On 2026-12-28, the pin moved to the Spinel release
`2026.12.22.1`. A return to a master pin needs a new ADR.

## Upgrade Spinel

1. Read the release notes of the new Spinel release. Look for removed
   flags and for forms that Spinel now refuses.
2. Write the new Spinel release name in `cli/.spinel-version`.
3. Build Spinel, `hprb`, and the certificate probe, and run the parity
   suite and the probe on your machine. Run these commands from the
   repository root:

   ```sh
   cli/bin/install-spinel "$HOME/spinel"
   export SPINEL_PREFIX="$HOME/spinel"
   cli/bin/build
   cli/bin/build parity/cert_probe.rb build/cert_probe
   ruby cli/parity/run.rb
   ruby cli/parity/cert_probe_run.rb cli/build/cert_probe
   ```
4. Raise the patch number in `cli/lib/hprb/version.rb`, and in the
   version specs.
5. Open a pull request. The Linux parity check decides if the upgrade
   is good.

## Build on Linux

Linux (Ubuntu 24.04 arm64) is a supported build host for the parity
check. It is not a host for a release.

- Install `libssl-dev` before you build Spinel. Without it, Spinel drops
  its `openssl` package with no message, and `hprb` cannot link.
- `cli/bin/build` finds the static OpenSSL archives with
  `cc -print-file-name`.
- GNU ld needs the generated C file before the archives. With the
  archives first, the link fails on `sp_IntArray_pack`.
- The static binary was 9.9 MB on the rig.
- The `login no route` parity case uses `224.0.0.1` on Linux. Linux
  refuses a TCP connect to a multicast address before it sends a packet.
  A unicast address such as `0.0.0.1` leaves the host, so the network
  decides: Docker refuses it and a GitHub runner drops it.

## Build Spinel

```sh
git clone https://github.com/matz/spinel.git
cd spinel
git checkout "$(cat /path/to/homepage-rb/cli/.spinel-version)"
make deps
make -j8
make install PREFIX="$PREFIX"
```

- `make deps` downloads the `prism` gem from rubygems.org.
- The Makefile finds a keg-only Homebrew `openssl@3` through
  `brew --prefix openssl@3`. The `openssl` package exists only if the
  libssl headers are present when you build Spinel. Without them, the
  Makefile drops the package and prints no message. The `hprb` build
  then fails on the missing `sp_openssl.o`.
- Spinel is not a gem and has no prebuilt binaries. You must build it
  from source.

## Compile a program

```sh
spinel exe/hprb.rb -o build/hprb
```

Spinel resolves `require` and `require_relative` at compile time, so the
command needs no `-I`. At 2026.11.29, a compile of `hprb` with `spinel`
takes about 13 seconds of wall time and 37 seconds of CPU time. A build
through `cli/bin/build` takes about 37 seconds of wall time.

- Write `--jobs=1`. The form `--jobs 1` produces no binary.
- `--cc="cc -Wno-error=..."` does not turn a C error into a warning.
  It is not a workaround for a code generation bug.

## Link OpenSSL statically

By default, the binary loads `libssl.3.dylib` and `libcrypto.3.dylib`
from `/opt/homebrew/opt/openssl@3/lib` by absolute path. If Homebrew
upgrades or removes `openssl@3`, the binary does not start. Ship the
static build instead.

```sh
P="$PREFIX/lib/spinel"
O=/opt/homebrew/opt/openssl@3/lib
spinel exe/hprb.rb -c -o build/hprb.c --force
cc -O2 -ffp-contract=off -falign-functions=64 -falign-loops=64 \
  -DSP_INT_OVERFLOW_MODE_RAISE \
  -I"$P/lib" -I"$P/lib/regexp" \
  build/hprb.c \
  "$P/packages/json/sp_json.o" "$P/packages/openssl/sp_openssl.o" \
  "$P/packages/stringio/sp_stringio.o" "$P/packages/zlib/sp_zlib.o" \
  "$P/lib/libspinel_rt.a" "$O/libssl.a" "$O/libcrypto.a" -lm \
  -Wl,-dead_strip -o build/hprb-static
```

- `spinel exe/hprb.rb --print-build` prints the flags, the package
  objects, and the libraries. The list of package `.o` files depends on
  what the program requires, so run `--print-build` again after you
  change a `require`. `cli/bin/build` reads that output, so a new
  `require` needs no script change. For the `hprb` CLI the list has no
  `sp_stringio.o`.
- `-Wl,-dead_strip` does not come from `--print-build`. It removes unused
  code: at the first pin, without it the binary grew from 7.7 MB to
  9.0 MB.
  `-ffunction-sections` and `-fdata-sections` change the size by 8 bytes
  here, so `cli/bin/build` leaves them out.
- At 2026.11.29, the static binary is 8.0 MB (7.1 MB stripped) and links
  only `libSystem`. The dynamic binary is 4.2 MB.

## Certificates

Spinel's `openssl` package reads no environment variables. OpenSSL
itself reads `SSL_CERT_FILE` in `SSL_CTX_set_default_verify_paths`.
When `SSL_CERT_FILE` is not set, OpenSSL reads the path compiled into
it, which is `/opt/homebrew/etc/openssl@3/cert.pem`. The static build
compiles that path into the binary. It does not use the macOS Keychain.

A machine without Homebrew `openssl@3` fails certificate verification
unless something sets `SSL_CERT_FILE`. `Hprb::TrustStore.prepare` sets it
to `/etc/ssl/cert.pem`, the bundle that macOS ships, when the env has
neither `SSL_CERT_FILE` nor `SSL_CERT_DIR` and that file exists. A value
that the user sets wins.

The spike tested both halves of this:

- A program can set `SSL_CERT_FILE` in its own `ENV` after it starts.
  The native binary reads the variable at connect time. With
  `SSL_CERT_FILE` unset at start, a probe that called `prepare` with the
  stub CA path trusted the stub server, and a probe that skipped
  `prepare` failed with `certificate verify failed`.
- With `env -i` and no `SSL_CERT_FILE`, the native binary set it to
  `/etc/ssl/cert.pem` and reached the live server. With
  `SSL_CERT_FILE=/nonexistent` it failed with `certificate verify
  failed`, so a value that the user sets is not replaced.

`SSL_CERT_DIR` works too. A parity case and a certificate probe case
point it at a directory of hashed CA files, and the native binary
trusts the stub server and leaves `SSL_CERT_FILE` unset.

CRuby needs a fresh store. CRuby fills its default `OpenSSL::X509::Store`
when `openssl` loads, so a later write to `SSL_CERT_FILE` does not reach
it. `Hprb::Client` gives each TLS connection a new store with
`set_default_paths`, and then both runtimes read the variable at connect
time. `cli/parity/cert_probe_run.rb` checks this in CI.

CRuby with `SSL_CERT_FILE=/nonexistent` still verified
`app.jutonz.com`, even with an empty store. The spike did not find the
other trust source that CRuby uses. The parity suite uses only its own
stub CA, so this does not touch it.

Verification is on by default. A self-signed certificate, an untrusted
CA, and a hostname mismatch each fail with `certificate verify failed`.

## Source changes Spinel needs

The same source must run under CRuby, because the specs run under
CRuby. These changes work under both.

**Set the length as a header.** `request.content_length = total` raises
`NoMethodError`. Write `request["Content-Length"] = total.to_s`.

**Give a body stream `readpartial`.** Spinel's `net/http` calls
`readpartial(16384)` on a `body_stream`. A custom stream must define
`readpartial(length, outbuf = nil)` and raise `EOFError` at the end.

```ruby
def readpartial(length, outbuf = nil)
  chunk = read(length, outbuf)
  raise EOFError, "end of file reached" if chunk.nil?
  chunk
end
```

**Rescue `Errno::EPIPE`.** When the server resets the connection during
an upload, Spinel raises `Errno::EPIPE`. CRuby raises
`Errno::ECONNRESET`. Rescue both.

**Treat `SSLError` after the handshake as a dropped connection.** When
the server resets an HTTPS connection during a request, Spinel raises
`OpenSSL::SSL::SSLError` from `SSL_write` or `SSL_read`. CRuby raises
`Errno::ECONNRESET`. `Net::HTTP#start` finishes the handshake before it
runs its block, so an `SSLError` inside the block is a lost connection.

## What works

The spike compiled each of these and ran it as a native binary:

- A streamed multipart upload of a 50 MB file, with a byte-for-byte
  sha256 match. Peak memory was 8.5 MB, so the binary does not read
  the file into memory. Progress output appeared incrementally.
- HTTPS with certificate verification, and `JSON.parse` of the body.
- An `OptionParser` subcommand tree, `File` reads and writes, a config
  file written with mode 0600, `ENV`, and `exit` with a status.
- A parsed JSON hash that holds an array of hashes. The native binary
  checks each entry with `is_a?`, copies the known keys, groups the
  entries with `map`, `uniq`, `select` and `reject`, and writes the array
  again with `JSON.generate`. It matched CRuby byte for byte.
- Keyword arguments, `sum(&:size)`, `String#replace`, `format`, `warn`,
  custom exception classes, and `rescue` of a splatted constant list.

18 of 20 parity cases matched CRuby byte for byte on stdout, stderr,
and exit status. The other two differed only in errno text.

## What does not work

These limits apply by design:

- No string `eval`, no `method_missing`, and no `send` or
  `define_method` with a name computed at run time.
- UTF-8 and binary are the only encodings.
- A gem works only if it is a source tree inside the subset. Expect
  `faraday` and `multipart-post` to fail.

These limits apply to `net/http`:

- `hprb` connects directly. It passes `nil` as the proxy, so it ignores
  `HTTPS_PROXY`. With no proxy argument, `net/http` reads `http_proxy`
  from the environment, and never `https_proxy`.
- No redirects, no cookie jar, and no HTTP/2.
- No multipart helper. Build the multipart body yourself.
- `Timeout.timeout` does not work on the main thread. Use
  `open_timeout`, `read_timeout`, and `write_timeout` instead.

## Traps

**A missing method compiles.** In the spike, calls to `body_stream=`
and `content_length=` compiled, and then failed at run time. Specs
under CRuby cannot catch this. Run every command of the native binary
against stub servers in CI, and compare the output with CRuby.

**An "uninitialized constant" warning is an error.** A warning such as
"uninitialized constant ... defined nowhere in the program" can become a
`NameError` at startup. In the spike, an undefined constant in a
top-level array made every command fail.

**Type inference can fail to converge.** Spinel prints "type inference
did not converge in 128 rounds" when it compiles a method that takes
both a `Net::HTTP::Get` and a `Net::HTTP::Post`. This happens at
2026.11.29 too, and the binary still works. At the master pin
`d64ba6a`, a private method that takes `Get`, `Post` and `Patch` also
printed the warning. `Client#patch` builds its request inline, as `post`
does, and the `hprb` build prints no warning.

**The generated C is large.** At 2026.11.29, `hprb.c` is 10.0 MB. A C
error prints very long lines, so search the output for `error:`.

## Tools

- `spinel-reduce` shrinks a program that fails. Its `--oracle build`
  mode only checks that the compile fails, and any broken input fails.
  So it reduced the spike's 369 lines to `end`. Pass `--oracle-cmd` with
  a command that searches for the specific error. Run `spinel-flatten`
  first to join a program into one file.
- `spinel-diff` compares a program's output under Spinel and CRuby. The
  spike used its own script instead and did not try `spinel-diff`.
- Spinel's docs describe master. Read the installed
  `lib/spinel/packages/` to see what your pinned version really has.
