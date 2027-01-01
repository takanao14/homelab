# podman Role

Installs Podman and its rootless prerequisites (`passt`, `uidmap`, `slirp4netns`,
`fuse-overlayfs`) from the Ubuntu `universe` repository, and ensures the
root system Quadlet directory (`/etc/containers/systemd`) exists.

Podman has no persistent daemon, so there is no service to enable/start
in the default rootful entrypoint. Consuming roles (e.g. `lldap`) drop `*.container` Quadlet unit
files into `podman_quadlet_dir`, notify `Reload systemd`, and then manage
the generated `<name>.service` unit with the normal `ansible.builtin.service`
module. These rootful consumers do not use `systemctl --user` or lingering;
the `rootless` task entrypoint below starts a persistent user manager.

## Variables

| Variable | Default | Description |
|----------|---------|--------------|
| `podman_packages` | `[podman, passt, uidmap, slirp4netns, fuse-overlayfs]` | apt packages to install |
| `podman_quadlet_dir` | `/etc/containers/systemd` | Root system Quadlet unit directory |

## Usage

Declare as a role dependency (see `ansible/roles/docker`'s equivalent
pattern) or list directly in a playbook before the consuming role.

## Rootless services

The `rootless` task entrypoint prepares a dedicated local account, fixed UID/GID,
non-overlapping subordinate IDs, a private home, and a lingering user manager,
and discards a pause PID file whose process no longer runs. Services run the
installed `podman-clear-stale-pause <uid>` as an `ExecStartPre` to do the same.
Call it with `import_role` and `podman_rootless_user`, `podman_rootless_uid`, and
`podman_rootless_subid_start`. Existing conflicting allocations fail rather than
being remapped. The default subordinate range size is 65536. The default home
is `/var/lib/<user>` and the default shell is `/usr/sbin/nologin`. The toolbox
agent sets `podman_rootless_home` and `podman_rootless_shell` for interactive use.

OpenClaw and Hermes retain system units with `User=`, `Delegate=yes`, and access
to that account's user bus. Podman runs rootless while systemd orders the service
after both its user manager and root-owned firewall. Firewall rules are replaced
atomically and retained when the firewall unit stops or fails. Runtime credential
parents remain root-owned; only the service account can read their `0600` files.
Rootless units use `--userns=host`, which reuses Podman's rootless user namespace,
not the host's initial namespace. Container root maps to the service account;
other IDs map to subordinate IDs without remapping image layers for `keep-id`.

OpenClaw uses service `openclaw` with account `openclaw-svc` (UID/GID 61001,
subordinate start 2000000); Hermes uses service `hermes-dashboard` with account
`hermes-svc` (UID/GID 61002, subordinate start 2065536). Both roles recover
through an empty-state rebuild from Ansible/SOPS; backups are not required, and
sessions, learned state, and device pairings are recreated after a rebuild.
