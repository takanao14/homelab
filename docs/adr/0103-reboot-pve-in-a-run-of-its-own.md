# ADR-0103: Reboot pve with the rolling reboot playbook in a run of its own

- **Status:** Accepted
- **Category:** Configuration & operations
- **Date:** 2026-12-31
- **Validated:** 2027-01-01, a real reboot of `pve`, finished with `resume`
- **Related:** [ADR-0036](0036-planned-shutdown-restores-via-argocd-selfheal.md),
  [ADR-0102](0102-rolling-proxmox-reboots-with-a-run-record.md)

## Context

ADR-0102 excluded `pve` because its TrueNAS guest serves other nodes. The only
such consumers in the repository are the sandbox NFS client, which runs on `pve`
itself, and the daily state backups over SFTP. prd uses no NFS volumes. SMB
clients are not recorded in the repository.

## Decision

- Allow `pve` in `proxmox_reboot.yaml`, but only as the single target.
- Require the sandbox to be stopped beforehand with `shutdown.yaml`; the reboot
  playbook neither stops nor restores it.
- Drain the GPU worker like the other workers. Stop TrueNAS after every other
  guest, and refuse to start while a state backup is running.
- After the reboot, require TrueNAS to answer on its service ports and the GPU
  to be allocatable again.

## Alternatives considered

- **Stop and restore the sandbox in the same playbook.** *Rejected*: it would
  duplicate the workload handling of `shutdown.yaml` and `startup.yaml`.
- **Reboot `pve` by hand.** *Rejected*: it has the most guests to restore and no
  AMT, so it gains the most from the checks and the run record.

## Consequences

- SMB clients lose access without any check; the operator must warn them.
- `pve` autostarts its guests with delays, so recovery takes about 20 minutes.
