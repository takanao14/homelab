#!/bin/bash
set -euo pipefail

# Normalize upstream images into the build.sh artifact contract:
#   images/<name>.img
#   images/<name>.img.sha256
# Requires: curl, xz, sha256sum.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
IMAGES_DIR="${SCRIPT_DIR}/images"
DOWNLOAD_DIR="${SCRIPT_DIR}/downloads"

FREEBSD_152_BASE_URL="https://download.freebsd.org/releases/VM-IMAGES/15.2-RELEASE/amd64/Latest"
FREEBSD_152_ARCHIVE="FreeBSD-15.2-RELEASE-amd64-BASIC-CLOUDINIT-ufs.qcow2.xz"
FREEBSD_152_SHA256="e07479cac65f61f44623b3251aeae53223887e0fc2347d84ed190f01e9d1425b"
FREEBSD_152_OUTPUT="freebsd-15.2-cloudinit-ufs.img"

usage() {
    local exit_status="${1:-1}"
    cat << EOF
Usage: $0 [OPTION] <TARGET|all>

Import upstream cloud images into packer/images/.

OPTIONS:
    -y             Force overwrite existing images without prompting

TARGETS:
    freebsd152     Import FreeBSD 15.2 BASIC-CLOUDINIT UFS qcow2 image
    all            Import every upstream target listed above
    help           Display this help message

EXAMPLES:
    $0 freebsd152
    $0 -y all
EOF
    exit "$exit_status"
}

require_tools() {
    local missing=0
    for tool in curl xz sha256sum; do
        if ! command -v "$tool" > /dev/null 2>&1; then
            echo "Error: required command '$tool' is not installed" >&2
            missing=1
        fi
    done
    [ "$missing" -eq 0 ] || exit 1
}

confirm_overwrite() {
    local output_file="$1"
    if [ ! -f "$output_file" ] && [ ! -f "${output_file}.sha256" ]; then
        return
    fi

    echo "Warning: Destination file '${output_file}' or checksum already exists"
    if [ "$FORCE_OVERWRITE" = false ]; then
        if [ ! -t 0 ]; then
            echo "Error: Non-interactive terminal and destination already exists. Use -y to force overwrite." >&2
            exit 1
        fi
        read -p "Do you want to overwrite it? (y/N) " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            echo "Import cancelled by user"
            exit 0
        fi
    fi

    rm -f "$output_file" "${output_file}.sha256"
}

download_archive() {
    local url="$1"
    local archive_file="$2"
    local temp_file="${archive_file}.part"

    if [ -f "$archive_file" ]; then
        echo "Using cached archive ${archive_file}"
        return
    fi

    echo "Downloading ${url}"
    curl -fL --retry 3 --retry-delay 5 -o "$temp_file" "$url"
    mv "$temp_file" "$archive_file"
}

verify_sha256() {
    local file="$1"
    local expected_sha256="$2"

    echo "Verifying upstream checksum for ${file}"
    printf '%s  %s\n' "$expected_sha256" "$file" | sha256sum -c -
}

write_output_sha256() {
    local output_file="$1"

    echo "Writing checksum for ${output_file}"
    sha256sum "$output_file" | cut -d' ' -f1 > "${output_file}.sha256"
}

import_freebsd152() {
    local archive_file="${DOWNLOAD_DIR}/${FREEBSD_152_ARCHIVE}"
    local output_file="${IMAGES_DIR}/${FREEBSD_152_OUTPUT}"
    local temp_output="${output_file}.part"

    mkdir -p "$IMAGES_DIR" "$DOWNLOAD_DIR"
    confirm_overwrite "$output_file"
    download_archive "${FREEBSD_152_BASE_URL}/${FREEBSD_152_ARCHIVE}" "$archive_file"
    verify_sha256 "$archive_file" "$FREEBSD_152_SHA256"

    echo "Decompressing ${archive_file} -> ${output_file}"
    xz -dc "$archive_file" > "$temp_output"
    mv "$temp_output" "$output_file"
    write_output_sha256 "$output_file"
}

import_target() {
    case "$1" in
        freebsd152)
            import_freebsd152
            ;;
        *)
            echo "Error: Unknown import target '$1'" >&2
            usage
            ;;
    esac
}

ALL_TARGETS=(freebsd152)

FORCE_OVERWRITE=false
while [[ $# -gt 0 ]]; do
    case "$1" in
        -y)
            FORCE_OVERWRITE=true
            shift
            ;;
        -h | --help | help)
            usage 0
            ;;
        -*)
            echo "Error: Unknown option '$1'" >&2
            usage
            ;;
        *)
            break
            ;;
    esac
done

[ $# -eq 1 ] || usage

require_tools

if [ "$1" = "all" ]; then
    for target in "${ALL_TARGETS[@]}"; do
        import_target "$target"
    done
else
    import_target "$1"
fi

echo "Import completed successfully!"
