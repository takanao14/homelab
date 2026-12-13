# ADR-0093: Keep SOPS files in a private repository under post-quantum keys

- **Status:** Accepted
- **Category:** Identity & secrets
- **Date:** 2026-12-13
- **Related:** [ADR-0026](0026-eso-over-helm-secrets-for-in-cluster-secrets.md),
  [ADR-0042](0042-rebuild-openbao-from-ansible-instead-of-snapshots.md)

## Context

This public repository held every SOPS file, encrypted to a single X25519 AGE
key. Anyone can archive the ciphertext, so a later key leak or a break of X25519
exposes current and past values at once. age v1.4.0 warns on X25519 keys and asks
users to re-encrypt with its ML-KEM-768 + X25519 hybrid. No attack on X25519 was
published at the time of this decision.

The same key file was readable by AI agents on the workstation and present on
the image builder, which needs only the Packer credentials.

## Decision

- Keep SOPS + AGE, and encrypt to post-quantum recipients only.
- Store the encrypted files in the private GitHub repository `homelab-secrets`.
  Consumers locate it through `HOMELAB_SECRETS_DIR`.
- Use separate keys: operator and offline recovery keys decrypt everything, and
  the packer and MCP keys decrypt only their own directories.
- Rotate the credentials already published. Re-encryption and history rewriting
  do not protect ciphertext that was already copied.

## Alternatives considered

- **Post-quantum keys in the public repository** — publishing ciphertext has no
  benefit here and leaves key leaks and plaintext commits fully exposed.
  *Rejected.*
- **OpenBao as the source of truth** — rebuilding OpenBao needs these secrets
  (ADR-0042). *Rejected.*
- **The self-hosted Forgejo** — rebuilding Forgejo would need secrets stored only
  in Forgejo. *Rejected.*

## Consequences

- Operator hosts need a second checkout. Ansible fails without it.
- The recovery path in ADR-0042 depends on `homelab-secrets` and the recovery key.
- A secret change and its consuming code change are separate commits.
