# Terraform / Terragrunt Infrastructure

Manages VMs, LXC containers, and cloud images on Proxmox using Terragrunt + OpenTofu.

## Prerequisites

| Tool | Purpose |
|------|---------|
| `tofu` | Infrastructure provisioning |
| `terragrunt` | DRY configuration and state management |
| `direnv` | Per-directory environment loading (`.envrc`) |
| `sops` | Secret decryption |

## Directory Structure

```text
tf/
├── root.hcl          # Generated provider/backend; state key follows stack path
├── common.hcl        # Shared network settings
├── provider.tf       # Provider constraints
├── .env/             # Sample of per-node Proxmox credentials stored in homelab-secrets
├── modules/          # proxmox-vm (cloudinit-snippets child), proxmox-container, proxmox-cloudimage
├── cloudimage/       # Stock images: images.hcl, base.hcl, <node>/
├── customimage/      # Packer images: images.hcl, base.hcl, <node>/
├── vm/             # base.hcl, <host>/<service>/
├── lxc/            # images.hcl (per-guest LXC release), base.hcl, <host>/<service>/
└── k8s/<prd|sandbox>/<stack>/
```

Each stack uses a thin `terragrunt.hcl`; `env.hcl` supplies host or cluster
defaults. `base.hcl` holds the module source and shared locals of its tree. Image
stacks use `node.hcl` for host binding and image selection.

## Environment Variables

| Variable | Description |
|----------|-------------|
| `R2_S3_ENDPOINT` | Cloudflare R2 S3 endpoint for remote Terraform state |
| `TF_VM_PASSWORD` | Initial password for VMs / containers |
| `TF_VM_USERNAME` | Initial username for VMs (required) |
| `TF_VM_SSH_PUBLIC_KEY` | Path to an `authorized_keys` file to inject |
| `PROXMOX_VE_ENDPOINT` | Proxmox API endpoint |
| `PROXMOX_VE_API_TOKEN` | Proxmox API token (`user@realm!tokenid=secret`) |
| `PROXMOX_VE_SSH_USERNAME` | Optional snippet-upload SSH user (default `root`) |
| `PROXMOX_VE_SSH_AGENT` | Set `true` to authenticate Proxmox SSH uploads via the SSH agent |

Stacks inherit shared R2 and node-specific SOPS credentials through parent
`.envrc` files. Cross-host k8s stacks override the node credentials in their own
`.envrc`. Edit the relevant `secrets.<node>.sops.env`, for example:

```bash
sops edit $HOMELAB_SECRETS_DIR/tf/secrets.node1.sops.env
```

## Usage

```bash
cd tf/<type>/<host-or-cluster>/<component>
terragrunt init
terragrunt plan
terragrunt apply
```

Run `./scripts/test-proxmox-modules.sh` from the repository root to
validate every module and run its mock-provider tests in temporary directories.

VMs ignore `disk.file_id` after creation because Proxmox clears it. To rebuild
a VM from a new image, import the image on its node, then use `-replace` for
that VM in both the plan and apply commands.

Containers likewise ignore `operating_system` after creation, so a template
change affects only new containers. To rebuild one, download the template to its
node's `local` storage, then use the same `-replace` for that container in both
the plan and apply commands, and verify that the plan replaces only it:

```bash
terragrunt plan -replace='proxmox_virtual_environment_container.container["ns1"]'
```

VM updates never reboot a running guest. Changes that need one stay pending
until a full stop and start, or `qm reboot <vmid>` on its node; a reboot from
inside the guest does not apply them. Each VM has a serial console, reachable
with `qm terminal <vmid>`.

### DNS LXC rebuilds

`lxc/images.hcl` selects every LXC guest's OS template. Each host has `dnsdist`,
`pdns` and `resolver` stacks; `node2/pdns` manages ns1 and ns3. Rebuild one
container at a time with `-replace`, and never replace a peer in the same apply.

All seven DNS guests use Debian 13. After each replacement, run bootstrap and
the service's Ansible playbook with `--limit` and check DNS service and failover.
For a resolver, also run `playbooks/services/blackbox_exporter.yaml` with the same
limit to restore root-server reachability probes. After a secondary rebuild, run
`playbooks/ops/pdns_sync.yaml` limited to the primary and that secondary and
compare SOA serials.

After rebuilding `ns1`, run `make check`, `make preview-all`, and `make push-all`
from `homelab-dns/dns-record`. DNSControl restores home/reverse zones,
prd/sandbox authority records, and the sandbox wildcard. prd ExternalDNS
recreates application records when its cluster runs. Run
`playbooks/ops/pdns_sync.yaml` for `ns1:ns2:ns3` and compare forward/reverse answers
and SOA serials. If prd is stopped, verify the application records return after
startup and repeat the sync.

### Provider lock files

Commit each stack's `.terraform.lock.hcl` with `darwin_arm64` and `linux_amd64`
hashes for consistent local and automated runs.

When provider constraints change, refresh all stack locks from the repository
root:

```bash
./tf/update-locks.sh
```

The helper refreshes every stack lock with both platform hashes. Review the
lock diff and representative plans.

### Log collector

`lxc/node2/log_collector` manages `log1` (`192.168.10.243`). Its directory
determines the backend state key; migrate the state before planning if the
directory moves. An intentional OS rebuild must replace only `log1` after its
disk buffer has drained.

To apply all stacks under one node, first review every unit's plan. The apply
prompt lists only units, and each unit is then auto-approved:

```bash
cd tf/lxc/node2
terragrunt run --all -- plan
terragrunt run --all -- apply
```

### Distributing images to all nodes

`cloudimage/` downloads stock images. `customimage/` downloads Packer builds and
normalized upstream images from SeaweedFS. Use `run-all.sh` to load each node's
credentials. Cross-node `terragrunt run --all` shares one environment.

```bash
cd tf/cloudimage     # or tf/customimage (symlinked to the same script)
./run-all.sh plan
./run-all.sh apply   # auto-approved
```

To protect the SeaweedFS source, `run-all.sh` defaults to serial nodes and
Terraform parallelism `1`; `customimage/base.hcl` also serializes direct applies.
Override when safe:

```bash
PARALLELISM=4 ./run-all.sh apply   # relax terraform parallelism per node
PARALLEL=1   ./run-all.sh apply    # run nodes in parallel
```

> Terragrunt 1.0 requires `run --` to forward `-parallelism` to Terraform.

To deploy a single image instead of all of them, target its instance key:

```bash
cd tf/customimage/node2
terragrunt apply -target='proxmox_download_file.image["ubuntu-26.04-base"]'
```

### FreeBSD cloud images

FreeBSD images use unsupported `xz` compression, so do not add their URLs
directly to `tf/cloudimage/images.hcl`.

Use `packer/import-upstream.sh` to verify, decompress, and checksum it; publish
with `packer/push.sh freebsd152`, then consume it through `tf/customimage`.

`proxmox-vm` accepts `cloud_init.user_data` and `cloud_init.network_data` YAML
strings, replacing generated `user_account` and `ip_config`/`dns` settings
respectively. For one VirtIO NIC with a static IPv4 address,
`cloud_init.netplan_virtio_static` generates a Netplan snippet from `ipv4` (CIDR),
`ipv4gw`, and the DNS inputs. It is mutually exclusive with `cloud_init.network_data`.
`cloud_init.type` selects the datasource; omission preserves the
provider default. The `cloudinit-snippets` child module uploads payloads through
`proxmox.snippets` using SSH. `cloud_init.snippet_datastore` defaults to `local`,
which must support snippets. Never include decrypted secrets in the payloads.

`vm/pve/freebsd` supplies NoCloud user-data and version 2 network-data through
`cloudinit.hcl`.

Terraform ignores `initialization` on existing VMs, but Proxmox rebuilds the
cloud-init drive at every VM start and derives the instance ID from its content.
An applied change to a snippet that the VM references therefore reaches a Linux
guest at its next start from Proxmox, without replacement: cloud-init runs again
as on first boot, rewrites the network configuration, reapplies the user and
password settings, and regenerates the SSH host keys. Reverting the snippet does
not restore the old keys. A reboot inside the guest does not trigger this. Changing
shared inputs such as `dns_internal` in `common.hcl` affects every such VM.

`vm/pve/imagebuilder1` provisions the dedicated Packer builder from the Ubuntu
26.04 tool image; Ansible manages its build dependencies and chezmoi manages
user configuration.

## Architecture

- **Backend**: Cloudflare R2 (S3-compatible) remote state with native lockfile
  locking (`use_lockfile`); one state object per component directory
- **Providers**: constraints live in `provider.tf`.
- **Stack binding (ADR-0020)**: each stack uses one Proxmox endpoint from
  `.envrc`; cross-host k8s stacks override inherited host defaults and credentials.
- **Networking**: Configured via `common.hcl` per host (e.g. `vmbr0`, `vnets001`)
- **Storage**: pve=local-zfs, node1/node4/node5=data-nvme, node2/node3=local-lvm;
  SeaweedFS data on node3 uses usb-ssd

## Guest OS recipe audits

VM and LXC modules expose `guest_os_recipes`, a non-secret projection of creation
image inputs for guests with `os_recipe_audit = true` (default false). Empty
target sets return null, omitting the root output from state after apply.
VM disks use their resource's sorted map order. The snapshot describes creation
inputs only; existing guests ignore image and template changes.
After migration acceptance, follow the [offline audit procedure](../scripts/README.md#guest-os-recipe-audit).
The operator must plan/apply output additions before exporting the named output.
