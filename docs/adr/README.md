# Architecture Decision Records (ADR)

This directory records significant, long-lived architecture decisions and their
rationale: context, chosen and rejected alternatives, and trade-offs.

## How it differs from the other docs

| Location | Captures | Lifecycle |
|----------|----------|-----------|
| `README.md` (per directory) | **What** the system currently is / how to use it | Kept up to date |
| `docs/adr/` | **Why** a decision was made | Rationale immutable; metadata maintained |
| Plans repo (private) | **Planned changes** (steps, rollout) | Disposable once executed |

## Conventions

- One decision per file: `NNNN-kebab-case-title.md` (zero-padded, sequential).
- Status is one of `Proposed`, `Accepted`, `Superseded by ADR-NNNN`,
  `Deprecated`, or `Rejected`.
- Every record has exactly one `Category`, chosen from the Index headings. Add
  a new heading only when no existing category fits.
- Decision rationale is **immutable**. Administrative metadata, links, and
  status may be corrected as the lifecycle changes. When a decision changes,
  write a new ADR and mark the old one `Superseded by ADR-NNNN`; do not edit the
  original rationale away.
- Keep implementation progress out of `Status`. Use metadata such as
  `Implemented`, `Validated`, `Amended by`, or `Review trigger` instead.
- Every `Proposed` record must have a `Review by` date or a `Review trigger`.
  A proposal that is declined without ever being adopted becomes `Rejected`,
  while an adopted decision whose subject is retired becomes `Deprecated`.
- Do not move historical records to an archive directory. Stable paths and
  successor links preserve the decision chain.
- Keep it short. Link to the resulting `README`s instead of duplicating their
  content.

## When a plan completes

When a plan in the private plans repo is finished, split its content before
deleting it:

1. **Resulting structure** → fold into the relevant `README.md`.
2. **Decisions and rejected alternatives** → extract here as an ADR.
3. **Step-by-step procedure / rollout order** → discard (the private repo
   history retains it).

## Index

`Accepted` entries with amendment links retain decisions that still apply;
follow those links for the changed parts.

### Repository & delivery

| ADR | Title | Status |
|-----|-------|--------|
| [0005](0005-renovate-native-automerge-over-branch-protection.md) | Renovate-native automerge instead of branch protection | Accepted; amended by [ADR-0017](0017-renovate-automerge-golive-adjustments.md), [ADR-0099](0099-require-pull-requests-for-non-admins.md) |
| [0017](0017-renovate-automerge-golive-adjustments.md) | Renovate automerge go-live adjustments | Accepted |
| [0022](0022-commit-terraform-provider-lock-files.md) | Commit Terraform provider lock files | Accepted |
| [0069](0069-track-dotfiles-vendor-with-renovate.md) | Track dotfiles vendor with Renovate | Accepted |
| [0090](0090-refresh-non-github-release-checksums.md) | Refresh non-GitHub release checksums on Renovate PRs | Accepted |
| [0099](0099-require-pull-requests-for-non-admins.md) | Require pull requests on main for everyone but admins | Accepted |

### Provisioning

| ADR | Title | Status |
|-----|-------|--------|
| [0006](0006-custom-image-pipeline-monorepo-and-seaweedfs-s3.md) | Custom image pipeline — monorepo build + SeaweedFS S3 distribution | Accepted |
| [0013](0013-truenas-nfs-for-proxmox-shared-images.md) | TrueNAS NFS for Proxmox shared image storage | Rejected |
| [0018](0018-seaweedfs-data-on-usb-ssd-directory-storage.md) | SeaweedFS data on a node3 USB SSD via Proxmox directory storage | Accepted |
| [0020](0020-tf-tree-axes-host-vs-cluster.md) | tf tree axes — host-named trees, cluster tree with per-stack host binding | Accepted |
| [0037](0037-bake-shared-toolchain-into-server-images.md) | Bake the shared CLI toolchain into the server images from one Packer template | Accepted; amended by [ADR-0049](0049-manage-shared-cli-tools-with-mise.md) |
| [0038](0038-image-role-suffixes-base-tool-desktop.md) | Name custom images by role — base, tool, desktop | Accepted; amended by [ADR-0083](0083-gnome-remote-desktop-for-current-desktop-images.md) |
| [0049](0049-manage-shared-cli-tools-with-mise.md) | Manage shared Linux CLI tools with mise | Accepted; amended by [ADR-0069](0069-track-dotfiles-vendor-with-renovate.md) |
| [0062](0062-compose-vm-cloud-init-snippets.md) | Compose VM initialization with optional cloud-init snippets | Accepted |
| [0077](0077-select-guest-os-by-role.md) | Select the guest OS by role | Accepted |
| [0083](0083-gnome-remote-desktop-for-current-desktop-images.md) | Use GNOME Remote Desktop for the current desktop images | Accepted |
| [0086](0086-manage-vpn-gateway-host-baseline.md) | Manage the VPN gateway host baseline with Ansible | Accepted |
| [0095](0095-keep-state-history-in-dated-directories.md) | Keep Terraform state history in dated directories | Accepted |

### Configuration & operations

| ADR | Title | Status |
|-----|-------|--------|
| [0001](0001-service-oriented-ansible-playbook-organization.md) | Service-oriented Ansible playbook organization | Accepted; amended by [ADR-0059](0059-group-ansible-playbooks-by-purpose.md) |
| [0032](0032-reboot-and-planned-shutdown-orchestration.md) | Orchestrate reboots and planned shutdowns from Ansible | Accepted; amended by [ADR-0036](0036-planned-shutdown-restores-via-argocd-selfheal.md), [ADR-0086](0086-manage-vpn-gateway-host-baseline.md) |
| [0036](0036-planned-shutdown-restores-via-argocd-selfheal.md) | Planned-shutdown restore relies on Argo CD self-heal, not a replica snapshot | Accepted |
| [0059](0059-group-ansible-playbooks-by-purpose.md) | Group Ansible playbooks by purpose | Accepted |
| [0068](0068-build-caddy-on-the-ansible-controller.md) | Build Caddy on the Ansible controller | Accepted; amended by [ADR-0092](0092-drop-caddy-build-hash-pin.md) |
| [0078](0078-validate-ansible-role-inputs-by-layer.md) | Validate Ansible role inputs by layer | Accepted |
| [0079](0079-minimize-container-service-privileges.md) | Minimize container service privileges without changing engines | Accepted |
| [0082](0082-proxmox-datacenter-manager-on-a-debian-vm.md) | Run Proxmox Datacenter Manager on a Debian service VM | Accepted |
| [0092](0092-drop-caddy-build-hash-pin.md) | Drop the Caddy build hash pin | Accepted |
| [0102](0102-rolling-proxmox-reboots-with-a-run-record.md) | Reboot Proxmox nodes one at a time with a local run record | Accepted; amended by [ADR-0103](0103-reboot-pve-in-a-run-of-its-own.md) |
| [0103](0103-reboot-pve-in-a-run-of-its-own.md) | Reboot pve with the rolling reboot playbook in a run of its own | Accepted |

### Kubernetes platform

| ADR | Title | Status |
|-----|-------|--------|
| [0009](0009-longhorn-ui-exposed-through-authenticated-gateway-route.md) | Longhorn UI is exposed through an authenticated Gateway route | Superseded by ADR-0033 |
| [0010](0010-sandbox-argocd-uses-http-only-gitops-bootstrap.md) | Sandbox Argo CD uses HTTP-only GitOps bootstrap without cert-manager | Accepted; amended by [ADR-0067](0067-replace-authentik-with-lldap-and-authelia.md), [ADR-0070](0070-no-staging-sandbox-validates-the-cluster-platform.md) |
| [0011](0011-cilium-gateway-to-envoy-gateway-migration.md) | Use Envoy Gateway for shared Gateway API ingress | Accepted; amended by [ADR-0072](0072-one-gateway-listener-per-environment.md) |
| [0014](0014-argocd-app-of-apps-shared-helm-chart.md) | ArgoCD App of Apps rendered from a shared Helm chart | Accepted |
| [0015](0015-headlamp-per-cluster-in-cluster-deployment.md) | Headlamp runs in-cluster per cluster instead of a central multi-cluster UI | Accepted; amended by [ADR-0067](0067-replace-authentik-with-lldap-and-authelia.md), [ADR-0070](0070-no-staging-sandbox-validates-the-cluster-platform.md), [ADR-0074](0074-authenticate-headlamp-with-authelia.md) |
| [0019](0019-merge-gpu-worker-into-prd-retire-dev-cluster.md) | Merge the GPU worker into prd and retire the dev cluster | Accepted |
| [0021](0021-relocate-prd-control-plane-to-node4.md) | Relocate the prd control plane to node4 via k0s backup/restore | Accepted |
| [0033](0033-sandbox-storage-openebs-localpv-and-truenas-nfs.md) | Use OpenEBS LocalPV and TrueNAS NFS for sandbox storage | Accepted |
| [0034](0034-hubble-ui-for-service-traffic-visibility.md) | Visualize service-to-service traffic with Hubble UI | Rejected |
| [0044](0044-external-dns-syncs-owned-record-lifecycle.md) | ExternalDNS synchronizes its owned DNS record lifecycle | Accepted |
| [0070](0070-no-staging-sandbox-validates-the-cluster-platform.md) | No staging environment; sandbox validates the cluster platform | Accepted |
| [0071](0071-reloader-with-explicit-namespace-scope.md) | Scope one Reloader per cluster to explicit namespaces | Accepted |
| [0072](0072-one-gateway-listener-per-environment.md) | One Gateway listener per environment | Accepted |
| [0073](0073-two-worker-disposable-sandbox.md) | Use two workers for the disposable sandbox | Accepted |

### Network & DNS

| ADR | Title | Status |
|-----|-------|--------|
| [0002](0002-dhcp-outside-proxmox-cluster-nodes.md) | Run DHCP outside the Proxmox / cluster nodes (on rpi4) | Accepted |
| [0008](0008-caddy-https-upstream-for-self-signed-backends.md) | Caddy re-encrypts to HTTPS upstreams that enforce TLS (TrueNAS) | Accepted |
| [0030](0030-in-house-full-service-resolver.md) | Run Knot Resolver 6 in dedicated resolver containers | Accepted; amended by [ADR-0051](0051-forward-recursive-cache-misses-over-dot.md) |
| [0035](0035-observe-ix2106-dhcp-leases-from-rpi4.md) | Observe IX2106 DHCP leases from rpi4 | Accepted |
| [0051](0051-forward-recursive-cache-misses-over-dot.md) | Forward recursive cache misses over authenticated DNS-over-TLS | Accepted |
| [0052](0052-static-addressing-for-rpi3.md) | Configure rpi3 with static addressing instead of a DHCP lease | Accepted |
| [0053](0053-rpi4-resolves-from-public-dns.md) | Resolve from public DNS on rpi4 | Accepted |
| [0075](0075-debian-for-dns-lxc-guests.md) | Use Debian for DNS LXC guests | Accepted |
| [0076](0076-one-terragrunt-stack-per-dns-role.md) | One Terragrunt stack per DNS role on each host | Accepted |
| [0096](0096-ecdsa-p384-and-wildcard-caddy-certificates.md) | Use ECDSA P-384 leaf certificates and a wildcard certificate on Caddy | Accepted |

### Observability

| ADR | Title | Status |
|-----|-------|--------|
| [0003](0003-proxmox-host-log-collection-via-rsyslog-forwarding.md) | Proxmox host log collection via rsyslog forwarding to a central Vector | Accepted |
| [0004](0004-alertmanager-single-notification-hub.md) | Alertmanager as the single notification hub (metrics + logs) | Accepted; amended by [ADR-0097](0097-external-dead-man-switch.md) |
| [0007](0007-defer-grafana-dashboard-v2-migration.md) | Defer Grafana Dashboard v2 migration | Superseded by ADR-0087 |
| [0016](0016-cluster-label-via-default-scrape-class.md) | Cluster label via default scrape class, asymmetric per environment | Accepted; amended by [ADR-0061](0061-long-term-metrics-in-victoriametrics-single.md) |
| [0024](0024-shared-proxmox-node-inventory-for-monitoring.md) | Shared Proxmox node inventory for monitoring | Accepted |
| [0047](0047-service-vm-logs-via-vector-journald-agent.md) | Collect service VM logs with a Vector journald agent | Accepted |
| [0048](0048-service-vm-vector-internal-metrics.md) | Expose Vector internal metrics on service VMs | Accepted |
| [0061](0061-long-term-metrics-in-victoriametrics-single.md) | Keep long-term metrics in VictoriaMetrics single-node | Accepted |
| [0081](0081-containerize-gpu-metrics-on-ubuntu-26.md) | Run GPU metrics in a container on Ubuntu 26.04 | Accepted |
| [0084](0084-audit-guest-os-creation-recipes-after-migrations.md) | Audit guest OS creation recipes after migrations | Accepted |
| [0085](0085-opt-in-service-guest-os-audits.md) | Opt in service guests to OS recipe audits | Accepted |
| [0087](0087-migrate-grafana-dashboards-to-dashboard-v2.md) | Migrate the dashboard generator to the dashboardv2 SDK API | Accepted; amended by [ADR-0088](0088-use-native-dashboard-v2-builders.md) |
| [0088](0088-use-native-dashboard-v2-builders.md) | Use native dashboardv2 builders for dashboard structure | Accepted; amended by [ADR-0089](0089-use-dashboard-v2-query-defaults.md) |
| [0089](0089-use-dashboard-v2-query-defaults.md) | Use dashboardv2 query defaults without legacy compatibility | Accepted |
| [0094](0094-restrict-telemetry-ingress-by-source.md) | Restrict telemetry ingestion by source range | Accepted |
| [0097](0097-external-dead-man-switch.md) | Detect a silent alerting pipeline with an external dead man's switch | Accepted |

### Identity & secrets

| ADR | Title | Status |
|-----|-------|--------|
| [0012](0012-openbao-eso-cluster-rebuild-registration.md) | Re-register rebuilt clusters with OpenBao for ESO | Accepted |
| [0023](0023-openbao-ansible-userpass-login.md) | Authenticate Ansible OpenBao operations via userpass login | Accepted |
| [0026](0026-eso-over-helm-secrets-for-in-cluster-secrets.md) | Inject in-cluster secrets with External Secrets Operator instead of the helm-secrets plugin | Accepted |
| [0042](0042-rebuild-openbao-from-ansible-instead-of-snapshots.md) | Recover OpenBao by rebuilding from Ansible, not from snapshots | Accepted |
| [0050](0050-single-definition-for-the-authentik-ldap-contract.md) | Render every Authentik blueprint from one set of variables | Accepted; amended by [ADR-0067](0067-replace-authentik-with-lldap-and-authelia.md) |
| [0058](0058-select-authentik-features-and-update-them-individually.md) | Select Authentik features at build time | Superseded by ADR-0067 |
| [0067](0067-replace-authentik-with-lldap-and-authelia.md) | Replace Authentik with LLDAP and Authelia | Accepted; amended by [ADR-0074](0074-authenticate-headlamp-with-authelia.md) (Headlamp access) |
| [0074](0074-authenticate-headlamp-with-authelia.md) | Authenticate Headlamp with Authelia | Accepted |
| [0093](0093-post-quantum-sops-keys-in-a-private-repository.md) | Keep SOPS files in a private repository under post-quantum keys | Accepted |
| [0100](0100-remote-operator-sops-via-1password-cli-sessions.md) | Use interactive 1Password CLI sessions for remote operator SOPS decryption | Accepted |

### GPU inference

| ADR | Title | Status |
|-----|-------|--------|
| [0027](0027-gpu-workload-switching-web-ui.md) | GPU workload switching through an authenticated in-cluster web UI | Accepted |
| [0028](0028-lemonade-vulkan-backend-over-rocm-on-rdna4.md) | lemonade-server runs on the Vulkan backend, not ROCm, on RDNA4 | Superseded by ADR-0039 |
| [0029](0029-rocm-serving-path-for-mxfp4-models.md) | ROCm serves concurrent MXFP4 workloads; Vulkan remains faster for one request | Superseded by ADR-0039 |
| [0039](0039-builtin-rocm-backend-replaces-custom-lemonade-image.md) | Lemonade v11 serves gfx1200 through the built-in ROCm backend, retiring the custom image and the second Deployment | Accepted |
| [0040](0040-select-lemonade-backend-by-model-and-concurrency.md) | Select the Lemonade backend by model and concurrency | Accepted |
| [0041](0041-opencode-connects-to-ollama.md) | OpenCode connects to Ollama instead of Lemonade Server | Superseded by ADR-0043 |
| [0043](0043-opencode-connects-to-lemonade-mtp.md) | OpenCode connects to Lemonade Server with Gemma 4 MTP | Accepted |
| [0054](0054-comfyui-image-updates-via-ci-opened-pull-requests.md) | Update the ComfyUI image through pinned tags and CI-opened pull requests | Accepted |
| [0055](0055-voice-ui-observes-gpu-switch-without-controlling-it.md) | Voice UI observes GPU availability without switching workloads | Accepted |
| [0080](0080-strata-as-a-gpu-switch-workload.md) | Run Strata as a gpu-switch workload on a 48 GiB GPU worker | Rejected |

### AI agents & MCP

| ADR | Title | Status |
|-----|-------|--------|
| [0057](0057-cluster-hosted-authenticated-mcp.md) | Host authenticated MCP servers in the prd cluster | Accepted; amended by [ADR-0060](0060-mcp-relies-on-bearer-authentication.md) |
| [0060](0060-mcp-relies-on-bearer-authentication.md) | Rely on bearer authentication for MCP access | Accepted |
| [0063](0063-openclaw-on-dedicated-vm-with-lemonade.md) | Run OpenClaw on a dedicated VM with Lemonade inference | Accepted; amended by [ADR-0079](0079-minimize-container-service-privileges.md) |
| [0064](0064-hermes-evaluation-on-dedicated-vm.md) | Evaluate Hermes Agent on a dedicated VM | Accepted; amended by [ADR-0066](0066-hermes-dashboard-through-caddy.md), [ADR-0079](0079-minimize-container-service-privileges.md) |
| [0065](0065-agent-mcp-caller-credentials.md) | Connect VM agents to shared read-only MCP servers | Accepted |
| [0066](0066-hermes-dashboard-through-caddy.md) | Expose Hermes Dashboard through Caddy | Accepted |
| [0091](0091-isolate-toolbox-agent-workloads.md) | Isolate toolbox1 agent workloads under a dedicated account | Accepted |
| [0101](0101-agent-rex-over-ssh-socket-forwarding.md) | Run Rex for the toolbox1 agent over SSH | Accepted |

### Services

| ADR | Title | Status |
|-----|-------|--------|
| [0025](0025-run-meshcentral-outside-managed-cluster.md) | Run MeshCentral outside the managed Proxmox and Kubernetes fleet | Accepted |
| [0031](0031-browser-editor-on-relocated-toolbox-vm.md) | Run a browser editor on toolbox1, relocated to pve | Accepted; amended by [ADR-0091](0091-isolate-toolbox-agent-workloads.md), [ADR-0100](0100-remote-operator-sops-via-1password-cli-sessions.md) |
| [0045](0045-deploy-slack-bot-from-its-own-repository.md) | Deploy slack-bot from its own repository into prd only | Accepted |
| [0046](0046-netbox-containers-on-a-node3-vm.md) | Run NetBox as Podman containers on a node3 VM | Accepted |
| [0056](0056-butaco-reads-football-data-from-espn.md) | Butaco reads football data from ESPN's unofficial API | Accepted |
| [0098](0098-daily-service-state-backups-on-truenas.md) | Copy service state to TrueNAS every day | Accepted |
