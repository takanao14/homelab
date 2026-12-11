# ADR-0092: Drop the Caddy build hash pin

- **Status:** Accepted
- **Category:** Configuration & operations
- **Date:** 2026-12-11
- **Related:** [ADR-0068](0068-build-caddy-on-the-ansible-controller.md), [ADR-0090](0090-refresh-non-github-release-checksums.md)

## Context

ADR-0068 gates the controller-built Caddy binary on a pinned `caddy_sha256`.
Renovate can bump the Caddy, plugin, xcaddy, and Go pins but cannot compute the
hash, so every bump fails CI until someone rebuilds locally and commits the new
value. Every build input is a versioned Go module or toolchain that the Go
checksum database already verifies, so the hash only adds detection of a
non-reproducible build from identical inputs.

## Decision

Remove `caddy_sha256`. The controller still builds with the pinned versions and
must keep checksum database verification enabled (no `GONOSUMDB`, `GOPRIVATE`,
`GOINSECURE`, or `GOSUMDB=off` covering these modules). The cached artifact name
carries the pins, and hosts are reinstalled when the binary's embedded build
info differs from them.

## Consequences

Caddy pin PRs need review only, not a local rebuild. A build that changes bytes
for identical inputs is no longer detected, and a `caddy_xcaddy_version`-only
bump does not rebuild or reinstall until another pin changes.
