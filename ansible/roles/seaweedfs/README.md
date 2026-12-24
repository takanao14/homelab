# seaweedfs Role

Installs and configures a standalone [SeaweedFS](https://github.com/seaweedfs/seaweedfs)
server with the S3 gateway enabled, on Debian-based systems (LXC or VM).

Stores a disaster-recovery copy of Terraform state from Cloudflare R2 with history
and serves public download buckets for firmware and cloud images.

The role runs SeaweedFS in all-in-one mode (`weed server -filer -s3`), which
starts master, volume, filer, and the S3 gateway in a single process — suitable
for a single-node homelab backend.

## Functionality

- Creates the `seaweedfs` system user/group and required directories.
- Downloads the pinned `weed` binary from GitHub releases.
- Deploys the S3 identity config (`/etc/seaweedfs/s3.json`) and a systemd unit.
- Creates the backup buckets and configured public download buckets.
- Restricts inbound TCP to SSH, S3, the admin UI (when enabled), and configured
  extra ports. The filer, master, and volume ports bypass S3 bucket permissions
  without authentication, so they are reachable only from the host itself.
  `/etc/nftables.conf` includes the rules; stopping or restarting
  `nftables.service` also stops or restarts `seaweedfs`.

## Variables

### Secrets (must be set in `group_vars/seaweedfs.sops.yaml`)

| Variable | Description |
|----------|-------------|
| `seaweedfs_s3_access_key` | S3 access key for the Terraform identity |
| `seaweedfs_s3_secret_key` | S3 secret key for the Terraform identity |
| `seaweedfs_imagebuilder_access_key` | Optional S3 access key for the Packer image upload identity |
| `seaweedfs_imagebuilder_secret_key` | Optional S3 secret key for the Packer image upload identity |
| `seaweedfs_admin_password` | Admin UI password (empty = auth disabled) |
| `seaweedfs_backup_r2_endpoint` | Cloudflare R2 S3 endpoint (`https://<account_id>.r2.cloudflarestorage.com`) |
| `seaweedfs_backup_r2_access_key` | R2 access key (read-only on the state bucket is enough) |
| `seaweedfs_backup_r2_secret_key` | R2 secret key |

### Non-secret variables (in `defaults/main.yaml`)

| Variable | Default | Description |
|----------|---------|-------------|
| `seaweedfs_version` | [defaults/main.yaml](defaults/main.yaml) | SeaweedFS release tag (managed by Renovate) |
| `seaweedfs_sha256` | [defaults/main.yaml](defaults/main.yaml) | SHA-256 of the release archive; update together with the version |
| `seaweedfs_user` / `seaweedfs_group` | `seaweedfs` | System user/group |
| `seaweedfs_binary` | `/usr/local/bin/weed` | Binary path; the file name must be `weed` and a custom directory must already exist |
| `seaweedfs_download_dir` | `/opt/seaweedfs` | Release archive cache directory |
| `seaweedfs_data_dir` | `/var/lib/seaweedfs` | Data directory (master/volume/filer state) |
| `seaweedfs_config_dir` | `/etc/seaweedfs` | Config directory |
| `seaweedfs_s3_config` | `/etc/seaweedfs/s3.json` | S3 identity config path |
| `seaweedfs_ip` | host primary IP | Address advertised to clients |
| `seaweedfs_bind_ip` | `0.0.0.0` | Interface the services bind to |
| `seaweedfs_master_port` | `9333` | Master port (used by the admin UI) |
| `seaweedfs_s3_port` | `8333` | S3 gateway port |
| `seaweedfs_firewall_extra_tcp_ports` | `[]` | Inbound TCP ports allowed besides SSH, S3, and the enabled admin UI |
| `seaweedfs_volume_size_limit_mb` | `1024` | Per-volume size limit (small so volumes fit a small disk) |
| `seaweedfs_volume_max` | `0` | Max volumes per server (`0` = auto from free disk) |
| `seaweedfs_s3_identity_name` | `terraform` | Name of the default (Admin) S3 identity in `s3.json` |
| `seaweedfs_s3_extra_identities` | `[]` | Extra credentialed identities (`name`/`access_key`/`secret_key`/`actions`) |
| `seaweedfs_public_buckets` | `[]` | Buckets created by the role and exposed anonymously (Read-only, no List) for HTTP download |
| `seaweedfs_admin_enabled` | `true` | Deploy the `weed admin` UI as a separate service |
| `seaweedfs_admin_port` | `23646` | Admin UI HTTP port |
| `seaweedfs_admin_data_dir` | `/var/lib/seaweedfs-admin` | Admin state directory |
| `seaweedfs_admin_env_file` | `/etc/seaweedfs/admin.env` | Environment file holding `WEED_ADMIN_PASSWORD` |
| `seaweedfs_admin_user` | `admin` | Admin UI username |
| `seaweedfs_backup_enabled` | `true` | Deploy the R2 -> SeaweedFS state backup timer |
| `seaweedfs_backup_r2_bucket` | `homelab-tfstate` | Source R2 bucket (primary state) |
| `seaweedfs_backup_dest_bucket` | `homelab-tfstate-backup` | Destination SeaweedFS bucket |
| `seaweedfs_backup_history_bucket` | `homelab-tfstate-history` | Bucket for replaced and deleted states |
| `seaweedfs_backup_history_days` | `365` | History retention |
| `seaweedfs_backup_max_delete` | `5` | Stop when more states than this disappeared from R2 |
| `seaweedfs_backup_schedule` | `*:0/15` | systemd `OnCalendar` sync interval |
| `seaweedfs_backup_rclone_config` | `/etc/seaweedfs/rclone.conf` | rclone config path |

## State backup (R2 -> SeaweedFS)

Keep **Cloudflare R2 as the primary** Terraform state backend and
**SeaweedFS as a DR copy**. The `seaweedfs-backup.timer` systemd timer mirrors
R2 to `homelab-tfstate-backup` every 15 minutes. R2 has no object versioning, so
each run first moves the states it would replace or delete to
`homelab-tfstate-history/<UTC time of the run>/` and removes history older than
365 days ([ADR-0095](../../../docs/adr/0095-keep-state-history-in-dated-directories.md)).

The run stops before changing anything when more than five states have
disappeared from R2. After confirming that the removal was intended, allow it
once:

```bash
sudo systemctl set-environment SEAWEEDFS_BACKUP_MAX_DELETE=<count>
sudo systemctl start seaweedfs-backup.service
sudo systemctl unset-environment SEAWEEDFS_BACKUP_MAX_DELETE
```

Prometheus alerts when no run has succeeded for an hour. The role therefore
needs the textfile collector from `playbooks/bootstrap.yaml`.

Trigger a sync immediately and inspect it:

```bash
sudo systemctl start seaweedfs-backup.service   # run once now
systemctl list-timers seaweedfs-backup.timer    # next scheduled run
journalctl -u seaweedfs-backup.service          # logs
```

### Restoring a state

A history directory holds the content that was current **until** that run. The
candidate for a given time is in the first directory after it that contains the
key, or in the backup bucket when there is none. State files contain secrets, so
keep the copy private and delete it afterwards.

History does not record when a key was created or recreated, so the candidate may
belong to a later state under the same key. Before changing the serial or pushing
it, confirm from other evidence, such as Git history, that the unit existed at
that time, and that the candidate's `lineage` is the intended one. Do not restore
it if either cannot be established.

```bash
rclone=(sudo -u seaweedfs rclone --config /etc/seaweedfs/rclone.conf)
"${rclone[@]}" lsf -R --files-only seaweedfs:homelab-tfstate-history | grep '/<key>$'
(umask 077; "${rclone[@]}" cat "seaweedfs:homelab-tfstate-history/<time>/<key>" > restored.tfstate)
```

Copy the file to the workstation and push it from the matching unit directory
with `terragrunt state push`. OpenTofu rejects an older serial, so
raise `serial` in the file above the current one instead of using `-force`. If
the primary state is empty or unreadable, push it as is.

## Public download buckets

The role creates buckets listed in `seaweedfs_public_buckets` and grants an
`anonymous` S3 identity `Read:<bucket>` only (no `List`), so any client can
fetch an object by key but cannot enumerate the bucket. Caddy serves them over
HTTPS:

```
https://s3.home.butaco.net/firmware/<file>      # -> SeaweedFS :8333, path-style
```

Direct (LAN, no TLS) access also works: `http://seaweedfs1.home.butaco.net:8333/firmware/<file>`.

The `cloud-images` bucket distributes the custom Proxmox images built by Packer.
`packer/push.sh` uploads each `<image>.img` and its `<image>.img.sha256`, and the
Terragrunt stack in `tf/customimage` makes Proxmox download them from
`https://s3.home.butaco.net/cloud-images/<file>` (pinned by the published sha256).

> **Sizing note (LXC):** serving multi-GB images is memory-heavy. In an
> unprivileged LXC the page cache counts against the memory cgroup — RAM and file
> cache share one cap — so a node large enough to *store* the images can still
> OOM-kill `weed` while *serving* them (symptom: `volume server has been killed`
> in `journalctl -u seaweedfs`, followed by a systemd restart; the cgroup OOM
> fires on the host, so it is absent from the container's `journalctl -k`). The
> `cloud-images` host (`tf/lxc/node3/seaweedfs`) runs **8GB RAM + 4GB swap** for
> this reason; size new deployments accordingly if they serve large objects.

Give the build host a dedicated upload key via `seaweedfs_s3_extra_identities`.
`packer/push.sh` uses single-part `PutObject` uploads. The upload identity has
`Read`, `Write` and `List` across all buckets without `Admin`. Verify large
image uploads before narrowing the scope of `Write`.

```yaml
seaweedfs_s3_extra_identities:
  - name: imagebuilder
    access_key: "{{ seaweedfs_imagebuilder_access_key }}"   # in seaweedfs.sops.yaml
    secret_key: "{{ seaweedfs_imagebuilder_secret_key }}"
    actions: ["Read", "Write", "List"]
```

## Single-node deployment

SeaweedFS has no replication. Losing its disk or host loses the local state
backup history and public download objects; the primary Terraform state remains
in Cloudflare R2. Bucket versioning protects against object overwrite or deletion,
not disk loss. Preserve any download objects that cannot be rebuilt elsewhere.

## Operations and management

- **S3 level (buckets/objects):** any S3 client works against the gateway
  (`:8333`) — the MinIO client `mc`, the AWS CLI, `rclone`, etc.
- **Admin GUI:** deployed as a separate `seaweedfs-admin` systemd service
  (`weed admin`) on `:{{ seaweedfs_admin_port | default(23646) }}`, providing
  cluster health, node status, and S3 bucket management.
  Disable with `seaweedfs_admin_enabled: false`.
  Set `seaweedfs_admin_user` / `seaweedfs_admin_password` for authentication.
  The role passes the password through `WEED_ADMIN_PASSWORD` in the environment
  file to keep it out of process arguments. **If `seaweedfs_admin_password` is empty,
  the admin UI runs without authentication** — always set it.
- **Status pages:** master UI on `:9333` (topology/volumes) and filer file browser
  on `:8888`, through an SSH tunnel to the host's loopback address.
- **CLI admin:** `weed shell` for advanced volume/maintenance operations.

## Usage

Run [playbooks/services/seaweedfs.yaml](../../playbooks/services/seaweedfs.yaml).
