# users Role

Manages local user accounts on shared VMs, including passwords, login state,
shells, and optional sudo access.

## Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `users_accounts` | `[]` | Accounts to manage. Each item requires `name` and `password`; optional keys are `shell`, `sudo`, and `state` |
| `users_default_shell` | `/bin/bash` | Default shell for enabled accounts |
| `users_create_home` | `true` | Create home directories |
| `users_password_scheme` | `sha512` | Password hashing scheme used on the control node |

Store `users_accounts` in a SOPS-encrypted
`$HOMELAB_SECRETS_DIR/ansible/group_vars/shared_vms.sops.yaml` file when the
`shared_vms` inventory group is enabled. Supply plaintext passwords only inside
the encrypted file; the role hashes them on the control node before passing
them to the user module.

Setting an account's `state` to `disabled` expires and locks the account,
assigns a nologin shell, and removes supplementary groups while preserving its
home directory. Returning the state to `enabled` reverses those restrictions.

## Usage

Run [playbooks/common/users.yaml](../../playbooks/common/users.yaml).
