# OpenClaw

`openclaw1` runs Ubuntu 26.04 and the pinned OpenClaw image through a
systemd-managed rootless Podman container under `openclaw-svc`. Open the Web UI at
`https://openclaw.home.butaco.net` over VPN.
The VM firewall admits Gateway traffic only from Caddy. SSH forwarding remains
available for recovery:

```sh
ssh -L 18789:127.0.0.1:18789 takanao@192.168.20.23
```

Browse to `http://127.0.0.1:18789` through the tunnel, or use the Caddy URL,
and enter the Gateway token from the
SOPS-encrypted `openclaw.sops.yaml` inventory file. Do not print the token in
logs or copy it to another repository. The token authenticates the UI; the
`sk-local` provider marker is not a Lemonade credential.
Approve a new browser's device pairing on the VM after entering the token.

Start terminal chat with `ssh -t takanao@192.168.20.23 openclaw-tui`, or run
`openclaw-tui` on the VM. The wrapper uses the existing Gateway container and
credentials and forwards arguments to `openclaw tui`.

OpenClaw uses Lemonade's OpenAI-compatible endpoint and
`Gemma-4-12B-it-MTP-GGUF`, with a 262,144-token context matching the
Lemonade runtime. The `minimal` tool profile adds Web search, URL fetching, and the Grafana and NetBox MCP tools selected
in `group_vars/mcp_client.yaml`; filesystem and shell tools remain disabled. The Gateway state, including sessions, is
stored under `/var/lib/openclaw-rootless`. Recovery rebuilds empty state from
Ansible/SOPS; backups are not required, and sessions and pairings are disposable.

Lemonade must be selected in gpu-switch before a model request can succeed.
Switching the GPU to another workload, or completing a planned shutdown,
leaves OpenClaw unable to answer until Lemonade is selected again.

Deploy with `ansible-playbook playbooks/services/openclaw.yaml` from `ansible/`.
Afterward, check the systemd unit, `openclaw security audit`, a direct model
response, and a Web UI conversation.

The shared `mcp_client` role reads caller tokens from `$HOMELAB_SECRETS_DIR/mcp/secrets.sops.env`
and writes `/etc/openclaw-rootless/mcp.env` as `openclaw-svc` with mode `0600`. Podman passes them
as environment variables; the JSON config contains references only. Token
changes restart the Gateway. VM backups contain this plaintext file. Rotate
server and client tokens together using the procedure in `k8s/mcp/README.md`.

The container runs Node directly with a stable hostname so Gateway signals and
dead-owner lease detection survive container replacement. Bypassing the image's
init avoids its signal-forwarding permission error with all capabilities dropped.
Podman allows the Gateway's 330-second shutdown budget before forcing
termination. A restart may
wait for active requests to drain; after an abrupt stop, an unverifiable owner
lease can still take up to five minutes to expire. Preserve the state database.

Web search uses Parallel's anonymous free tier through the pinned external
plugin; queries are sent to Parallel. `web_fetch` reads public URLs directly.
Both tools retain their private-address protection. The plugin directory is
root-owned and mounted read-only into the container.

The homelab inventory enables rootless operation with fresh state. Rebuilds
require browser devices to pair again.
Other inventories must explicitly opt in using the
[shared procedure](../podman/README.md#opt-in-rootless-services). The system service
name, root firewall ordering, and restart notifications stay unchanged.
