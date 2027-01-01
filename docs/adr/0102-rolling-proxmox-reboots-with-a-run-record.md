# ADR-0102: Reboot Proxmox nodes one at a time with a local run record

- **Status:** Accepted
- **Amended by:** [ADR-0103](0103-reboot-pve-in-a-run-of-its-own.md)
- **Category:** Configuration & operations
- **Date:** 2026-12-31
- **Validated:** 2026-12-31, real reboots of node1, node5, node4 (finished with
  `resume`), node3 and node2, each in its own run
- **Related:** [ADR-0032](0032-reboot-and-planned-shutdown-orchestration.md),
  [ADR-0036](0036-planned-shutdown-restores-via-argocd-selfheal.md),
  [ADR-0086](0086-manage-vpn-gateway-host-baseline.md)

## Context

ADR-0032 covers rolling reboots of k0s nodes and a shutdown of the whole fleet,
but not rebooting an updated Proxmox node while the others keep serving. An
interrupted run cannot tell from live state alone which guests were running
before, which nodes were already cordoned, or whether a reboot was requested.

## Decision

- Reboot only explicitly named nodes, serially, in the inventory order
  `proxmox_reboot_order`. Exclude `pve`, whose TrueNAS guest serves other nodes.
- Check every target before changing any. The read-only checks are the default
  action.
- Allow reboots only of nodes whose recovery checks exist, starting with the
  nodes that host a single prd worker.
- Take each node's expected guests from the existing `startup_*` lists.
- Keep a run record on the control node, outside the repository and readable only
  by its owner: targets, initial guest and cordon state, boot ID and the
  step in progress. An unfinished record blocks new runs. If the outcome of a
  reboot request is unknown, never resend it automatically.

ADR-0036 removed the replica snapshot because Git declares replica counts.
Nothing declares the state in this record, so that reasoning does not apply.

## Alternatives considered

- **Extend `shutdown.yaml` and `startup.yaml`.** *Rejected*: they stop whole
  clusters, while a rolling reboot must keep the remaining nodes serving.
- **Resume from live state only.** *Rejected*: it could reboot a node twice or
  uncordon a node that the operator had cordoned.

## Consequences

- Workloads on LocalPV and single-instance guests are down while their node
  reboots.
- Losing the record means restoring guest and cordon state by hand.
- A guest missing from the `startup_*` lists blocks the run while it is running.
