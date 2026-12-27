#!/usr/bin/env bash

# Shared credential and runtime setup for MCP launchers started without a shell.

# Default diagnostics to the sourcing launcher's filename.
: "${MCP_LOG_PREFIX:=$(basename "${0}" .sh)}"

_mcp_lib_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

mcp_warn() {
  echo "${MCP_LOG_PREFIX}: $*" >&2
}

mcp_load_sops_env() {
  local guard_var="$1"

  if [ -n "${!guard_var:-}" ]; then
    return 0
  fi

  # Clients start launchers without direnv, so repeat the .envrc default.
  local secrets_dir="${HOMELAB_SECRETS_DIR:-}"
  if [ -z "${secrets_dir}" ]; then
    local git_dir
    git_dir="$(git -C "${_mcp_lib_dir}" rev-parse --path-format=absolute --git-common-dir)"
    secrets_dir="$(dirname "$(dirname "${git_dir}")")/homelab-secrets"
  fi
  local secret_file="${secrets_dir}/mcp/secrets.sops.env"

  # This key decrypts only the MCP credentials, unlike the operator key. Unset the
  # operator key command so starting an MCP server never asks for approval.
  local key_file="${HOME}/.config/sops/age/mcp.txt"

  if [ -f "${secret_file}" ] && command -v sops >/dev/null 2>&1; then
    local decrypted
    decrypted="$(env -u SOPS_AGE_KEY_CMD SOPS_AGE_KEY_FILE="${key_file}" sops --decrypt "${secret_file}")"
    eval "${decrypted}"
  fi

  if [ -z "${!guard_var:-}" ]; then
    mcp_warn "${guard_var} is not set; expected in ${secret_file}."
    return 1
  fi
}

mcp_resolve_container_runtime() {
  local runtime="${1:-}"

  if [ -z "${runtime}" ]; then
    case "$(uname -s)" in
      Darwin)
        if command -v orb >/dev/null 2>&1 || [ -d "/Applications/OrbStack.app" ]; then
          runtime="docker"  # OrbStack provides a drop-in docker CLI
        else
          runtime="podman"
        fi
        ;;
      *) runtime="podman" ;;
    esac
  fi

  if ! command -v "${runtime}" >/dev/null 2>&1; then
    if [ "${runtime}" = "podman" ] && [ "$(uname -s)" = "Darwin" ]; then
      mcp_warn "OrbStack was not detected and Podman is not found in PATH."
      mcp_warn "Install Podman from the official macOS installer, then run 'podman machine init --now'."
    else
      mcp_warn "container runtime '${runtime}' not found in PATH"
    fi
    return 127
  fi

  if [ "${runtime}" = "podman" ] && [ "$(uname -s)" = "Darwin" ]; then
    local podman_info_error
    if ! podman_info_error="$("${runtime}" info 2>&1 >/dev/null)"; then
      if printf '%s\n' "${podman_info_error}" | grep -qi "krunkit"; then
        mcp_warn "Podman on macOS cannot find the 'krunkit' binary."
        mcp_warn "Install Podman from the official macOS installer, or install/configure krunkit manually."
      else
        mcp_warn "Podman is installed, but the macOS Podman machine is not ready."
        mcp_warn "Try 'podman machine init --now' or 'podman machine start'."
        printf '%s\n' "${podman_info_error}" >&2
      fi
      return 1
    fi
  fi

  printf '%s\n' "${runtime}"
}
