#!/bin/bash
set -euo pipefail

echo "Configuring the GRUB console..."

# Keep in sync with ansible/roles/grub_console, which explains the reason.
echo 'GRUB_TERMINAL_OUTPUT="console serial"' > /etc/default/grub.d/99-console.cfg
update-grub
