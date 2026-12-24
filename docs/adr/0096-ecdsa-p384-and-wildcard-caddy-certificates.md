# ADR-0096: Use ECDSA P-384 leaf certificates and a wildcard certificate on Caddy

- **Status:** Accepted
- **Category:** Network & DNS
- **Date:** 2026-12-24
- **Related:** [ADR-0008](0008-caddy-https-upstream-for-self-signed-backends.md),
  [ADR-0010](0010-sandbox-argocd-uses-http-only-gitops-bootstrap.md),
  [ADR-0078](0078-validate-ansible-role-inputs-by-layer.md)

## Context

In December 2026 Google announced that Chrome will stop trusting public CA keys
using ECDSA P-256 on 2027-03-15, and both Google and Let's Encrypt recommend
moving leaf keys away from ECDSA P-256 and RSA 2048 toward ECDSA P-384 (or RSA
3072+).

Auditing the live homelab certificates showed that Let's Encrypt Generation Y
chains (`YE1`/`Root YE` with P-384, `YR1`/`YR2`/`Root YR` with RSA) are not
blocked by Chrome's CA distrust, but both ingress tiers still relied on implicit
defaults:

- `cert-manager` (`*.prd.butaco.net`) issued an RSA 2048 wildcard certificate.
- Caddy (`*.home.butaco.net`) issued 19 separate ECDSA P-256 certificates, one
  per site block, even though Cloudflare DNS-01 was already configured.
- Proxmox VE (`:8006`) already issued RSA 4096 certificates and required no
  change.

## Decision

- Set `spec.privateKey` on the `cert-manager` wildcard `Certificate` to ECDSA
  P-384 with `rotationPolicy: Always`.
- Set Caddy's ACME `key_type` to `p384` via `caddy_acme_key_type`.
- Consolidate Caddy's `*.home.butaco.net` sites under a single wildcard site
  block (`caddy_wildcard_domain: home.butaco.net`) using per-host `handle`
  matchers and a fallback `handle { abort }`.
- Validate in the Caddy role that every site is a unique single-label subdomain
  of `caddy_wildcard_domain` whenever wildcard mode is active.

## Alternatives considered

- **Keep 19 per-site certificates on Caddy and only set `key_type p384`** —
  smaller template diff, but keeps per-site DNS-01 issuance delays, multiplies
  renewals as sites grow and certificate lifetimes shorten, and logs every new
  internal hostname in Certificate Transparency. *Rejected.*
- **Use RSA 3072 or 4096 for leaf keys** — satisfies Let's Encrypt's updated
  minimums, but ECDSA P-384 aligns with Let's Encrypt's preferred ECDSA default
  and matches the `YE1`/`Root YE` P-384 chain. *Rejected.*
- **Return HTTP 404 for unknown `*.home.butaco.net` hosts** — leaks that Caddy
  terminated TLS for an unconfigured hostname; `abort` matches the previous
  per-site behavior more closely. *Rejected.*

## Consequences

- Both ingress tiers (`*.prd.butaco.net` and `*.home.butaco.net`) now share the
  same model: one ECDSA P-384 wildcard certificate per zone via Let's Encrypt
  DNS-01.
- Adding a new `home.butaco.net` site to `caddy_upstreams` or `caddy_redirects`
  serves HTTPS immediately without waiting for a new ACME challenge and without
  publishing the new hostname in Certificate Transparency logs.
- All Caddy sites under `caddy_wildcard_domain` must be single-label subdomains
  of that zone; multi-label subdomains or additional zones require either
  leaving `caddy_wildcard_domain` empty or extending the template.
