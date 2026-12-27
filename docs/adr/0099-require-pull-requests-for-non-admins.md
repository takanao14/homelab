# ADR-0099: Require pull requests on main for everyone but admins

- **Status:** Accepted
- **Category:** Repository & delivery
- **Date:** 2026-12-28
- **Implemented:** 2026-12-21
- **Related:** amends [ADR-0005](0005-renovate-native-automerge-over-branch-protection.md),
  [ADR-0091](0091-isolate-toolbox-agent-workloads.md)

## Context

ADR-0005 left `main` unprotected so that the operator could push directly. The
toolbox agent now has a GitHub App with write access, and a merge to `main` is a
production deploy, so it must not be able to merge its own work.

## Decision

The `require-pr-main` ruleset requires a pull request with one approval.
Repository admins bypass it entirely; Renovate bypasses it only through pull
requests, so its automerge keeps working. Renovate still decides from the checks
itself, as in ADR-0005.

Do not require status checks. Workflows run only for matching paths, so a
required check would block every pull request that does not trigger it.

## Alternatives considered

- **Required checks with always-run workflows.** *Rejected*: every workflow would
  need reworking, and Renovate already waits for the checks that run.
- **No ruleset.** *Rejected*: the agent could deploy without review.

## Consequences

Admins can still merge or push with failing checks. Anything running with admin
credentials bypasses the rule as well. The ruleset is configured in GitHub by
hand.
