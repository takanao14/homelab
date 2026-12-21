# toolbox_agent Role

Configures the isolated `agent` account, browser editor, git identity, and
per-repository deploy push keys on `toolbox1` (ADR-0091).

## Configuration

Set `toolbox_agent_iphone_public_key`, `toolbox_agent_editor_password_hash`,
`toolbox_agent_git_name`, `toolbox_agent_git_email`, and
`toolbox_agent_push_keys` in `$HOMELAB_SECRETS_DIR/ansible/host_vars/toolbox1.sops.yaml`.
Use a distinct Argon2 password and map a safe filename to one write-enabled
deploy private key per repository. Configure each host checkout with:

```bash
git config core.sshCommand 'ssh -o IdentitiesOnly=yes -o IdentityAgent=none -i ~/.ssh/push/<filename>'
```

Keep push keys outside project mounts. Verify `toolbox1` sees the `vpngw`
address as the SSH source. Override `toolbox_agent_ssh_source` only with the
verified VPN source address or dedicated VPN CIDR if it preserves client IPs.

## Usage

Apply [playbooks/services/toolbox_agent.yaml](../../playbooks/services/toolbox_agent.yaml):

```bash
ansible-playbook playbooks/services/toolbox_agent.yaml --limit toolbox1
```

Publish `vscode-agent.home.butaco.net` through the separate Caddy play and its
home DNS sync. Use the baseline admin key for Ansible because the toolbox agent
play converges the admin account's keys and moves iPhone access to `agent`.

## Herdr updates

For each Herdr update, download the pinned `herdr-linux-x86_64` release asset,
check its SHA-256 against the PR, and run:

```bash
gh release verify-asset <tag> herdr-linux-x86_64 --repo herdrdev/herdr
```

Review the verified release origin and release age before merging.
