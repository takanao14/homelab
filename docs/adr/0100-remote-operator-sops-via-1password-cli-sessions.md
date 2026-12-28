# ADR-0100: Use interactive 1Password CLI sessions for remote operator SOPS decryption

- **Status:** Proposed
- **Category:** Identity & secrets
- **Date:** 2026-12-29
- **Review trigger:** When configuring toolbox1 as a remote Ubuntu operator host
- **Related:** [ADR-0031](0031-browser-editor-on-relocated-toolbox-vm.md),
  [ADR-0042](0042-rebuild-openbao-from-ansible-instead-of-snapshots.md),
  [ADR-0091](0091-isolate-toolbox-agent-workloads.md),
  [ADR-0093](0093-post-quantum-sops-keys-in-a-private-repository.md),
  [ADR-0101](0101-agent-rex-over-ssh-socket-forwarding.md)

## Context

The operator post-quantum AGE key lives in 1Password and is supplied to SOPS
through `SOPS_AGE_KEY_CMD` (ADR-0093). On macOS, desktop app integration
requires local approval, which blocks Terraform, Ansible, and `sops edit` when
operating remotely away from the Mac.

Operating remotely from Ubuntu (`toolbox1`) needs interactive SOPS unlocking
without building custom secret-management tooling or leaving plaintext operator
keys on the VM disk.

## Decision

- Install the official `1password-cli` (`op`) on `toolbox1` for the operator
  account only, without 1Password Desktop integration.
- Keep `homelab-secrets` post-quantum AGE encryption and `SOPS_AGE_KEY_CMD`
  (`op read ...`) unchanged so macOS and Ubuntu share the same 1Password item.
- Authenticate over VPN SSH only when running operator tasks using
  `eval "$(op signin)"`, and end sessions explicitly with `op signout`.
  Sessions expire after 30 minutes of inactivity, so continued use extends them.
- Treat the whole operator account as the session boundary: 1Password warns that
  any process of the same user may be able to access a manually signed-in account.
- Stop running AI agents, including the `claude` and `codex` CLIs, under the
  operator account, and keep Rex off it (ADR-0101). On acceptance, this amends
  ADR-0031, which runs them in the operator `code-server` account.
- Keep the operator `code-server` instance for operator work only.
- Keep scoped local keys such as `mcp.txt` independent through
  `env -u SOPS_AGE_KEY_CMD`.

## Alternatives considered

- **Passphrase-encrypted AGE key with Linux `keyctl` or a `sudo` wrapper.**
  *Rejected:* building and maintaining custom secret-handling mechanisms
  introduces avoidable security risk and stores an encrypted copy of the
  operator key on the VM disk.
- **1Password Service Account or Connect token.** *Rejected:* placing a
  non-interactive token on `toolbox1` removes the human approval gate and is
  equivalent to storing the operator key on disk.
- **1Password Desktop for Linux with CLI integration.** *Rejected:* approval
  depends on desktop Polkit prompts that do not work over headless SSH.
- **Store the operator AGE key in OpenBao.** *Rejected:* rebuilding OpenBao
  requires SOPS secrets (ADR-0042, ADR-0093).
- **Cloud KMS recipients in SOPS.** *Rejected:* conflicts with the post-quantum
  AGE decision (ADR-0093) and still requires remote interactive cloud login.

## Consequences

- The operator AGE key never resides on `toolbox1`'s disk or VM snapshots.
- Approval granularity widens from per-prompt desktop approval on macOS to a
  session with a 30-minute inactivity timeout, exposed to every process of the
  operator account. Only operator discipline (`op signout` and keeping agents
  off the account) enforces the boundary.
- `~/.config/op/config` (`0600`) stores account metadata and the 1Password
  Secret Key under the operator account, though unlocking still requires the
  master password. Existing operator `code-server` access remains within that
  account's blast radius.
- Interactive sign-in depends on 1Password availability; offline recovery
  continues to use the escrowed recovery key (ADR-0093).
