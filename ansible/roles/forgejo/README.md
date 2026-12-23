# forgejo Role

Installs and configures [Forgejo](https://forgejo.org/) self-hosted Git service on Debian-based systems.

SQLite keeps the Git service self-contained without a separate
database service. The database and repositories live under `forgejo_home`.

## Variables

### Secrets (must be set in inventory vars or SOPS-encrypted files)

| Variable | Description |
|----------|-------------|
| `forgejo_secret_key` | Secret key for CSRF/encryption |
| `forgejo_internal_token` | Internal API token |
| `forgejo_jwt_secret` | JWT signing secret |
| `forgejo_lfs_jwt_secret` | LFS JWT signing secret |

### Non-secret variables (in `defaults/main.yaml`)

| Variable | Default | Description |
|----------|---------|-------------|
| `forgejo_version` | [defaults/main.yaml](defaults/main.yaml) | Forgejo version to install |
| `forgejo_sha256` | [defaults/main.yaml](defaults/main.yaml) | SHA-256 of the pinned Linux amd64 release binary |
| `forgejo_user` | `git` | System user |
| `forgejo_group` | `git` | System group |
| `forgejo_home` | `/var/lib/forgejo` | Home and data directory |
| `forgejo_config_dir` | `/etc/forgejo` | Config directory |
| `forgejo_binary` | `/usr/local/bin/forgejo` | Binary path |
| `forgejo_domain` | `forgejo.home.butaco.net` | Public domain name |
| `forgejo_ssh_domain` | (None) | SSH domain name (optional, defaults to `forgejo_domain`) |
| `forgejo_http_port` | `3000` | HTTP listen port |
| `forgejo_ssh_port` | `2222` | SSH listen port |
| `forgejo_db_type` | `sqlite3` | Database backend |
| `forgejo_db_path` | `{{ forgejo_home }}/data/forgejo.db` | SQLite database path |

## Usage

Run [playbooks/services/forgejo.yaml](../../playbooks/services/forgejo.yaml).

Self-registration is disabled, so administrators add users in Site Administration.
On a new instance, set `username` and `email` and create the first administrator
on the server (paths are the role defaults):

```bash
sudo -u git /usr/local/bin/forgejo \
  --config /etc/forgejo/app.ini \
  --work-path /var/lib/forgejo \
  admin user create --admin \
  --username "$username" --email "$email" --random-password
```

The command prints the generated password; do not capture its output in logs.
