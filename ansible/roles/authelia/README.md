# authelia Role

Deploys [Authelia](https://www.authelia.com/) as a root system Podman Quadlet
unit with `NoNewPrivileges=true`, no capabilities, and container UID/GID 61003
on the LLDAP host (ADR-0067, ADR-0079). Caddy publishes the portal at
`https://auth.home.butaco.net`; prd Envoy Gateway calls
`/api/authz/ext-authz/` on `authelia_http_port` directly.

## Functionality

- Authenticates against LLDAP over LDAPS with the read-only
  `identity_ldap_authelia_user` account, trusting `roles/sssd/files/lldap-server.pem`.
- Admits each `authelia_access_rules` domain to any of its groups with
  `one_factor` and denies every other request.
- Issues one session cookie for `authelia_cookie_domain` with an absolute
  `authelia_session_expiration` lifetime and no remember-me. An absolute lifetime
  avoids relying on inactivity-based refresh: Envoy Gateway cannot return the
  required ext_authz success cookies to browsers (ADR-0067).
- Disables password reset and change; users change passwords in LLDAP.
- Keeps sessions in memory without an external session store; expect a restart
  to sign everyone out. SQLite under `authelia_data_dir` holds regulation and
  second-factor state. Configuration and secrets are mounted read-only;
  SQLite and the filesystem notifier share the separate writable `/data` mount.

## Variables

### SOPS-managed variables

Store these in `$HOMELAB_SECRETS_DIR/ansible/group_vars/authelia.sops.yaml`. Each must be
a random string of at least 64 characters.

| Variable | Description |
|----------|-------------|
| `authelia_session_secret` | Session encryption secret |
| `authelia_storage_encryption_key` | SQLite encryption key; changing it makes the database unreadable |
| `authelia_reset_password_jwt_secret` | Required by Authelia even with password reset disabled |

`authelia_ldap_password` defaults to `identity_ldap_authelia_password` from
`all.sops.yaml`, which the `lldap` role also uses for this account.

### Defaults

| Variable | Default | Description |
|----------|---------|-------------|
| `authelia_version` | [defaults/main.yaml](defaults/main.yaml) | Renovate-managed image tag |
| `authelia_http_port` | `9091` | Portal and authz endpoint |
| `authelia_access_rules` | GPU Switch and Headlamp | Protected domains and admitted groups |
| `authelia_session_expiration` | `8h` | Absolute session lifetime |
| `authelia_container_uid` / `authelia_container_gid` | `61003` / `61003` | Non-root runtime IDs; checked for host allocation conflicts |
| `authelia_data_dir` | `/opt/authelia/data` | Writable SQLite and notifier directory |
| `authelia_migrate_legacy_state` | `false` | Explicitly migrate an existing database from the config directory while stopped |

## Operations

- **Existing root deployment:** run the service playbook with
  `-e authelia_migrate_legacy_state=true` to move the legacy database and notifier
  into the data directory. The role rejects an implicit empty-state replacement
  and retains a protected migration backup under `/var/backups`.
- **New protected host:** add an `authelia_access_rules` entry, run
  `ansible-playbook playbooks/services/authelia.yaml`, then point the host's
  forward auth at Authelia.
- **LDAPS certificate rotation:** `playbooks/ops/lldap_cert_rotate.yaml`
  includes this playbook; Authelia rejects LDAPS until it has the new
  certificate.
- **Secret rotation:** changing `authelia_session_secret` ends existing
  sessions. While every rule is `one_factor`, SQLite holds only regulation
  state, so rotate `authelia_storage_encryption_key` with a fresh database:
  stop `authelia`, move `data/db.sqlite3` and `config/configuration.yml` aside,
  then rerun the playbook. The role rejects a configuration without its
  database as lost state.
- **Recovery:** rebuild the VM and run the lldap and authelia playbooks. Losing
  SQLite drops regulation and second-factor state.

### Health checks

```sh
systemctl is-active authelia
curl -fsS http://127.0.0.1:9091/api/health
```
