# seaweedfs Role

Installs and configures a standalone [SeaweedFS](https://github.com/seaweedfs/seaweedfs)
server with the S3 gateway enabled, on Debian-based systems (LXC or VM).

Stores a versioned disaster-recovery copy of Terraform state from Cloudflare R2
and serves public download buckets for firmware and cloud images.

The role runs SeaweedFS in all-in-one mode (`weed server -filer -s3`), which
starts master, volume, filer, and the S3 gateway in a single process — suitable
for a single-node homelab backend.

## Functionality

- Creates the `seaweedfs` system user/group and required directories.
- Downloads the pinned `weed` binary from GitHub releases.
- Deploys the S3 identity config (`/etc/seaweedfs/s3.json`) and a systemd unit.
- Creates configured public download buckets.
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
| `seaweedfs_backup_dest_bucket` | `homelab-tfstate-backup` | Destination SeaweedFS bucket (versioned) |
| `seaweedfs_backup_schedule` | `*:0/15` | systemd `OnCalendar` sync interval |
| `seaweedfs_backup_rclone_config` | `/etc/seaweedfs/rclone.conf` | rclone config path |

## State backup (R2 -> SeaweedFS)

Keep **Cloudflare R2 as the primary** Terraform state backend and
**SeaweedFS as a DR copy**. R2 has no object versioning, so SeaweedFS
also provides the version history: a one-way `rclone sync` (R2 -> SeaweedFS)
runs on the `seaweedfs-backup.timer` systemd timer (default every 15 minutes),
and destination bucket versioning preserves history across overwrites.

The role installs `rclone`, writes `/etc/seaweedfs/rclone.conf` (an `r2` and a
`seaweedfs` remote), and enables the timer. It does **not** create the backup
destination bucket because it needs versioning enabled. Create it once with
versioning enabled, using the SeaweedFS S3 gateway (the `terraform` identity has
`Admin`):

```bash
export AWS_ACCESS_KEY_ID=<seaweedfs_s3_access_key>
export AWS_SECRET_ACCESS_KEY=<seaweedfs_s3_secret_key>
ENDPOINT=http://<host>:8333

aws --endpoint-url "$ENDPOINT" s3api create-bucket --bucket homelab-tfstate-backup
aws --endpoint-url "$ENDPOINT" s3api put-bucket-versioning \
  --bucket homelab-tfstate-backup \
  --versioning-configuration Status=Enabled
```

Trigger a sync immediately and inspect it:

```bash
sudo systemctl start seaweedfs-backup.service   # run once now
systemctl list-timers seaweedfs-backup.timer    # next scheduled run
journalctl -u seaweedfs-backup.service          # logs
```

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
