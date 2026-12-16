# DHCP Lease Observer Role

Deploys the immutable `dhcp-lease-observer` release artifact as a hardened
systemd oneshot service on the `dhcp_lease_observer` inventory group.

The role verifies the pinned archive SHA-256, installs the release under a
versioned `/opt` directory, renders strict JSON configuration, and supplies the
IX2106 password and device identity key through systemd credentials. It writes
last-good state under `/var/lib/dhcp-lease-observer` and Prometheus metrics to
the node_exporter textfile directory.

Run `playbooks/bootstrap.yaml` first to create the shared textfile writer group
and directory. The observer requires both before deployment and joins that group
without changing the shared directory's ownership.

The timer is disabled by default. After deployment, verify `--version`,
`--check-config`, one manual service invocation, state, metrics, and structured
journal delivery before enabling `dhcp_lease_observer_timer_enabled`.

Required non-secret inventory variables (`group_vars/dhcp_lease_observer.yaml`):

- `dhcp_lease_observer_version`
- `dhcp_lease_observer_archive_checksum`
- `dhcp_lease_observer_source_instance`
- `dhcp_lease_observer_scope`
- `dhcp_lease_observer_ix2106_address`
- `dhcp_lease_observer_ix2106_username`

Secrets are required from SOPS inventory:

- `dhcp_lease_observer_ix2106_password`
- `dhcp_lease_observer_identity_key`
- `dhcp_lease_observer_ix2106_host_key_sha256`

Never place these values in role defaults, non-secret group variables, process
arguments, or logs.

Rotating `dhcp_lease_observer_identity_key` changes every device ID, and the
collector fails with `identity_key_changed` until
`/var/lib/dhcp-lease-observer/last-good.json` is moved aside; the next run then
emits `lease_bound` for every current lease.
