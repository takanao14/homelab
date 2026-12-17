#!/usr/bin/env bash
set -euo pipefail

# Cross-check declared secret paths against what OpenBao actually stores.
#
# Reports, in both directions:
#   1. paths declared in SOPS but absent from the server, which the next
#      `playbooks/ops/openbao/seed_secrets.yaml` run recreates
#   2. paths stored on the server that nothing declares
#
# Reports only. Destroying an orphan stays a deliberate `bao kv metadata delete`.
# Reads path names alone; secret values are never extracted.
# Needs the AGE key and network access to OpenBao, so it does not run in CI.
# Compatible with macOS' Bash 3.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/lib/openbao-auth.sh"

INVENTORY="${HOMELAB_SECRETS_DIR:?}/ansible/group_vars/openbao.sops.yaml"
REFS_INVENTORY="${SCRIPT_DIR}/../ansible/inventories/homelab/group_vars/openbao.yaml"

# Paths written by scripts/secrets/admin/, not by any playbook.
# Add an entry here whenever a new set-*.sh writes to a new path.
UNMANAGED_PATHS="
secret/sops/age
secret/provision/env
secret/kubeconfig/prd
secret/kubeconfig/sandbox
secret/k8s/mcp/grafana
secret/k8s/mcp/netbox
"

BAO_ADDR="${OPENBAO_ADDR:-https://openbao.home.butaco.net}"
export BAO_ADDR

for cmd in bao jq sops yq; do
    if ! command -v "$cmd" &>/dev/null; then
        echo "Error: $cmd not found" >&2
        exit 2
    fi
done

if [[ ! -f "$INVENTORY" ]]; then
    echo "Error: ${INVENTORY} not found" >&2
    exit 2
fi

# Argo CD entries come from openbao_argocd_admin, which stores an env, not a path.
collect_declared() {
    echo "$UNMANAGED_PATHS"
    sops -d "$INVENTORY" | yq '.openbao_secrets[].path'
    yq '.openbao_secret_refs[].path' "$REFS_INVENTORY"
    sops -d "$INVENTORY" | yq '.openbao_argocd_admin[].env' |
        sed 's|^|secret/k8s/argocd/|; s|$|/admin|'
}

# KV v2 lists metadata, so a soft-deleted secret still counts as stored.
walk() {
    local prefix="$1" list_json keys key
    if ! list_json="$(bao kv list -format=json "secret/${prefix}" 2>/dev/null)"; then
        echo "Error: failed to list OpenBao path secret/${prefix}" >&2
        return 1
    fi
    if ! keys="$(jq -sr '
        if length == 1 and (.[0] | type == "array" and all(.[];
            type == "string" and test("\\A[^/[:cntrl:]]+/?\\z")))
        then .[0][] else error("invalid key list") end
    ' <<<"$list_json" 2>/dev/null)"; then
        echo "Error: invalid OpenBao key list at secret/${prefix}" >&2
        return 1
    fi
    while IFS= read -r key; do
        [[ -n "$key" ]] || continue
        case "$key" in
        */) walk "${prefix}${key}" || return 1 ;;
        *) echo "secret/${prefix}${key}" ;;
        esac
    done <<<"$keys"
}

BAO_USERNAME="${BAO_USERNAME:-homelab}"
openbao_authenticate

indent() {
    while IFS= read -r line; do
        echo "  $line"
    done
}

declared="$(mktemp)"
stored="$(mktemp)"
trap 'rm -f "$declared" "$stored"' EXIT

collect_declared | grep -v '^$' | sort -u >"$declared"
walk "" | sort -u >"$stored"

if [[ ! -s "$stored" ]]; then
    echo "Error: OpenBao returned no paths; check that the account can list secret/." >&2
    exit 2
fi

ghosts="$(comm -23 "$declared" "$stored")"
orphans="$(comm -13 "$declared" "$stored")"

status=0

if [[ -n "$ghosts" ]]; then
    echo "Declared but absent from OpenBao (the next seed run recreates these):"
    echo "$ghosts" | indent
    echo
    status=1
fi

if [[ -n "$orphans" ]]; then
    echo "Stored in OpenBao but declared nowhere:"
    echo "$orphans" | indent
    echo
    status=1
fi

echo "$(comm -12 "$declared" "$stored" | wc -l | tr -d ' ') paths matched."

exit "$status"
