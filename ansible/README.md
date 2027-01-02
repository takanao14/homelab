# Homelab Ansible Automation

Ansible playbooks and roles for provisioning and configuring homelab infrastructure.

## Directory Structure

```text
ansible/
├── ansible.cfg        # SOPS vars plugin and local collection paths
├── requirements.yaml # Collection dependencies
├── inventories/homelab/
│   ├── hosts.yaml     # Managed hosts and groups
│   ├── group_vars/    # Shared settings and encrypted secrets
│   └── host_vars/     # Host overrides and encrypted secrets
├── playbooks/
│   ├── bootstrap.yaml # Host baseline aggregate
│   ├── services/      # Service deployment and configuration
│   ├── common/        # Cross-cutting settings
│   ├── ops/           # Operational procedures
│   └── tasks/         # Shared task files
└── roles/             # Reusable roles with individual READMEs
```

## Naming convention

Playbooks are grouped by class. OpenBao operations use a service subdirectory
for their multiple entry points:

| Class | Directory | Meaning | Example |
|-------|--------|---------|---------|
| System | `services/` | Build one service (relocatable). A host may be the target of several. | `playbooks/services/netbox.yaml`, `playbooks/services/seaweedfs.yaml` |
| Cross-cutting | `common/` | A role applied across many systems; the bulk / version-bump entry point, targeting a dedicated group or host-pattern. | `playbooks/common/vector.yaml`, `playbooks/common/chrony.yaml` |
| Day-2 / operational | `ops/` | A procedural maintenance action, not idempotent service config. | `playbooks/ops/package_upgrade.yaml`, `playbooks/ops/openbao/bootstrap.yaml` |

### What a system playbook embeds

Service playbooks include the service role and `timezone` for consistent
timestamps. LXC service playbooks also include `lxc_logging` (`vector` and
`journald`), and RPi4 service playbooks include `vector`; VM services rely on
the host baseline (`bootstrap.yaml` or `common/vector.yaml`) to configure
Vector. Each Vector-managed service defines its own `vector_journald_units`.
OpenClaw and Hermes also include `mcp_client` for their SOPS-managed caller
credentials.

Fleet-wide settings (`apt_mirror`, `chrony`, `unattended_upgrades`,
`node_exporter`) belong to the host baseline. Cross-cutting roles have
`common/<role>.yaml` entry points for fleet updates.

`vpngw` receives the VM baseline, node_exporter and Vector. VPN application and
network configuration remain externally managed; Vector collects only SSH and
node_exporter journals (ADR-0086).

### Downloading release artifacts

`get_url` defaults to a 10s socket timeout, which aborts mid-transfer on the
multi-MB release archives once egress leaves a SimpleZone. Every `get_url` task
therefore carries `retries: 3` / `delay: 5`, and artifact downloads (archives,
binaries, `.deb`) also raise `timeout` to 60s. The role builds Caddy on the controller
with pinned xcaddy inputs (ADR-0068). Repository signing keys are a few KB and
keep the default timeout. Tasks deliberately omit `until`: with `retries` set and
no `until`, Ansible retries until the task stops failing.

### Provisioning a new host

Apply the host baseline before deploying services with `bootstrap.yaml`
(a thin aggregate that imports the baseline `common/` playbooks):

```bash
# 1. Apply the host baseline.
ansible-playbook playbooks/bootstrap.yaml --limit <newhost>

# 2. Deploy the service onto the baselined host.
ansible-playbook playbooks/services/<system>.yaml --limit <newhost>
```

Without `--limit`, bootstrap targets the full matching inventory, including
hosts that are currently powered off.

Network changes (`netplan`, `networkmanager`) and shared-VM user management
(`users`) remain separate `common/` operations. Each common playbook can
also be run independently for fleet updates.

### Toolbox agent

Set `toolbox_agent_iphone_public_key`, `toolbox_agent_rex_public_keys`,
`toolbox_agent_editor_password_hash`, `toolbox_agent_git_name`,
`toolbox_agent_git_email`, and `toolbox_agent_github_app_private_key` in
`$HOMELAB_SECRETS_DIR/ansible/host_vars/toolbox1.sops.yaml`, and the App ID
and installation ID in the toolbox1 host vars. The GitHub App is installed only
on `toolbox_agent_github_repositories` with Contents and Pull requests write.
`github-app-token` mints a one-hour installation token for `gh` and acts as the
git credential helper, so host checkouts use HTTPS remotes. The agent cannot
merge its own pull requests because `require-pr-main` requires one approval and
lets only repository admins and Renovate bypass it.
Keep the App key outside project mounts. Verify toolbox1 sees the vpngw
address as the SSH source. Override `toolbox_agent_ssh_source` only with the
verified VPN source address or dedicated VPN CIDR if it preserves client IPs.

Apply `playbooks/services/toolbox_agent.yaml --limit toolbox1`. Publish
`vscode-agent.home.butaco.net` through the separate Caddy play and its home
DNS sync. Use the baseline admin key for Ansible because the toolbox agent
play converges the admin account's keys and moves iPhone access to `agent`.

For each Herdr update, download the pinned `herdr-linux-x86_64` release asset,
check its SHA-256 against the PR, and run
`gh release verify-asset <tag> herdr-linux-x86_64 --repo herdrdev/herdr`.
Review the verified release origin and release age before merging.

## Getting Started

### 1. Install Dependencies

Install the SOPS binary and the required Ansible collections:

```bash
# Install SOPS binary (macOS)
brew install sops

# Install Ansible collections
cd ansible
ansible-galaxy collection install -r requirements.yaml -p collections --force
```

Install collections under `ansible/collections/` so both Ansible and
`ansible-lint` resolve the same pinned dependencies regardless of how the tools
were installed.

Run the project lint checks from this directory:

```bash
ansible-lint
```

`.ansible-lint` excludes the local collection installation directory.

### 2. Set Up Secrets

Keep inventory secrets encrypted with SOPS. Ansible loads them through the
`community.sops.sops` vars plugin.

Edit the encrypted files directly:

```bash
# Group-level secrets
sops edit $HOMELAB_SECRETS_DIR/ansible/group_vars/caddy.sops.yaml

# Host-specific secrets (e.g. PowerDNS API key)
sops edit $HOMELAB_SECRETS_DIR/ansible/host_vars/ns1.sops.yaml
```

### 3. Run Playbooks

Load the repository `.envrc` with direnv, or export `HOMELAB_SECRETS_DIR`. SOPS reads the operator AGE key through `SOPS_AGE_KEY_CMD` (1Password) or `SOPS_AGE_KEY_FILE`.

```bash
ansible-playbook playbooks/services/<system>.yaml --limit <host> --check --diff
ansible-playbook playbooks/services/<system>.yaml --limit <host>
```

Use the [Playbooks](#playbooks) index to choose an entry point. Service-specific
prerequisites and procedures live in the corresponding role README.

Package upgrades run serially on DNS hosts and k0s nodes. Workers are drained
before reboot and uncordoned only after LocalPV is mounted and, where NFS is
enabled, a probe Pod on that worker successfully mounts the export. The run
stops unless every DNS server answers before the first DNS host and after each
one, and every node of a cluster reports back after its controller. The `dns`,
`k8s`, and `others` phases can be resumed independently.
The `others` phase gathers facts on `hdd_guests` together so unreachable
guests remain visible in the recap without blocking serial upgrades.
Reachable HDD guests run last with a 900-second reboot timeout.
Ansible skips stopped `poc_guests` and absent `optional_test_guests` on `pve`.
Duplicate names and missing required PoC guests fail the check.
If the lookup fails, Ansible tries SSH directly.

Shutdown phase tags are `workloads`, `k8s`, `guests`, and `hypervisors`, in that
order. Startup uses the same tags to wait for hypervisors, start guests, check
cluster readiness, and restore workloads. Guest starts first wait for Proxmox to
finish its own autostart, which takes about 20 minutes after `pve` boots.
Both the default startup and `--tags prd` start the prd cluster and selected
shared guests, wait for managed shared guests over SSH, and restore workloads
through Argo CD. The default run also waits for all hypervisors before
starting guests. Use `--tags sandbox` to restore sandbox. NFS-enabled
clusters must pass a kubelet-backed mount probe before GitOps resumes.
Environment tags cover cluster recovery without requiring `--limit`.

Shutdown skips an unreachable guest only when its Proxmox node reports it as
stopped. Any other unreachable host ends the run; after confirming that it is
powered off, pass `-e shutdown_confirmed_off=<host>[,<host>]`.
Runs that include `hypervisors` first reject running guests that the selected
phases do not stop; `--tags preflight` runs only this read-only check.

`proxmox_reboot.yaml` checks the named Proxmox nodes and reports what a reboot
would stop. With `-e reboot_action=reboot` it then reboots and restores them one
at a time, draining k0s workers first. `pve` must be the only target. A shared guest
other than a DNS server needs `guest_health_urls` or `guest_health_commands` in
the inventory; `guest_busy_units` and `guest_idle_commands` name work that must
not be interrupted. Pass `-e reboot_expected_kernel=<version>` to require that
kernel before and after the reboot.

Rebooting node4 takes the prd API down, node3 the identity provider, NetBox and
SeaweedFS, and node2 the VPN, OpenBao, Caddy, Forgejo and log collection. Run
node2 from the home LAN; a connection through the VPN is rejected.

Rebooting `pve` takes down TrueNAS (NFS, SMB and backups), the GPU worker and
every VM on it. Stop the sandbox first with `shutdown.yaml --tags sandbox` and
restore it afterwards with `startup.yaml --tags sandbox`. Staggered autostart
alone takes about 20 minutes, after which 1Password may ask for approval again; a
missed approval stops the run, and `resume` continues it.

An interrupted run leaves its record in `~/.local/state/homelab/proxmox-reboot`
and blocks new runs from that control node. Use `reboot_action=resume` to
continue it, or `reboot_action=abort` to restore its nodes without further
reboots; both take their targets from the record. If a node does not come back,
recover it by hand (on site for `pve` and node5, AMT otherwise), then resume.

```bash
# Upgrade OS packages, or resume one phase.
ansible-playbook playbooks/ops/package_upgrade.yaml
ansible-playbook playbooks/ops/package_upgrade.yaml --tags others

# Check Proxmox nodes before rebooting them.
ansible-playbook playbooks/ops/proxmox_reboot.yaml -e reboot_targets=node1,node5

# Reboot them, or continue after an interruption.
ansible-playbook playbooks/ops/proxmox_reboot.yaml -e reboot_targets=node1,node5 -e reboot_action=reboot
ansible-playbook playbooks/ops/proxmox_reboot.yaml -e reboot_action=resume

# Stop workloads; omit --tags to run all shutdown phases.
ansible-playbook playbooks/ops/shutdown.yaml --tags workloads

# Recover after power is restored.
ansible-playbook playbooks/ops/startup.yaml

# Select a cluster. Starting prd also starts selected shared guests.
ansible-playbook playbooks/ops/shutdown.yaml --tags sandbox
ansible-playbook playbooks/ops/startup.yaml --tags sandbox
ansible-playbook playbooks/ops/shutdown.yaml --tags prd
ansible-playbook playbooks/ops/startup.yaml --tags prd

# Audit Renovate-managed component versions (read-only).
ansible-playbook playbooks/ops/version_audit.yaml

# Preview an OpenBao upgrade before the operator applies it.
ansible-playbook playbooks/ops/openbao/upgrade.yaml --limit openbao --check --diff
```

### Proxmox SimpleZone Static Routes

[The role README](roles/proxmox_simplezone_routes/README.md#apply-flow) covers
preview, manual network reload, verification, and rollback. Ansible only writes
the route file; review the diff before running `ifreload -a` on the target.

### OpenBao operations

Use the OpenBao role README for:

- [Operational authentication and ESO setup](roles/openbao/README.md#kubernetes-eso-integration-setup)
- [Cluster registration after rebuild](roles/openbao/README.md#4-register-each-cluster-with-openbao)
- [Host recovery](roles/openbao/README.md#rebuilding-the-host)

## Playbooks

| Playbook | Hosts | Class |
|----------|-------|-------|
| `playbooks/services/pdns_auth.yaml` | `dns_primary`, `dns_secondary` | system |
| `playbooks/services/dnsdist.yaml` | `dnsdist` | system |
| `playbooks/services/knot-resolver.yaml` | `dns_resolver` | system |
| `playbooks/services/dhcp.yaml` | `dhcp` | system |
| `playbooks/services/dhcp_lease_observer.yaml` | `dhcp_lease_observer` | system |
| `playbooks/services/caddy.yaml` | `caddy`, `localhost` (DNS sync) | system |
| `playbooks/services/log_collector.yaml` | `log_collector` | system |
| `playbooks/services/blackbox_exporter.yaml` | `blackbox_exporter` | system |
| `playbooks/services/forgejo.yaml` | `forgejo` | system |
| `playbooks/services/forgejo_runner.yaml` | `forgejo_runner` | system |
| `playbooks/services/netbox.yaml` | `netbox` | system |
| `playbooks/services/imagebuilder.yaml` | `imagebuilder` | system |
| `playbooks/services/pdm.yaml` | `pdm` | system |
| `playbooks/services/lldap.yaml` | `lldap` | system |
| `playbooks/services/authelia.yaml` | `authelia` | system |
| `playbooks/services/seaweedfs.yaml` | `seaweedfs` | system |
| `playbooks/services/openbao.yaml` | `openbao` | system |
| `playbooks/services/proxmox.yaml` | `proxmox` | system (platform) |
| `playbooks/services/gpuvm.yaml` | `gpuvm` | system |
| `playbooks/services/code_server.yaml` | `code_server` | system |
| `playbooks/services/toolbox_agent.yaml` | `toolbox1` | system |
| `playbooks/services/toolbox_operator.yaml` | `toolbox1` | system |
| `playbooks/services/meshcentral.yaml` | `meshcentral` | system |
| `playbooks/services/sssd.yaml` | `sssd` | system |
| `playbooks/services/openclaw.yaml` | `openclaw` | system |
| `playbooks/services/hermes.yaml` | `hermes` | system |
| `playbooks/common/vector.yaml` | `vector` | cross-cutting |
| `playbooks/common/journald.yaml` | `journald` | cross-cutting |
| `playbooks/common/timezone.yaml` | `timezone` | cross-cutting |
| `playbooks/common/rsyslog.yaml` | `rsyslog` | cross-cutting |
| `playbooks/common/node_exporter.yaml` | `node_exporter` | cross-cutting |
| `playbooks/common/chrony.yaml` | `all:!lxc:!power_only` | cross-cutting |
| `playbooks/common/apt_mirror.yaml` | `all:!power_only` | cross-cutting |
| `playbooks/common/unattended_upgrades.yaml` | `all:!proxmox:!power_only` | cross-cutting |
| `playbooks/common/grub_console.yaml` | `vm` | cross-cutting |
| `playbooks/common/k8s-storage-client.yaml` | `prd_k8s:sandbox_k8s` | cross-cutting |
| `playbooks/common/maintenance_user.yaml` | `lxc` | cross-cutting |
| `playbooks/common/ssh_authorized_keys.yaml` | `lxc:vm` | cross-cutting |
| `playbooks/common/users.yaml` | `shared_vms` | cross-cutting |
| `playbooks/common/netplan.yaml` | `netplan` | cross-cutting |
| `playbooks/common/networkmanager.yaml` | `networkmanager` | cross-cutting |
| `playbooks/ops/package_upgrade.yaml` | `dns` (serial), `prd_k8s_worker:sandbox_k8s_worker` (serial, drained), `prd_k8s_controller:sandbox_k8s_controller` (serial), `all:!proxmox:!dns:!power_only:!prd_k8s:!sandbox_k8s:!hdd_guests` (parallel), then `hdd_guests:!proxmox:!dns:!power_only:!prd_k8s:!sandbox_k8s` (serial) | ops |
| `playbooks/ops/nfs_storage_check.yaml` | `prd_k8s:sandbox_k8s` (only clusters with NFS enabled) | ops |
| `playbooks/ops/shutdown.yaml` | `sandbox_k8s_controller`, `sandbox_k8s`, `sandbox_k8s_worker`, `prd_k8s_controller`, `prd_k8s`, `prd_k8s_worker`, `guest_shutdown_order`, `proxmox_shutdown_order` | ops (planned outage) |
| `playbooks/ops/startup.yaml` | `proxmox`, `prd_k8s_hypervisor`, `sandbox_k8s_hypervisor`, `guest_shutdown_order:&shared_startup_guests` (reversed), `prd_k8s_controller`, `sandbox_k8s_controller` | ops (planned outage / per-cluster recovery) |
| `playbooks/ops/proxmox_reboot.yaml` | `proxmox_reboot_order`, restricted by `reboot_targets` | ops (read-only by default, serial reboots on request) |
| `playbooks/ops/version_audit.yaml` | `lldap`, `authelia`, `forgejo`, `forgejo_runner`, `netbox`, `dnsdist`, `dns_resolver`, `dns_auth`, `seaweedfs`, `openbao`, `gpuvm`, `code_server`, `openclaw`, `hermes`, `caddy`, `dhcp_lease_observer`, `meshcentral` | ops |
| `playbooks/ops/dns_failover_test.yaml` | delegated DNS hosts; orchestration on localhost | ops (state-changing failure test) |
| `playbooks/ops/lldap_cert_rotate.yaml` | `lldap`, then `sssd`, `authelia`, `blackbox_exporter` | ops (certificate rotation) |
| `playbooks/ops/pdns_sync.yaml` | `dns_primary`, `dns_secondary` | ops |
| `playbooks/ops/openbao/bootstrap.yaml` | `openbao` | ops |
| `playbooks/ops/openbao/configure.yaml` | `openbao` | ops |
| `playbooks/ops/openbao/configure_userpass.yaml` | `openbao` | ops |
| `playbooks/ops/openbao/register_cluster.yaml` | `openbao`, localhost kubeconfig/context | ops |
| `playbooks/ops/openbao/seed_secrets.yaml` | `openbao` | ops |
| `playbooks/ops/openbao/snapshot.yaml` | `openbao` | ops |
| `playbooks/ops/openbao/upgrade.yaml` | `openbao` | ops |

### DNS failover testing

`playbooks/ops/dns_failover_test.yaml` automates the ADR-0030 failure matrix. It stops
live DNS services, validates dnsdist health and DNS behavior, and restores all
stopped units in an `always` block after each scenario. An explicit disruption
confirmation is required:

```bash
ansible-playbook playbooks/ops/dns_failover_test.yaml \
  -e dns_failover_scenario=node2 \
  -e confirm_dns_disruption=true
```

AD is required when local DNSSEC validation is enabled. ADR-0051 trusted
forwarding allows responses without AD; bogus-name rejection remains required.
Both resolvers must use the same validation policy.

Supported scenarios are `resolver1`, `resolver2`, `node2`, `node3`,
`both_resolvers`, and `all`. If the controller is interrupted before the
`always` block completes, run the recovery action immediately:

```bash
ansible-playbook playbooks/ops/dns_failover_test.yaml \
  -e dns_failover_action=restore
```

## Configuration

Each role README documents its secret variables and inventory locations.
Keep secret values in SOPS-encrypted `group_vars` or `host_vars`; the vars plugin
loads them during execution.

DNS roles share backend lists in `inventories/homelab/group_vars/dns.yaml`.

### IP addresses: one source of truth

`inventories/homelab/hosts.yaml` is the only place a managed host's IP is a
literal. Everywhere else that needs to reach a host — `group_vars`,
`host_vars`, role defaults — derives it instead of repeating the literal:

- Referencing another host's address: `{{ hostvars['<name>']['ansible_host'] }}`
  (e.g. `dns.yaml`'s `dns_resolver_servers`, `proxmox.yaml`'s
  `proxmox_simplezone_routes_map.*.via`, `caddy.yaml`'s `caddy_upstreams`).
- Referencing the host's own address in its own `group_vars`/`host_vars`:
  `{{ ansible_host }}` (e.g. `dns_resolver.yaml`'s `knot_resolver_server_addr`).
- `hostvars[...]` works even for hosts not targeted by the current play,
  since `ansible_host` is an inventory variable, not a gathered fact — no
  `gather_facts` or play membership is required for the lookup to resolve.

Moving a host to a new IP then only means editing `hosts.yaml`; every
consumer re-resolves on the next run.

A literal IP is only correct when there is no corresponding inventory host to
point at instead — a device Ansible doesn't manage (e.g. `caddy.yaml`'s
`truenas-ui` backend), or an address that isn't a host at all, such as a
Kubernetes LoadBalancer IP (`all.yaml`'s `loki_endpoint` /
`alloy_otlp_server`) or a CIDR-based ACL (`dns_auth.yaml`'s
`pdns_webserver_allow_from`). Comment on any such literal explaining why it
can't be derived, so it doesn't get "fixed" into a broken `hostvars` lookup
later.
