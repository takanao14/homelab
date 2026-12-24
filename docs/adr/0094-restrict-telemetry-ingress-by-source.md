# ADR-0094: Restrict telemetry ingestion by source range

- **Status:** Accepted
- **Category:** Observability
- **Date:** 2026-12-24
- **Related:** [ADR-0060](0060-mcp-relies-on-bearer-authentication.md)

## Context

Hosts outside the cluster send logs to Loki and Proxmox metrics to Alloy
through LoadBalancer Services. Neither endpoint authenticates clients, and
Loki serves its query API on the same port as ingestion. Client credentials
would need a secret on every sender.

ADR-0060 found that source ranges fail behind the shared Gateway because
forwarding replaces the client address. Cilium instead checks
`loadBalancerSourceRanges` on the node that receives the packet, before that
translation. It does not apply them to the Service's NodePort.

## Decision

Allow only the known senders with `loadBalancerSourceRanges`, and pin both
Services to `service.cilium.io/type: LoadBalancer` so no NodePort is served.
The Loki chart cannot set source ranges, so the wrapper chart owns a separate
Service for external senders and the chart's Service becomes ClusterIP.

## Consequences

A new sender outside the ranges times out until they are extended. An allowed
host can still use the whole API on its port, and clients that vpngw translates
to its own address count as vpngw.
