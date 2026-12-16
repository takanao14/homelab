# forgejo_runner Role

Installs and configures a [Forgejo Actions Runner](https://code.forgejo.org/forgejo/runner) on Debian-based systems. Uses Docker CE for container execution.

## Functionality

- Creates a dedicated system user/group (`runner`).
- Depends on the `docker` role (installs Docker CE from the upstream Docker
  repository, configured with BuildKit garbage collection bounded to
  `forgejo_runner_build_cache_keep_storage`).
- Adds the runner user to the `docker` group.
- Downloads the forgejo-runner binary from Forgejo releases.
- Registers the runner with the Forgejo instance (skipped if already registered).

## Variables

The role needs no secrets. A new registration runs
`forgejo actions generate-runner-token` on `forgejo_runner_server_host` (the
first `forgejo` host), so that host must be reachable by Ansible.

### Variables (in `defaults/main.yaml`)

| Variable | Default | Description |
|----------|---------|-------------|
| `forgejo_runner_version` | [defaults/main.yaml](defaults/main.yaml) | Runner version to install |
| `forgejo_runner_sha256` | Pinned SHA-256 | Checksum of that release's amd64 binary |
| `forgejo_runner_user` | `runner` | System user |
| `forgejo_runner_group` | `runner` | System group |
| `forgejo_runner_home` | `/var/lib/forgejo-runner` | Home directory |
| `forgejo_runner_binary` | `/usr/local/bin/forgejo-runner` | Binary path |
| `forgejo_runner_config` | `/etc/forgejo-runner/config.yml` | Config file path |
| `forgejo_runner_service_name` | `forgejo-runner` | systemd unit and restart handler identity |
| `forgejo_runner_build_cache_keep_storage` | `20GB` | BuildKit cache storage target |
| `forgejo_runner_container_network` | `host` | Job network; retain until bridge networking is validated |
| `forgejo_runner_mount_docker_socket` | `true` | Automatically mount Docker socket into jobs; set `false` for a runner dedicated to socket-free jobs |
| `forgejo_runner_url` | `https://forgejo.home.butaco.net` | Forgejo instance URL |
| `forgejo_runner_server_host` | First `forgejo` host | Host that generates registration tokens |
| `forgejo_runner_server_user`, `_binary`, `_config`, `_work_path` | Forgejo role values | Server CLI user and paths; keep them in step with the `forgejo` role |
| `forgejo_runner_name` | `{{ inventory_hostname }}` | Runner display name |
| `forgejo_runner_labels` | `self-hosted`, `ubuntu-24.04` | Runner labels (docker image mappings) |

## Dependencies

`docker` (see `meta/main.yaml`) — installs Docker CE before this role's own
tasks run.

## Usage

Run [playbooks/services/forgejo_runner.yaml](../../playbooks/services/forgejo_runner.yaml).

## Notes

- Runner registration is skipped if `{{ forgejo_runner_home }}/.runner` already exists.
  The file holds the runner token and is kept at mode `0600`; `forgejo_runner_url`
  only takes effect on a new registration.
- Rebuilding the VM without preserving `.runner` creates a new registration;
  remove the old offline runner from Forgejo after the new one is online.
- Applying a Docker daemon configuration change restarts Docker. Run the
  playbook when no workflow is active.
- The configuration file and its directory are root-owned. The runner process
  has no Linux capabilities, cannot gain privileges through setuid executables,
  and creates private files with umask `0077`. Job containers explicitly disable
  privileged mode and workflow-requested volumes; Docker socket automount is
  controlled separately.
- The default rootful Docker socket still grants host root-equivalent control,
  including the ability to bypass job container restrictions. Setting
  `forgejo_runner_mount_docker_socket: false` prevents its automatic job mount,
  but does not remove the host runner's Docker access. Use a separate runner
  registration and labels when separating jobs by socket policy.
  Instances on one host also need distinct service names, users, homes, and
  configuration paths; changing labels alone does not separate their credentials.
- Docker remains rootful; rootless adoption requires validation of deployed
  Forgejo workflows.
- BuildKit garbage collection bounds future cache growth. It does not replace
  a one-time prune when an existing cache already fills the disk.
