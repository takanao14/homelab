#!/bin/bash
set -euo pipefail

echo "Installing QEMU Guest Agent..."

apt-get update
apt-get install -y qemu-guest-agent
systemctl enable qemu-guest-agent
