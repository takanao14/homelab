#!/bin/bash
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

preflight_checks() {
    echo -e "${YELLOW}→${NC} Checking prerequisites..."

    if ! sudo -n true 2>/dev/null; then
        echo -e "${RED}✗${NC} Error: Passwordless sudo is required for non-interactive hook execution"
        exit 1
    fi

    for cmd in blkid blockdev cmp dd findmnt mkfs.ext4 mountpoint; do
        if ! command -v "$cmd" &> /dev/null; then
            echo -e "${RED}✗${NC} Error: Required command '$cmd' not found"
            exit 1
        fi
    done

    echo -e "${GREEN}✓${NC} Prerequisites met"
}

device_exists() {
    local device=$1
    if [ ! -b "$device" ]; then
        echo -e "${RED}✗${NC} Error: Device $device does not exist"
        return 1
    fi
}

# blkid and wipefs report nothing both for a blank disk and after a read error,
# and unrecognized data can be anywhere, so require the whole device to read as zero.
is_blank() {
    local device=$1
    local size

    size=$(sudo blockdev --getsize64 "$device") || return 1
    sudo dd if="$device" bs=4M iflag=direct status=none | cmp -n "$size" - /dev/zero
}

format_device() {
    local device=$1
    local mountpoint=$2
    local source fstype

    if ! device_exists "$device"; then
        exit 1
    fi

    if source=$(findmnt -n -o SOURCE --mountpoint "$mountpoint"); then
        if [ "$source" != "$device" ]; then
            echo -e "${RED}✗${NC} Error: $mountpoint is mounted from $source, not $device"
            exit 1
        fi
        return
    fi

    fstype=$(sudo blkid -p -s TYPE -o value "$device") || fstype=""

    if [ "$fstype" = "ext4" ]; then
        echo -e "${GREEN}✓${NC} $device is already formatted with ext4."
        return
    fi

    echo -e "${YELLOW}→${NC} Checking that all of $device is blank; this can take several minutes..."
    if is_blank "$device"; then
        echo -e "${YELLOW}→${NC} Formatting $device with ext4..."
        sudo mkfs.ext4 "$device"
        echo -e "${GREEN}✓${NC} $device formatted successfully"
    else
        echo -e "${RED}✗${NC} Error: $device is neither ext4 nor verifiably blank; leaving it untouched"
        echo "  Inspect it with 'sudo wipefs --no-act $device' and check the kernel log for I/O errors."
        echo "  Only if its data is disposable, run 'sudo mkfs.ext4 $device' and retry."
        exit 1
    fi
}

setup_mount() {
    local device=$1
    local mountpoint=$2

    if mountpoint -q "$mountpoint" 2>/dev/null; then
        echo -e "${GREEN}✓${NC} $mountpoint is already mounted"
    else
        sudo mkdir -p "$mountpoint"
        sudo mount "$device" "$mountpoint"
        echo -e "${GREEN}✓${NC} $mountpoint mounted successfully"
    fi

    local uuid
    if ! uuid=$(sudo blkid -s UUID -o value "$device" 2>/dev/null); then
        echo -e "${RED}✗${NC} Error: Could not retrieve UUID for $device"
        exit 1
    fi

    if [ -z "$uuid" ]; then
        echo -e "${RED}✗${NC} Error: Device $device has no UUID"
        exit 1
    fi

    echo -e "${GREEN}✓${NC} Found UUID for $device: $uuid"

    if ! awk -v mp="$mountpoint" '$1 !~ /^#/ && $2 == mp { found=1 } END { exit !found }' /etc/fstab; then
        echo -e "${YELLOW}→${NC} Adding $mountpoint to /etc/fstab"
        echo "UUID=$uuid $mountpoint ext4 defaults 0 2" | sudo tee -a /etc/fstab > /dev/null
    else
        echo -e "${GREEN}✓${NC} $mountpoint already exists in /etc/fstab"
    fi
}

echo -e "${GREEN}=== SSD Setup Script ===${NC}"
preflight_checks

format_device /dev/sdb /srv/storage/volume

setup_mount /dev/sdb /srv/storage/volume

sudo systemctl daemon-reload

echo -e "${GREEN}✓${NC} SSD setup completed successfully!"
