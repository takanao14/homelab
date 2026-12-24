# caddy Role

Installs and configures [Caddy](https://caddyserver.com/) as a reverse proxy on Debian-based systems. By default it terminates HTTPS, using the Cloudflare DNS-01 challenge for automatic TLS certificate issuance via Let's Encrypt. Setting `caddy_acme_enabled: false` turns a host into a plain HTTP front end instead.

Each site is either a reverse proxy (`caddy_upstreams`) or a redirect that Caddy answers itself (`caddy_redirects`).

Caddy has no web UI. For the current list of sites and how they relate to the
other ingress paths, see [`docs/service-routing.md`](../../../docs/service-routing.md).

## Functionality

- Creates a dedicated system user/group (`caddy`).
- Builds Caddy with the Cloudflare DNS plugin on the controller with xcaddy ([ADR-0068](../../../docs/adr/0068-build-caddy-on-the-ansible-controller.md)) and installs it only when the host binary's embedded build info differs from the pinned versions ([ADR-0092](../../../docs/adr/0092-drop-caddy-build-hash-pin.md)). The controller needs `go`; it downloads the pinned toolchain itself.
- Sets `CAP_NET_BIND_SERVICE` to allow binding to ports 80/443 without root.
- Deploys `/etc/caddy/Caddyfile` from a Jinja2 template.
- Deploys `/etc/caddy/caddy.env` with the Cloudflare API token, and removes it again when ACME is disabled.

## ACME and HTTP-only hosts

With `caddy_acme_enabled: true` (the default) the Caddyfile carries a global
options block with the ACME issuer and `key_type`. When `caddy_wildcard_domain`
is set, all sites are routed inside a single `*.<domain>` site block using
per-host `handle` matchers with a fallback `handle { abort }`, so Caddy manages
one wildcard certificate for the zone; every site hostname must be a unique
single-label subdomain of that domain. When `caddy_wildcard_domain` is empty,
each site uses its own site block and certificate.

For hosts that must serve plain HTTP without ACME credentials, set
`caddy_acme_enabled: false`. The role:

- omits the global options block;
- prefixes every site address with `http://`, which serves the site on port
  80 and suppresses Automatic HTTPS, so Caddy never contacts an ACME CA;
- skips the `cloudflare_api_token` requirement and removes any existing
  `/etc/caddy/caddy.env` so the credential does not linger.

The systemd unit references the environment file as `EnvironmentFile=-...`, so
Caddy still starts when the file is absent.

## Variables

### Secrets (from `group_vars/caddy.sops.yaml`)

Only required when `caddy_acme_enabled` is `true`.

| Variable | Description |
|----------|-------------|
| `cloudflare_api_token` | Cloudflare API token with `Zone:DNS:Edit` permission |
| `caddy_acme_email` | Email address for Let's Encrypt account (expiry notifications) |

### Non-secret variables

| Variable | Default | Description |
|----------|---------|-------------|
| `caddy_binary` | `/usr/local/bin/caddy` | Binary path |
| `caddy_version`, `caddy_cloudflare_version`, `caddy_xcaddy_version`, `caddy_go_version` | see defaults | Build pins tracked by Renovate |
| `caddy_build_dir` | `~/.cache/homelab/caddy` | Controller-side xcaddy and build cache |
| `caddy_config` | `/etc/caddy/Caddyfile` | Caddyfile path |
| `caddy_env_file` | `/etc/caddy/caddy.env` | Environment file path |
| `caddy_acme_enabled` | `true` | Issue certificates via ACME. `false` serves every site over plain HTTP |
| `caddy_acme_ca` | Let's Encrypt production | ACME CA directory endpoint |
| `caddy_acme_key_type` | `p384` | ACME leaf certificate key type |
| `caddy_wildcard_domain` | `""` | Base domain for a single `*.<domain>` wildcard block when ACME is enabled (`home.butaco.net` in `group_vars/caddy.yaml`) |
| `caddy_upstreams` | `[]` | List of reverse proxy upstreams (set in `group_vars/caddy.yaml`) |
| `caddy_redirects` | `[]` | List of redirect-only sites (set in `group_vars/caddy.yaml`) |
| `caddy_log_redacted_headers` | `[X-Runner-Token]` | Request headers deleted from logs; Caddy already redacts `Authorization` and `Cookie` |

`caddy_upstreams` structure:

```yaml
caddy_upstreams:
  - hostname: ns1.home.butaco.net
    backend: 192.168.10.233:8081
  # HTTPS upstream with a self-signed cert (e.g. TrueNAS):
  - hostname: truenas-ui.home.butaco.net
    backend: 192.168.20.10:443
    scheme: https        # optional, defaults to "http"
    tls_insecure: true   # optional, skip cert verification on the Caddy->upstream leg
```

| Upstream field | Default | Description |
|----------------|---------|-------------|
| `hostname` | – | Public hostname Caddy serves (Let's Encrypt cert) |
| `backend` | – | Upstream `host:port` |
| `scheme` | `http` | Upstream scheme (`http` or `https`) |
| `tls_insecure` | `false` | Skip TLS verification for an `https` upstream using a self-signed cert |

`caddy_redirects` structure:

```yaml
caddy_redirects:
  - hostname: www2.home.butaco.net
    target: https://www.prd.butaco.net
  # Permanent (301) redirect:
  - hostname: old.home.butaco.net
    target: https://new.prd.butaco.net
    code: permanent
```

| Redirect field | Default | Description |
|----------------|---------|-------------|
| `hostname` | – | Public hostname Caddy serves |
| `target` | – | Redirect target origin. Caddy appends the request URI to preserve paths and query strings |
| `code` | `temporary` | `temporary` (302), `permanent` (301), or an explicit 3xx status code |

`code` defaults to `temporary` on purpose: browsers cache a 301 indefinitely, so
a permanent redirect is hard to take back if the hostname is later repurposed.
Start with the default and switch to `permanent` once the mapping is settled.

## Secrets Setup

```bash
sops edit $HOMELAB_SECRETS_DIR/ansible/group_vars/caddy.sops.yaml
```

## Dependencies

`community.general` collection (for `capabilities` module).

## Usage

```bash
ansible-playbook playbooks/services/caddy.yaml
```

The playbook's `sync_dns` play also writes one `home.butaco.net` A record per
site into `dns-record/home-zone.js` in the `homelab-dns` repository, and
commits and pushes it. A rerun retries a failed push; the play stops if the push
would also publish commits it did not make. The play includes both
`caddy_upstreams` and `caddy_redirects`, so a new site needs no manual DNS work.
Set `HOMELAB_DNS_PATH` if the checkout is not at
`~/homelab-dns`; a missing checkout fails the play. Run only that part with
`--tags sync_dns`, or skip it with `--skip-tags sync_dns`.
