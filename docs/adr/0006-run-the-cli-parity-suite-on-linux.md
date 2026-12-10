# 6. Run the CLI parity suite on Linux; build on macOS only to release

Date: 2026-12-10

## Status

Accepted.

## Context

ADR 0004 builds and checks `hprb` on a GitHub macOS arm64 runner. GitHub
often had no such runner free. In the 39 runs before 2026-12-10, jobs
waited 5 to 20 minutes, and sometimes hours. 4 runs failed with no runner
assigned. No run failed at a build step.

## Decision

**Every pull request and push that touches the CLI builds `hprb` on
`ubuntu-24.04-arm` with the pinned Spinel, and runs the Parity suite and
the certificate probe there.** macOS builds only to ship a CLI release.
It repeats those checks, adds the libSystem-only and arm64-only checks,
and then packages the release. A re-run workflow retries a macOS job that
got no runner, at most 3 times.

**Linux catches the same bugs.** Spinel emits byte-identical C on both
hosts. The spike for HPRB-240 states this, and its plan did not measure
it again. A missing method therefore fails on Linux too.

**Linux misses some bugs.** It misses bugs in the darwin link step, the
darwin libc, and the kernel. The macOS release gate keeps those checks.
The `login no route` case uses a different unreachable address
for each kernel, so that the kernel, not the network, refuses it.

## Consequences

- The Parity suite runs on a platform that never ships. Do not remove it
  on that ground.
- The Linux build must link only the vDSO, the loader, libc and libm.
- The generated C file goes before the Spinel archives, because GNU ld
  resolves symbols in order.
- A self-hosted macOS runner stays the fallback.

ADR 0004 still defines the shipped artifact. See also HPRB-240.
