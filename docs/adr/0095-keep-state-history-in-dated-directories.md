# ADR-0095: Keep Terraform state history in dated directories

- **Status:** Accepted
- **Category:** Provisioning
- **Date:** 2026-12-24
- **Related:** [ADR-0018](0018-seaweedfs-data-on-usb-ssd-directory-storage.md)

## Context

Cloudflare R2 holds the primary Terraform state and has no object versioning.
SeaweedFS mirrors it every 15 minutes, so a deleted or damaged state reached the
only copy before anyone could react.

## Decision

Before the mirror replaces or deletes a state, rclone moves it to a separate
history bucket, under the time of the run. History is kept for one year. A run
that would remove many states at once stops before changing anything.

## Alternatives considered

- **SeaweedFS bucket versioning.** *Rejected*: it can be suspended but never
  returned to the unversioned state, it needs a lifecycle rule for retention, and
  restoring means selecting version IDs.

## Consequences

Only the content seen by a run is kept, so a state replaced twice within 15
minutes loses the middle version. History shares the SeaweedFS disk with the
mirror: it protects against mistakes in R2, not against losing that disk.
