# ADR-0091: Isolate toolbox1 agent workloads under a dedicated account

- **Status:** Accepted
- **Category:** AI agents & MCP
- **Date:** 2026-12-01
- **Related:** [ADR-0031](0031-browser-editor-on-relocated-toolbox-vm.md)

## Context

Code-server on toolbox1 exposes the operator's shell and infrastructure credentials.
Containerized coding sessions need a separate account, editor, and network policy.

## Decision

Run development containers under the local, unprivileged `agent` account.
Reserve UID/GID 61004 and 65536 subordinate IDs starting at 2131072.
Podman keep-id maps that account to the images' developer UID/GID 1000.
A lingering user manager supports rootless Podman with no automatic project startup.

Filter locally originated traffic in root-owned nftables using socket UIDs.
Rootless Podman's userspace networking opens upstream sockets on the host, so
a forwarding-chain policy would miss that traffic. Block private and local
destinations, with TCP and UDP DNS scoped to resolver1 and resolver2. Disable
pasta gateway mapping and admit editor traffic only from Caddy. The editor's
established replies are allowed through the UID filter.

Restrict agent SSH to the source observed through vpngw and use a root-owned
iPhone authorized key. Serve a separate password-protected code-server instance
on port 8082 through Caddy. Store per-repository push keys in SOPS and provision
them for host-side Git. The Git server enforces each key's repository scope.

Pin Herdr by release tag and SHA-256. Renovate waits two days and requires a
manual review of the GitHub build attestation. Keep detection-manifest checks
enabled. Start Herdr, the project containers and CLI sessions explicitly.

## Consequences

The operator editor from ADR-0031 remains available. This decision replaces its
shared-account approach for containerized coding sessions. An agent-account
compromise exposes its project trees, Podman state, and repository-scoped keys.

## Addendum (2026-12-24): GitHub App instead of push keys

A GitHub App replaces the per-repository push keys. Push keys cover only Git
access, so opening pull requests with `gh` had required a separate personal
access token. The App provides both through short-lived
installation tokens limited to the listed repositories, with Contents and Pull
requests write. SOPS stores the App private key in place of the push keys, and
an agent-account compromise exposes that key and the cached token. See
[Toolbox agent](../../ansible/README.md#toolbox-agent).
