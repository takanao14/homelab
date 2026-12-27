#!/usr/bin/env bash
set -euo pipefail

# Validate image filename maps and VM stacks against the Terraform image definitions.
# Compatible with macOS' Bash 3.

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

CUSTOMIMAGE_HCL="${REPO_ROOT}/tf/customimage/images.hcl"
CLOUDIMAGE_HCL="${REPO_ROOT}/tf/cloudimage/images.hcl"
CREATE_VM="${REPO_ROOT}/scripts/create-vm.sh"
BUILD_SH="${REPO_ROOT}/packer/build.sh"
IMPORT_UPSTREAM_SH="${REPO_ROOT}/packer/import-upstream.sh"
PUSH_SH="${REPO_ROOT}/packer/push.sh"

hcl_file_names() {
    grep -o 'file_name[[:space:]]*=[[:space:]]*"[^"]*"' "$1" | sed 's/.*"\(.*\)"/\1/' | sort -u
}

defined_custom="$(hcl_file_names "$CUSTOMIMAGE_HCL")"
defined_all="$(printf '%s\n%s\n' "$defined_custom" "$(hcl_file_names "$CLOUDIMAGE_HCL")" | sort -u)"

status=0

check_subset() {
    local label="$1" defined="$2" items="$3" message="$4" item
    while IFS= read -r item; do
        [ -n "$item" ] || continue
        if ! grep -qFx "$item" <<< "$defined"; then
            echo "ERROR: ${label}: '${item}' ${message}" >&2
            status=1
        fi
    done <<< "$items"
}

# 1. create-vm.sh: local:iso/<file> references (stock or custom images).
create_vm_files="$(grep -o 'local:iso/[^"]*' "$CREATE_VM" | sed 's|local:iso/||' | sort -u)"
check_subset "create-vm.sh" "$defined_all" "$create_vm_files" \
    "is not defined in images.hcl"

# 2. build.sh and import-upstream.sh: custom image outputs.
build_files="$(grep -o '"images/[^"]*\.img"' "$BUILD_SH" | sed 's|"images/||; s|"$||' | sort -u)"
check_subset "build.sh" "$defined_custom" "$build_files" \
    "is not defined in tf/customimage/images.hcl"
import_files="$(sed -n 's/^[A-Z0-9_]*_OUTPUT="\([^"]*\.img\)"/\1/p' "$IMPORT_UPSTREAM_SH" | sort -u)"
check_subset "import-upstream.sh" "$defined_custom" "$import_files" \
    "is not defined in tf/customimage/images.hcl"

# 3. push.sh: target_image() basenames, bidirectional against customimage.
push_files="$(sed -n 's/.*echo "\([^"]*\.img\)".*/\1/p' "$PUSH_SH" | sort -u)"
check_subset "push.sh" "$defined_custom" "$push_files" \
    "is not defined in tf/customimage/images.hcl"
check_subset "tf/customimage/images.hcl" "$push_files" "$defined_custom" \
    "has no push.sh target"

# 4. VM stacks: each image must be downloaded to the node that creates the VM.
# node_images <node>: file names the image stacks place on that node.
node_images() {
    local node_hcl="${REPO_ROOT}/tf/customimage/$1/node.hcl" key file
    if [ -f "${REPO_ROOT}/tf/cloudimage/$1/node.hcl" ]; then
        hcl_file_names "$CLOUDIMAGE_HCL"
    fi
    [ -f "$node_hcl" ] || return 0
    sed -n 's/^[[:space:]]*"\([^"]*\)",*$/\1/p' "$node_hcl" | while IFS= read -r key; do
        file="$(awk -v key="\"${key}\"" '
            $1 == key { found = 1 }
            found && $1 == "file_name" { gsub(/"/, "", $3); print $3; exit }
        ' "$CUSTOMIMAGE_HCL")"
        printf '%s\n' "${file:-undefined image key: ${key}}"
    done
}

# stack_node <file>: node_name from the nearest env.hcl, as Terragrunt resolves it.
stack_node() {
    local dir
    dir="$(dirname "$1")"
    while [ "$dir" != "$REPO_ROOT" ]; do
        if [ -f "${dir}/env.hcl" ]; then
            sed -n 's/^[[:space:]]*node_name[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p' "${dir}/env.hcl"
            return
        fi
        dir="$(dirname "$dir")"
    done
}

for node_hcl in "${REPO_ROOT}"/tf/customimage/*/node.hcl; do
    node="$(basename "$(dirname "$node_hcl")")"
    check_subset "tf/customimage/${node}/node.hcl" "$defined_all" "$(node_images "$node")" \
        "is not in tf/customimage/images.hcl"
done

stack_files="$(grep -rl --include='*.hcl' --exclude-dir=.terragrunt-cache 'local:iso/' \
    "${REPO_ROOT}/tf/vm" "${REPO_ROOT}/tf/k8s")"
while IFS= read -r stack_file; do
    label="${stack_file#"${REPO_ROOT}/"}"
    node="$(stack_node "$stack_file")"
    if [ -z "$node" ]; then
        echo "ERROR: ${label}: no node_name in a parent env.hcl" >&2
        status=1
        continue
    fi
    stack_images="$(grep -o 'local:iso/[^"]*' "$stack_file" | sed 's|local:iso/||' | sort -u)"
    check_subset "$label" "$(node_images "$node")" "$stack_images" \
        "is not downloaded to node '${node}'"
done <<< "$stack_files"

if [ "$status" -ne 0 ]; then
    echo "Image filename maps are out of sync. Fix the file(s) above to match tf/customimage and tf/cloudimage." >&2
    exit 1
fi
echo "OK: image filename maps are consistent."
