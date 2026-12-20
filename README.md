# homelab

Infrastructure-as-code for a personal homelab environment.

## Repository Structure

| Directory | Purpose |
|-----------|---------|
| [ansible/](ansible/README.md) | Server provisioning and configuration |
| [packer/](packer/README.md) | Custom Proxmox cloud image builds |
| [tf/](tf/README.md) | Terraform / Terragrunt for VMs, containers, and images |
| [k0s/](k0s/README.md) | Cluster bootstrap and lifecycle |
| [k8s/](k8s/README.md) | Argo CD-managed workloads |
| [scripts/](scripts/README.md) | VM lifecycle, provisioning, and integrations |
| [docs/adr/](docs/adr/README.md) | Architecture decisions |

[Service routing](docs/service-routing.md) describes ingress paths.
`docs/plans/` and `docs/md/` are optional symlinks to private plan and Marp
repositories; their changes belong in those repositories.

## Secret Management

Secret values live in the private `homelab-secrets` repository, encrypted with
[SOPS](https://github.com/getsops/sops) and post-quantum
[AGE](https://github.com/FiloSottile/age) keys (ADR-0093). Never commit encrypted
files here: this repository is public.

- Clone `homelab-secrets` next to this repository, or set `HOMELAB_SECRETS_DIR`.
- Component `.envrc` files load shell secrets with `sops --decrypt` through
  [direnv](https://direnv.net/); Ansible loads encrypted inventory through its
  SOPS vars plugin and fails when the checkout is missing.
- `.sops.yaml` in `homelab-secrets` defines encryption rules by file path pattern.

### Workflow

```bash
# Create or edit an encrypted secrets file
sops edit $HOMELAB_SECRETS_DIR/tf/secrets.node1.sops.env

# direnv loads secrets automatically when entering a directory
cd tf
direnv allow   # first time only
```

Declare application secrets in SOPS-encrypted Ansible inventory. Ansible seeds
them into OpenBao, and External Secrets Operator syncs them into Kubernetes
(see `k8s/eso/`). Store workstation kubeconfigs and `.env` files separately through
`scripts/secrets/admin/`; OpenBao does not mirror encrypted files or hold the AGE key.

### Reusing this repository

For an independent deployment, create your own `homelab-secrets` with the
`ansible/`, `mcp/`, `packer/`, and `tf/` files that the consumers reference, and
an `ansible/hosts.yaml` containing `all: {}`.

### What is encrypted vs. hardcoded

| Category | Handling |
|----------|----------|
| Passwords, API keys, tokens | Encrypted in `homelab-secrets` |
| Usernames | Environment variables or component defaults |
| IP addresses, domains, ports | Non-secret inventory/configuration; derive host addresses from inventory |
| Shared non-secret settings | `group_vars` or defaults |

## Tools Required

| Tool                       | Purpose                                  |
|----------------------------|------------------------------------------|
| `sops`                     | Secret encryption/decryption             |
| `age`                      | Encryption backend for SOPS              |
| `direnv`                   | Automatic environment variable loading   |
| `terraform` / `terragrunt` | Infrastructure provisioning              |
| `ansible`                  | Server configuration management          |
| `packer`                   | Building the custom Proxmox cloud images |
| `k0sctl`                   | k0s cluster lifecycle                    |
| `helmfile` / `helm`        | Kubernetes workload deployments          |
| `kubectl`                  | Kubernetes cluster interaction           |

## AI Coding Agent (OpenCode)

[OpenCode](https://opencode.ai/) is an optional terminal AI coding agent.
`opencode.json` uses the in-cluster Lemonade Server with
`Gemma-4-12B-it-MTP-GGUF` — see
[ADR-0043](docs/adr/0043-opencode-connects-to-lemonade-mtp.md).

```bash
curl -fsSL https://opencode.ai/v2/install | bash
# or: npm install -g @opencode/cli

opencode --version
```

Before running it, activate `lemonade-server` through
[GPU switching](k8s/lemonade-server/README.md#gpu-switching).

[OpenClaw](ansible/roles/openclaw/README.md) runs separately on `openclaw1` with
the same Lemonade model and a VPN-only Web UI through Caddy.
[Hermes Agent](ansible/roles/hermes/README.md) runs on `hermes1` with that model
for CLI and Web Dashboard evaluation through Caddy. Both use the shared Grafana and NetBox MCP
tool allowlist in `ansible/inventories/homelab/group_vars/mcp_client.yaml`.

## License

Original code in this repository is covered by the [MIT License](LICENSE).
Vendored third-party code retains its upstream license; the
[powerdns-webui app](k8s/pdns-ui/README.md#vendoring) is covered by GPLv3.
