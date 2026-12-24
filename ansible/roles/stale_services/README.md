# stale_services Role

Finds running systemd services whose executable was replaced after they started,
for example by a run that stopped between installing a package and restarting it.
Other roles include it and decide how to restart; it changes nothing itself.

Stopped services are not listed. The role fails if it cannot inspect a running
service.

| Variable | Description |
|----------|-------------|
| `stale_services_pattern` | Input: unit name or glob, such as `forgejo.service` |
| `stale_services_units` | Result: list of unit names that need a restart |
