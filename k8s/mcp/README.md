# MCP servers

The prd app-of-apps deploys Grafana and NetBox MCP into `mcp`. Each HTTPRoute
publishes `/mcp` through `gateway-system/shared-gateway-envoy` on HTTPS.
The wildcard prd certificate covers both hostnames, and prd external-dns owns
records created from HTTPRoutes. Each server requires its own bearer token.

The `k8s-mcp` OpenBao policy grants prd ESO read access to `k8s/mcp/*` only.
Apply the OpenBao configuration and re-register prd ESO first.
`scripts/secrets/admin/seed-mcp.sh` reads four values from
`$HOMELAB_SECRETS_DIR/mcp/secrets.sops.env` and writes changed values to `k8s/mcp/grafana` and
`k8s/mcp/netbox`. Run it after the OpenBao policy is applied and before syncing
the Argo CD application. It does not print values. Re-run it after rotation;
ESO refreshes hourly; [Reloader](../reloader/README.md#configuration)
automatically restarts the affected Deployment after the Secret changes.

Codex and Claude Code use the HTTP entries in `.codex/config.toml` and
`.mcp.json`. Restart each client after changing these files. The header helper
uses `MCP_GRAFANA_SERVER_TOKEN` or `MCP_NETBOX_SERVER_TOKEN` when the client's
environment sets it and otherwise decrypts the file, so no terminal environment
inheritance is needed. After rotation, restart any client that inherited the old
value from a fresh shell. Clients that cannot run a header helper, such as
IntelliJ IDEA, register `scripts/mcp-http-proxy.sh <server>` by absolute path as a stdio server; it
runs Homebrew `mcp-proxy` against the `.mcp.json` URL. OpenClaw and Hermes receive caller tokens through the shared Ansible
`mcp_client` role; redeploy both service playbooks after rotation, restart
OpenClaw and the Hermes Dashboard. Pause evaluations while server and client tokens
differ.

Check `ExternalSecret` readiness, then confirm each HTTPS endpoint returns `401`
without a bearer token and with the other server's token. Initialize both MCP
connections, list tools, query a bounded Loki range, and fetch a known NetBox
object.
