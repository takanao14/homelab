#!/usr/bin/env bash
set -euo pipefail

# TOOL_MACHINE_PROFILE selects desktop components. TOOL_FORCE_GUI_INSTALL is deprecated.
# Usage: fonts.sh [local|global]

MODE="${1:-local}"

case "$MODE" in
  local)
    FONT_DIR="${HOME}/.local/share/fonts"
    CACHE_DIR="${HOME}/.local/share/tool-versions"
    PRIV=(env)
    ;;
  global)
    # Preserve assignments through sudo without requiring sudoers setenv.
    FONT_DIR="/usr/local/share/fonts"
    CACHE_DIR="/usr/local/share/tool-versions"
    PRIV=(sudo env)
    ;;
  *)
    echo "Usage: $(basename "$0") [local|global]" >&2
    exit 1
    ;;
esac

ENVS=(
  "TOOL_FONT_DIR=${FONT_DIR}"
  "TOOL_VERSION_CACHE_DIR=${CACHE_DIR}"
)
[[ -v TOOL_MACHINE_PROFILE ]] && ENVS+=("TOOL_MACHINE_PROFILE=${TOOL_MACHINE_PROFILE}")
[[ "${TOOL_FORCE_GUI_INSTALL:-}" == "1" ]] && ENVS+=("TOOL_FORCE_GUI_INSTALL=1")

RUNNER=("${PRIV[@]}" "${ENVS[@]}" bash)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Packer can override the separately staged vendor directory.
VENDOR_DIR="${VENDOR_DIR:-${SCRIPT_DIR}/vendor}"
INSTALLER="${VENDOR_DIR}/30_linux_fonts.sh"
if [[ ! -f "$INSTALLER" ]]; then
  echo "Error: vendored installer not found: $INSTALLER" >&2
  echo "Run vendor/sync.sh to populate it." >&2
  exit 1
fi
"${RUNNER[@]}" "$INSTALLER"
