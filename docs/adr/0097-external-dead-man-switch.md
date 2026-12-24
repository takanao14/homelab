# ADR-0097: Detect a silent alerting pipeline with an external dead man's switch

- **Status:** Accepted
- **Category:** Observability
- **Date:** 2026-12-24
- **Related:** [ADR-0004](0004-alertmanager-single-notification-hub.md)

## Context

Alertmanager is the only sender of alerts, and it runs in the prd cluster it
watches. When Prometheus, Alertmanager, the cluster, home power, or the internet
line fails, no alert is sent. Detecting that requires a receiver outside the home.

## Decision

Alertmanager forwards the always-firing `Watchdog` alert to
[Healthchecks.io](https://healthchecks.io) every 2 to 3 minutes. The service
notifies Slack, with email as a backup, about 10 minutes after the last signal.
Neither channel depends on Discord or on anything hosted at home.

This amends ADR-0004: Alertmanager remains the only hub, but it now has a second
receiver and secret.

The request carries a fixed body, because the default webhook payload contains
labels and internal URLs and Healthchecks.io stores request bodies. The service
still sees the source address, the arrival time, and the Alertmanager version.

## Alternatives considered

- **A CronJob that pings the service.** *Rejected*: it keeps reporting success
  while Prometheus or Alertmanager is down.
- **A webhook relay that strips the payload.** *Rejected*: Alertmanager can
  already send a custom payload, and a relay is one more component to fail.
- **A service that discards request bodies.** *Rejected* as the safeguard: that
  behaviour can change without notice.

## Consequences

- The signal proves the path from Prometheus through Alertmanager to the
  internet. It does not detect a rejected Discord webhook or a stopped Loki ruler.
- When only Prometheus stops, detection takes longer because Alertmanager keeps
  the last `Watchdog` active until it expires.
- Planned shutdowns also trigger a notification unless the check is paused.
- Healthchecks.io deletes accounts after a year without a login, following an
  email warning.
