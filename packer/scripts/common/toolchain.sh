#!/usr/bin/env bash
set -euo pipefail

INSTALL_DIR="${INSTALL_DIR:-/tmp/install}"
KITTY_CONF="${KITTY_CONF:-/tmp/kitty.conf}"

if [[ "${INSTALL_TOOLCHAIN:-true}" != "true" ]]; then
  echo "INSTALL_TOOLCHAIN is not true; skipping toolchain installation."
  rm -f "$KITTY_CONF"
  exit 0
fi

export TOOL_MACHINE_PROFILE="${TOOL_MACHINE_PROFILE:-server}"
export VENDOR_DIR="${INSTALL_DIR}/vendor"

echo "Installing the ${TOOL_MACHINE_PROFILE} toolchain system-wide..."

# Install system-wide so tools survive removal of the build user.
bash "${INSTALL_DIR}/packages.sh" global
bash "${INSTALL_DIR}/tools.sh" global
bash "${INSTALL_DIR}/terminal.sh" global
bash "${INSTALL_DIR}/fonts.sh" global

if [[ "$TOOL_MACHINE_PROFILE" == "desktop" ]]; then
  if [[ ! -f "$KITTY_CONF" ]]; then
    echo "Error: kitty defaults not staged: ${KITTY_CONF}" >&2
    exit 1
  fi
  echo "Installing system-wide kitty defaults..."
  sudo install -D -m 0644 "$KITTY_CONF" /etc/xdg/kitty/kitty.conf
fi
rm -f "$KITTY_CONF"
