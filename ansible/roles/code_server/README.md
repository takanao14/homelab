# code_server Role

Installs [code-server](https://github.com/coder/code-server) (browser-based VS
Code) on Debian-based systems and runs it as a systemd service for one account.

Access is over HTTPS through Caddy (`vscode.home.butaco.net`); code-server
itself serves plain HTTP and is never published to the internet.

All instances on a host share the package, so a package change restarts every
running instance, including those configured by another playbook. This ends the
sessions in their integrated terminals.

The role records the installed version for `playbooks/ops/version_audit.yaml`,
seeds editor preferences only once, and pins the initial workspace folder.

It requires an existing login account and reuses its SSH keys and Git settings.
Web UI access grants that account's shell and `sudo` rights; keep the service
off the internet and use a long random password. Do not run AI agents in the
operator instance on `toolbox1`
([ADR-0100](../../../docs/adr/0100-remote-operator-sops-via-1password-cli-sessions.md)).

## Variables

### Secrets (set in `group_vars/code_server.sops.yaml`)

| Variable | Description |
|----------|-------------|
| `code_server_user` | Existing login account the editor runs as |
| `code_server_hashed_password` | argon2 hash of the login password |

Generate the hash and store the output. Read the password interactively rather
than passing it as an argument: it stays out of shell history, and the shell
cannot expand `$`, `` ` `` or `!` inside it.

```bash
read -rs "pw?password: " && printf '%s' "$pw" | argon2 "$(openssl rand -hex 8)" -e; unset pw
```

`printf '%s'` matters. The argon2 CLI hashes stdin verbatim, so `echo` without
`-n` hashes the password *plus a newline* — the result is a valid-looking hash
that no browser login can ever match. `npx argon2-cli -e` works equally well
and takes no salt argument; the same newline caveat applies.

To check an existing hash against a password, re-derive it with the salt from
the stored value (field 5 of the `$`-separated encoded string, base64-decoded)
and compare the strings.

### Non-secret variables (in `defaults/main.yaml`)

| Variable | Default | Description |
|----------|---------|-------------|
| `code_server_release_tag` | [defaults/main.yaml](defaults/main.yaml) | GitHub release tag (Renovate-tracked with `code_server_sha256`) |
| `code_server_user` | (required) | Account the editor runs as |
| `code_server_group` | `{{ code_server_user }}` | Primary group of that account |
| `code_server_home` | `/home/{{ code_server_user }}` | Home directory |
| `code_server_workspace` | `{{ code_server_home }}/lab` | Folder opened on connect |
| `code_server_binary` | `/usr/bin/code-server` | Binary path (set by the package) |
| `code_server_bind_addr` | `0.0.0.0:8080` | Listen address |

`code_server_bind_addr` is not loopback because Caddy runs on `caddy1`, on a
different subnet.

## Extensions

code-server uses Open VSX, not the Microsoft Marketplace. The official
Anthropic `Anthropic.claude-code` extension is published there. Whether a given
extension works in a browser-hosted editor still has to be confirmed per
extension.

The extension bundles its own CLI copy for the chat panel; running `claude` in
the integrated terminal needs the standalone CLI installed separately. That
install is not managed by this role.

## Usage

Run [playbooks/services/code_server.yaml](../../playbooks/services/code_server.yaml).
