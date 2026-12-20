# netbox Role

Deploys [NetBox](https://github.com/netbox-community/netbox) IPAM/DCIM from the
upstream [netbox-docker](https://github.com/netbox-community/netbox-docker)
images as rootful Podman containers managed by systemd Quadlet (ADR-0046).
The web, worker, and both Valkey containers use `NoNewPrivileges=true`;
NetBox and its worker run without Linux capabilities. Database and Valkey
entrypoints retain their default capabilities to initialize ownership and drop
privileges.
PostgreSQL retains privilege escalation because the upstream `postgres` Alpine
image fails to start with `NoNewPrivileges` on netbox1. Direct UID 70 startup
bypasses `gosu` but still stalls during initialization; the cause remains
unresolved (ADR-0079).

## Functionality

- Deploys the `netbox` Podman network and five Quadlet units: `netbox`
  (Granian), `netbox-worker` (`manage.py rqworker`), `netbox-postgres`,
  `netbox-redis` (task queue) and `netbox-redis-cache`.
- Renders `netbox.env` and `netbox-postgres.env` under `/etc/netbox` at mode
  `0600`, and mounts `files/extra.py` over the image's example `extra.py` for
  settings netbox-docker does not read from the environment (secure cookies).
- Creates the bind-mounted media, reports and scripts directories owned by the
  image's `netbox` account, plus the PostgreSQL and Valkey data directories.
- Provisions the read-only identity used by the NetBox MCP server (see below).

Database migrations and `collectstatic` run in the image entrypoint on
container start, so the role does not invoke them. The role sets
`SKIP_SUPERUSER=true` to keep the admin password out of SOPS and `netbox.env`.
On a new deployment, create the admin account once and keep its password only
in the password manager:

```bash
sudo podman exec -it netbox /opt/netbox/venv/bin/python /opt/netbox/netbox/manage.py createsuperuser
```
Housekeeping needs nothing either: NetBox registers it as a built-in system job
that the worker's scheduler runs daily.

## Networking

Only `netbox` publishes a port (`netbox_port` → Granian's 8080), and Granian
serves `/static` itself, so the deployment has no reverse proxy of its own;
Caddy terminates TLS and proxies straight to that port. PostgreSQL and both
Valkey instances are reachable only from the `netbox` Podman network, so the
Valkey instances run without passwords — nothing outside that network can
connect to them.

## MCP identity

`tasks/mcp.yaml` provisions the account behind
[`scripts/netbox-mcp.sh`](../../../scripts/netbox-mcp.sh):

- `mcp-readers` grants only `view` on models in
  `netbox_mcp_permission_app_labels`.
- `mcp-netbox` receives only that group's grants and has no usable password,
  preventing password-based token provisioning at `/api/users/tokens/provision/`.
- Its v2 API token has `write_enabled = False`, rejecting unsafe methods before
  model permissions are checked.

The scripts run through `podman exec -i netbox … manage.py shell` on stdin to
keep token plaintext out of process arguments. Each run corrects permission and
token drift and removes superseded tokens.

Leaving `users` out of `netbox_mcp_permission_app_labels` does **not** hide the
account's own token: NetBox's built-in `DEFAULT_PERMISSIONS` grants every user
self-service `view`/`add`/`change`/`delete` on tokens constrained to `$user`
(likewise for bookmarks, notifications, and subscriptions in `extras`). So
`GET /api/users/tokens/` returns this account's own row. That row exposes
metadata only — `key` and `pepper_id`, with the plaintext serialized as `null`
and the secret unrecoverable from the HMAC — and the write flag is what stops
the account from minting itself a write-enabled token.

NetBox stores only an HMAC of a v2 token's secret half, so the value cannot be
read back after creation. The desired token is therefore generated outside
NetBox by `scripts/netbox-mcp-token.sh`, stored in `$HOMELAB_SECRETS_DIR/mcp/secrets.sops.env`, and
passed in as `NETBOX_TOKEN` — the same value the MCP launcher uses. When
`NETBOX_TOKEN` is unset the group, permission, and user are still created and
the token step is skipped with a message. Like the other `manage.py` tasks in
this role, both steps are skipped under `--check`.

Rotation is the same flow as first setup: generate a new value, update the
encrypted env file, and re-run the play. A changed secret or a rotated
`API_TOKEN_PEPPERS` entry both surface as a digest mismatch, and the token row
is replaced.

## Variables

### Secrets (must be set in SOPS-encrypted files)

| Variable | Description |
|----------|-------------|
| `netbox_db_password` | PostgreSQL password for the `netbox` user |
| `netbox_secret_key` | Django secret key |
| `netbox_api_token_pepper` | Token hash pepper; required for the v2 API tokens NetBox issues by default |

`POSTGRES_PASSWORD` applies only when the database is initialized, so a changed
`netbox_db_password` locks NetBox out until the role password matches. Update it
from stdin before re-running the play; the value must be alphanumeric:

```bash
sops -d --extract '["netbox_db_password"]' "$HOMELAB_SECRETS_DIR/ansible/group_vars/netbox.sops.yaml" \
  | python3 -I -c 'import sys; p = sys.stdin.read().strip(); assert p.isalnum(); print(f"ALTER ROLE netbox PASSWORD \x27{p}\x27;")' \
  | ssh <netbox-host> 'sudo podman exec -i netbox-postgres psql -U netbox -d netbox -q -v ON_ERROR_STOP=1'
```

### MCP identity variables (from the environment)

| Variable | Description |
|----------|-------------|
| `netbox_mcp_token` | v2 API token, read from `NETBOX_TOKEN`; empty skips token creation |

### Non-secret variables (in `defaults/main.yaml`)

| Variable | Default | Description |
|----------|---------|-------------|
| `netbox_version` | [defaults/main.yaml](defaults/main.yaml) | NetBox release half of the image tag |
| `netbox_docker_version` | [defaults/main.yaml](defaults/main.yaml) | netbox-docker release half of the image tag |
| `netbox_pg_image` | `docker.io/postgres:19-alpine` | PostgreSQL image; track the upstream compose file |
| `netbox_redis_image` | [defaults/main.yaml](defaults/main.yaml) | Valkey image; track the upstream compose file |
| `netbox_domain` | `netbox.home.butaco.net` | `ALLOWED_HOSTS` and `CSRF_TRUSTED_ORIGINS` entry |
| `netbox_port` | `8080` | Published port Caddy proxies to |
| `netbox_base_dir` | `/opt/netbox` | Parent of the media, reports and scripts bind mounts |
| `netbox_pg_data_dir` | `/var/lib/netbox-postgresql` | PostgreSQL data directory |
| `netbox_redis_data_dir` | `/var/lib/netbox-redis` | Task-queue Valkey append-only file |
| `netbox_config_dir` | `/etc/netbox` | Directory holding the env files and `extra.py` |
| `netbox_container_uid` / `netbox_container_gid` | `999` / `0` | Ownership the image expects on the bind mounts |
| `netbox_db_name` | `netbox` | PostgreSQL database name |
| `netbox_db_user` | `netbox` | PostgreSQL username |
| `netbox_mcp_enabled` | `true` | Provision the MCP identity |
| `netbox_mcp_username` | `mcp-netbox` | MCP service account username |
| `netbox_mcp_group` | `mcp-readers` | Group carrying the view-only permission |
| `netbox_mcp_permission_name` | `mcp-readers-view` | `ObjectPermission` name |
| `netbox_mcp_permission_app_labels` | `circuits`, `dcim`, `ipam`, `tenancy`, `virtualization`, `vpn`, `wireless` | Apps whose every model is readable; `users`, `core`, and `extras` are deliberately excluded, subject to the `DEFAULT_PERMISSIONS` caveat above |
| `netbox_mcp_permission_object_types` | `[]` | Extra individual object types as `app_label.model` |
| `netbox_mcp_token_description` | `NetBox MCP server (read-only)` | Description recorded on the token |

## Dependencies

- [`podman`](../podman/README.md), declared in `meta/main.yaml`.

## Usage

Run [playbooks/services/netbox.yaml](../../playbooks/services/netbox.yaml).
