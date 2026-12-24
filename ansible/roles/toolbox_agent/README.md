# toolbox_agent Role

Configures the isolated `agent` account, browser editor, git identity, and
GitHub App access on `toolbox1`
([ADR-0091](../../../docs/adr/0091-isolate-toolbox-agent-workloads.md)).

## Configuration

Set the SOPS secrets, App ID, and installation ID described in
[Toolbox agent](../../README.md#toolbox-agent). Use an editor password distinct
from the operator editor's and store its Argon2 hash. The App installation must
include every repository in `toolbox_agent_github_repositories`; tokens are
requested for that list only.

The role installs the App private key at
`/home/agent/.config/github-app/private-key`, and `github-app-token` caches the
current installation token in `/home/agent/.cache/github-app-token`. Keep both
outside project mounts. `gh` uses the token directly, and git uses it for HTTPS
remotes. Switch a host checkout that uses SSH with:

```bash
git remote set-url origin https://github.com/<owner>/<repository>.git
```

Verify `toolbox1` sees the `vpngw` address as the SSH source. Override
`toolbox_agent_ssh_source` only with the verified VPN source address or
dedicated VPN CIDR if it preserves client IPs.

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
