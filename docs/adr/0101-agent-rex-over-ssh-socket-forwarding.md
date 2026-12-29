# ADR-0101: Run Rex for the toolbox1 agent over SSH Unix socket forwarding

- **Status:** Proposed
- **Category:** AI agents & MCP
- **Date:** 2026-12-29
- **Review trigger:** When adding Rex to the toolbox_agent role on toolbox1
- **Related:** [ADR-0091](0091-isolate-toolbox-agent-workloads.md),
  [ADR-0100](0100-remote-operator-sops-via-1password-cli-sessions.md)

## Context

`toolbox1` isolates coding agents under the `agent` account with Herdr, a
root-owned nftables egress policy blocking loopback and private networks, and
`DisableForwarding yes` in `sshd` (ADR-0091). Connecting a local Rex client to
agent sessions on `toolbox1` requires a remote transport that preserves account
isolation and relies on existing authentication without custom auth glue.

## Decision

- Run Rex exclusively under the `agent` account on `toolbox1`, never under the
  operator account, so Rex pane control (`rex send`, `rex capture`, `rex run`)
  cannot reach operator shells or 1Password sessions (ADR-0100).
- Pin the `rex` release version and SHA-256 in the `toolbox_agent` Ansible role,
  following the same verification pattern as Herdr.
- Keep `rex server` on its default `0600` local Unix socket only, with no TCP
  or HTTP listener.
- Connect from macOS, Linux, and iOS/iPadOS Rex clients using Rex's built-in
  `ssh://agent@toolbox1` endpoint through the existing Tailscale path on `vpngw`.
  `toolbox1` itself does not join the tailnet.
- Authorize a dedicated public key per Rex client host in the root-owned `agent`
  `authorized_keys`, alongside the iPhone key and distinct from the admin keys.
  Extend the `toolbox_agent` role, which accepts only the iPhone key today.
- Before acceptance, test the macOS and iOS clients separately against the
  current `DisableForwarding yes`, because they use different SSH
  implementations. Keep it if both connect. Otherwise replace it in the
  `Match User agent` `sshd` block with `AllowStreamLocalForwarding local` while
  explicitly keeping `AllowTcpForwarding no`, `AllowAgentForwarding no`,
  `GatewayPorts no`, and `X11Forwarding no`.
- Keep the `toolbox_agent` nftables egress rules unchanged; loopback and
  private networks remain blocked.
- Do not forward the operator's SSH agent into `agent` sessions
  (`rex forward ssh-agent`).

## Alternatives considered

- **Embedded Tailscale on `toolbox1` (`rex server --tailscale` / `tsnet`).**
  *Rejected:* joins the `agent` process to the tailnet through a userspace
  WireGuard tunnel whose inner destinations the host nftables policy cannot
  filter, requiring strict external ACLs to block agent egress. Tailscale up to
  `vpngw` does not have this problem.
- **Plain HTTP listener (`--extra-listen http://... --allow-anonymous`) behind
  Caddy.** *Rejected:* Rex plain TCP listeners have no built-in authentication,
  and native Rex clients cannot complete browser-based Authelia login flows.
- **Run Rex under the operator account.** *Rejected:* any agent inside the same
  Rex server could inject commands into or capture output from an `op signin`
  shell.

## Consequences

- Remote Rex access uses the existing VPN path and SSH public-key authentication
  plus Unix socket permissions, adding no new network listeners or custom auth
  layer. Each authorized client key grants full `agent` shell access.
- Rex for iOS offers only classical SSH key exchanges.
- If enabled, `AllowStreamLocalForwarding local` permits forwarding to any Unix
  socket that `agent` can connect to. Only OS permissions bound this; nftables
  does not filter Unix socket connections.
