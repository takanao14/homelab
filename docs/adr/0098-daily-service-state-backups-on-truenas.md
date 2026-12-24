# ADR-0098: Copy service state to TrueNAS every day

- **Status:** Accepted
- **Category:** Services & applications
- **Date:** 2026-12-24
- **Related:** [ADR-0025](0025-run-meshcentral-outside-managed-cluster.md),
  [ADR-0046](0046-netbox-containers-on-a-node3-vm.md),
  [ADR-0095](0095-keep-state-history-in-dated-directories.md)

## Context

Forgejo, NetBox and MeshCentral each kept their only copy of data that Ansible
cannot recreate on their own disk. The archives total about 21 MiB per day.

## Decision

Each host dumps its state daily and uploads it over SFTP to TrueNAS, with its own
account and a key generated on that host. The upload always replaces the same
file; daily ZFS snapshots on TrueNAS keep one year of history. Hosts cannot
change snapshots, so a compromised host cannot erase its history.

Container images and CI logs in Forgejo are left out because they can be rebuilt.

## Alternatives considered

- **SeaweedFS.** *Rejected*: it shares node3 with NetBox.
- **Proxmox guest backups.** *Rejected*: they copy whole disks, including the
  rebuildable images, and do not cover MeshCentral on a Raspberry Pi.
- **Dated files pruned by each host.** *Rejected*: the host would need permission
  to delete its own history.

## Consequences

TrueNAS is a VM on `pve` with passed-through disks, so the copies survive the
loss of any of the three hosts, but not of the site. The archives contain private
keys and password hashes; access to the dataset must stay limited to the backup
accounts and TrueNAS administrators. TrueNAS is configured by hand.
